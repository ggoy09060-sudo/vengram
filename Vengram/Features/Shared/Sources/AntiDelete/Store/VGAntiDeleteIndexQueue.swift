import Foundation
import Postbox
import SwiftSignalKit
import TelegramCore
import VGCore

/// Index work collected inside Postbox transactions and done after them.
/// - App: batches are applied to the account's own Postbox in a separate transaction on the
///   anti-delete queue, coalesced for 0.2 s (a deletion burst becomes one write per chat).
/// - Extensions: the records go to the app through `VGSharedInbox("antiDelete.index")`; the
///   message itself is already marked in the shared Postbox.
public final class VGAntiDeleteIndexQueue {
    public static let shared = VGAntiDeleteIndexQueue()

    static let inboxName = "antiDelete.index"

    struct Batch {
        let kind: VGAntiDeleteInboxRecord.Kind
        let peerId: PeerId
        let entries: [VGAntiDeleteLogEntry]
    }

    private let lock = NSLock()
    private var pending: [AccountRecordId: [Batch]] = [:]
    private var isFlushScheduled = false
    private var pendingInboxRecords: [Data] = []
    private var isInboxAppendScheduled = false

    private init() {
    }

    private var isExtension: Bool {
        if let process = VGCore.environment?.process {
            return !process.isApp
        }
        return false
    }

    /// From a transaction handler: only memory work here.
    func enqueue(account: AccountRecordId?, kind: VGAntiDeleteInboxRecord.Kind, peerId: PeerId, entries: [VGAntiDeleteLogEntry]) {
        guard let account else {
            VGLog.warning("antiDelete", "index entries without an account dropped")
            return
        }
        if entries.isEmpty {
            return
        }
        if self.isExtension {
            let record = VGAntiDeleteInboxRecord(account: account.gg, kind: kind, peer: peerId.vgKey, entries: entries)
            self.lock.lock()
            self.pendingInboxRecords.append(record.encode())
            let schedule = !self.isInboxAppendScheduled
            self.isInboxAppendScheduled = true
            self.lock.unlock()
            if schedule {
                // Not from inside the transaction: the file is written on our own queue.
                VGAntiDeleteAccounts.shared.queue.justDispatch { [weak self] in
                    self?.appendInboxRecords()
                }
            }
            return
        }
        if kind == .deleted {
            VGAntiDeleteAccounts.shared.noteKept(account: account, peerId: peerId)
        }
        self.lock.lock()
        self.pending[account, default: []].append(Batch(kind: kind, peerId: peerId, entries: entries))
        let schedule = !self.isFlushScheduled
        self.isFlushScheduled = true
        self.lock.unlock()
        if schedule {
            VGAntiDeleteAccounts.shared.queue.after(0.2, { [weak self] in
                self?.flush()
            })
        }
    }

    private func appendInboxRecords() {
        self.lock.lock()
        let records = self.pendingInboxRecords
        self.pendingInboxRecords = []
        self.isInboxAppendScheduled = false
        self.lock.unlock()
        if records.isEmpty {
            return
        }
        let inbox = VGSharedInbox(name: VGAntiDeleteIndexQueue.inboxName)
        for record in records {
            inbox.append(record)
        }
    }

    private func flush() {
        self.lock.lock()
        let pending = self.pending
        self.pending = [:]
        self.isFlushScheduled = false
        self.lock.unlock()
        for (account, batches) in pending {
            self.apply(account: account, batches: batches)
        }
    }

    /// Applies batches to one account (anti-delete queue).
    func apply(account: AccountRecordId, batches: [Batch]) {
        guard let postbox = VGAntiDeleteAccounts.shared.postbox(for: account) else {
            VGLog.warning("antiDelete", "index batch for an account that is not running dropped")
            return
        }
        let _ = (postbox.transaction { transaction -> ([VGAntiDeleteLogKind: VGAntiDeleteSummary], [PeerId: [VGAntiDeleteLogEntry]]) in
            var summaries: [VGAntiDeleteLogKind: VGAntiDeleteSummary] = [:]
            var deletedByPeer: [PeerId: [VGAntiDeleteLogEntry]] = [:]
            var dropped: [MessageId] = []
            for batch in batches {
                let kind: VGAntiDeleteLogKind = batch.kind == .deleted ? .deleted : .edited
                var summary = summaries[kind] ?? VGAntiDeleteIndexStore.readSummary(transaction, kind: kind)
                let pushedOut = VGAntiDeleteIndexStore.apply(transaction, kind: kind, peerId: batch.peerId, entries: batch.entries, summary: &summary)
                summaries[kind] = summary
                if kind == .deleted {
                    deletedByPeer[batch.peerId, default: []].append(contentsOf: batch.entries)
                    for entry in pushedOut where !entry.isArchiveOnly {
                        dropped.append(MessageId(peerId: batch.peerId, namespace: entry.namespace, id: entry.id))
                    }
                } else {
                    for entry in pushedOut {
                        vgClearEditHistory(transaction, id: MessageId(peerId: batch.peerId, namespace: entry.namespace, id: entry.id))
                    }
                }
            }
            for (kind, summary) in summaries {
                VGAntiDeleteIndexStore.writeSummary(transaction, kind: kind, summary: summary)
            }
            if !dropped.isEmpty {
                // Over the per-chat cap: nothing lists them any more, so they go for real.
                vgDeleteKeptMessages(transaction, postbox: postbox, ids: dropped)
            }
            return (summaries, deletedByPeer)
        }
        |> map { summaries, deletedByPeer -> [PeerId: [VGAntiDeleteLogEntry]] in
            // On the Postbox queue, in transaction order: a later operation never sees an older summary.
            VGAntiDeleteAccounts.shared.updateSummaries(account: account, summaries, flushedPeers: Set(batches.map(\.peerId)))
            return deletedByPeer
        }
        |> deliverOn(VGAntiDeleteAccounts.shared.queue)).start(next: { deletedByPeer in
            if let basePath = VGAntiDeleteAccounts.shared.basePath(for: account) {
                for (peerId, entries) in deletedByPeer {
                    VGAntiDeleteMediaArchive.archive(postbox: postbox, basePath: basePath, peerId: peerId, entries: entries)
                }
            }
        })
    }

    /// App: takes what the notification service left in the inbox (anti-delete queue, never main).
    public func drainInbox(completion: @escaping () -> Void) {
        VGAntiDeleteAccounts.shared.queue.justDispatch { [weak self] in
            guard let self else {
                completion()
                return
            }
            let records = VGSharedInbox(name: VGAntiDeleteIndexQueue.inboxName).drain()
            var batches: [AccountRecordId: [Batch]] = [:]
            for data in records {
                guard let record = VGAntiDeleteInboxRecord(data: data) else {
                    VGLog.warning("antiDelete", "damaged inbox record skipped")
                    continue
                }
                batches[AccountRecordId(gg: record.account), default: []].append(Batch(kind: record.kind, peerId: PeerId(vgKey: record.peer), entries: record.entries))
            }
            for (account, accountBatches) in batches {
                if VGAntiDeleteAccounts.shared.postbox(for: account) == nil {
                    // The account is not running now: keep its records for the next drain.
                    let inbox = VGSharedInbox(name: VGAntiDeleteIndexQueue.inboxName)
                    for batch in accountBatches {
                        inbox.append(VGAntiDeleteInboxRecord(account: account.gg, kind: batch.kind, peer: batch.peerId.vgKey, entries: batch.entries).encode())
                    }
                    continue
                }
                self.apply(account: account, batches: accountBatches)
            }
            completion()
        }
    }
}

// MARK: - Postbox helpers shared by the queue, the menus and the maintenance tasks

/// Marks every message of a chat as deleted (a secret chat the other side cleared). Returns the
/// new index entries.
func vgMarkWholeChatDeleted(_ transaction: Transaction, peerId: PeerId) -> [VGAntiDeleteLogEntry] {
    let now = Int32(Date().timeIntervalSince1970)
    var entries: [VGAntiDeleteLogEntry] = []
    transaction.withAllMessages(peerId: peerId, { message in
        if !message.vgIsDeleted {
            entries.append(VGAntiDeleteLogEntry(namespace: message.id.namespace, id: message.id.id, threadId: message.threadId, time: now, source: VGAntiDeleteSource.secretChat.rawValue, isOutgoing: !message.flags.contains(.Incoming)))
        }
        return true
    })
    for entry in entries {
        transaction.updateMessage(MessageId(peerId: peerId, namespace: entry.namespace, id: entry.id), update: { message in
            let attributes = vgReplacingAttribute(message.attributes, with: VGDeletedMessageAttribute(deletedAt: now, source: .secretChat))
            return .update(vgStoreMessage(message, attributes: attributes))
        })
    }
    return entries
}

/// Clears the saved versions of a message (tombstone: they must not come back with the next
/// storage of the message).
func vgClearEditHistory(_ transaction: Transaction, id: MessageId) {
    transaction.updateMessage(id, update: { message in
        guard message.attributes.contains(where: { ($0 as? VGEditHistoryMessageAttribute)?.versions.isEmpty == false }) else {
            return .skip
        }
        let attributes = vgReplacingAttribute(message.attributes, with: VGEditHistoryMessageAttribute(versions: []))
        return .update(vgStoreMessage(message, attributes: attributes))
    })
}

/// Deletes messages kept by anti-delete for real (cap, age limit, «Очистить», «Удалить у себя»):
/// local only, nothing is sent. Media copies of the archive are removed by the caller.
func vgDeleteKeptMessages(_ transaction: Transaction, postbox: Postbox, ids: [MessageId]) {
    if ids.isEmpty {
        return
    }
    var archived: [(messageId: MessageId, resourceIds: [MediaResourceId])] = []
    let basePath = VGAntiDeleteAccounts.shared.basePath(forPostbox: postbox)
    if basePath != nil {
        for id in ids {
            if let message = transaction.getMessage(id) {
                let resourceIds = VGAntiDeleteMediaArchive.resources(of: message).map { $0.resource.id }
                if !resourceIds.isEmpty {
                    archived.append((id, resourceIds))
                }
            }
        }
    }
    _internal_deleteMessages(transaction: transaction, mediaBox: postbox.mediaBox, ids: ids, deleteMedia: true, manualAddMessageThreadStatsDifference: nil)
    if let basePath, !archived.isEmpty {
        // Files are touched outside the transaction, on the anti-delete queue.
        VGAntiDeleteAccounts.shared.queue.justDispatch {
            VGAntiDeleteMediaArchive.remove(basePath: basePath, items: archived)
        }
    }
}

/// The stored form of `message` with other attributes.
func vgStoreMessage(_ message: Message, attributes: [MessageAttribute]) -> StoreMessage {
    var storeForwardInfo: StoreMessageForwardInfo?
    if let forwardInfo = message.forwardInfo {
        storeForwardInfo = StoreMessageForwardInfo(forwardInfo)
    }
    return StoreMessage(id: message.id, customStableId: nil, globallyUniqueId: message.globallyUniqueId, groupingKey: message.groupingKey, threadId: message.threadId, timestamp: message.timestamp, flags: StoreMessageFlags(message.flags), tags: message.tags, globalTags: message.globalTags, localTags: message.localTags, forwardInfo: storeForwardInfo, authorId: message.author?.id, text: message.text, attributes: attributes, media: message.media)
}
