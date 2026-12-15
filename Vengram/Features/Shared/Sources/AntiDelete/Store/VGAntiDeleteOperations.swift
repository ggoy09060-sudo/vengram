import Foundation
import Postbox
import SwiftSignalKit
import TelegramCore
import VGCore

/// User actions and maintenance over the kept data of one account. Every function returns a
/// signal that does its Postbox work in transactions sized by chat (never one transaction for
/// everything) and touches files only on the anti-delete queue.
public enum VGAntiDeleteOperations {
    private static func now() -> Int32 {
        return Int32(Date().timeIntervalSince1970)
    }

    /// Runs the signals one after another; completes after the last one.
    private static func sequence(_ signals: [Signal<Void, NoError>]) -> Signal<Never, NoError> {
        var result: Signal<Never, NoError> = .complete()
        for signal in signals {
            result = result |> then(signal |> ignoreValues)
        }
        return result
    }

    /// One value, computed when `work` completes.
    private static func value<T>(after work: Signal<Never, NoError>, _ make: @escaping () -> T) -> Signal<T, NoError> {
        return Signal { subscriber in
            return work.start(completed: {
                subscriber.putNext(make())
                subscriber.putCompletion()
            })
        }
    }

    // MARK: Bookmarks

    /// Sets (`title != nil`) or removes the bookmark of a message.
    public static func setBookmark(postbox: Postbox, accountId: AccountRecordId, messageId: MessageId, title: String?) -> Signal<Never, NoError> {
        let now = VGAntiDeleteOperations.now()
        return postbox.transaction { transaction -> Set<PeerId> in
            guard let message = transaction.getMessage(messageId) else {
                return Set(VGAntiDeleteIndexStore.readBookmarks(transaction).entries.map { PeerId(vgKey: $0.message.peer) })
            }
            let attribute = VGBookmarkMessageAttribute(title: title ?? "", createdAt: now, isActive: title != nil)
            transaction.updateMessage(messageId, update: { current in
                return .update(vgStoreMessage(current, attributes: vgReplacingAttribute(current.attributes, with: attribute)))
            })
            var list = VGAntiDeleteIndexStore.readBookmarks(transaction)
            if let title {
                let evicted = list.set(VGBookmarkEntry(message: messageId.vgKey, threadId: message.threadId, title: title, createdAt: now, messageDate: message.timestamp))
                VGAntiDeleteIndexStore.deactivateBookmarks(transaction, evicted, now: now)
            } else {
                list.remove([messageId.vgKey])
            }
            VGAntiDeleteIndexStore.writeBookmarks(transaction, list: list)
            return Set(list.entries.map { PeerId(vgKey: $0.message.peer) })
        }
        |> map { peers -> Void in
            VGAntiDeleteAccounts.shared.updateBookmarkPeers(account: accountId, peers: peers)
            return Void()
        }
        |> ignoreValues
    }

    /// Removes bookmark entries whose messages are gone (the list screen does it on open).
    public static func reconcileBookmarks(postbox: Postbox, accountId: AccountRecordId) -> Signal<Never, NoError> {
        return postbox.transaction { transaction -> Set<PeerId> in
            var list = VGAntiDeleteIndexStore.readBookmarks(transaction)
            let ids = Set(list.entries.map { MessageId(vgKey: $0.message) })
            let stored = transaction.filterStoredMessageIds(ids)
            let missing = ids.subtracting(stored)
            if !missing.isEmpty {
                list.remove(Set(missing.map(\.vgKey)))
                VGAntiDeleteIndexStore.writeBookmarks(transaction, list: list)
            }
            return Set(list.entries.map { PeerId(vgKey: $0.message.peer) })
        }
        |> map { peers -> Void in
            VGAntiDeleteAccounts.shared.updateBookmarkPeers(account: accountId, peers: peers)
            return Void()
        }
        |> ignoreValues
    }

    // MARK: Local edit

    /// Sets (`text != nil`) or resets the local edit of a message.
    public static func setLocalEdit(postbox: Postbox, messageId: MessageId, text: String?, entities: [MessageTextEntity]) -> Signal<Never, NoError> {
        let now = VGAntiDeleteOperations.now()
        return postbox.transaction { transaction -> Void in
            transaction.updateMessage(messageId, update: { current in
                let attribute = VGLocalEditMessageAttribute(text: text ?? "", entities: text == nil ? [] : entities, date: now, isActive: text != nil)
                return .update(vgStoreMessage(current, attributes: vgReplacingAttribute(current.attributes, with: attribute)))
            })
        }
        |> ignoreValues
    }

    // MARK: Deleted messages

    /// «Удалить у себя»: kept messages go for real (local only) and leave the index.
    public static func deleteKept(postbox: Postbox, accountId: AccountRecordId, messageIds: [MessageId]) -> Signal<Never, NoError> {
        let byPeer = Dictionary(grouping: messageIds, by: { $0.peerId })
        var signals: [Signal<Void, NoError>] = []
        for (peerId, ids) in byPeer {
            signals.append(postbox.transaction { transaction -> [VGAntiDeleteLogKind: VGAntiDeleteSummary] in
                vgDeleteKeptMessages(transaction, postbox: postbox, ids: ids)
                var summaries: [VGAntiDeleteLogKind: VGAntiDeleteSummary] = [:]
                let refs = Set(ids.map { VGAntiDeleteMessageRef(namespace: $0.namespace, id: $0.id) })
                for kind in VGAntiDeleteLogKind.allCases {
                    var summary = VGAntiDeleteIndexStore.readSummary(transaction, kind: kind)
                    VGAntiDeleteIndexStore.remove(transaction, kind: kind, peerId: peerId, refs: refs, summary: &summary)
                    VGAntiDeleteIndexStore.writeSummary(transaction, kind: kind, summary: summary)
                    summaries[kind] = summary
                }
                for id in ids {
                    VGAntiDeleteIndexStore.writeArchived(transaction, id: id, content: nil)
                }
                return summaries
            }
            |> map { summaries -> Void in
                VGAntiDeleteAccounts.shared.updateSummaries(account: accountId, summaries, flushedPeers: [])
                return Void()
            })
        }
        return VGAntiDeleteOperations.sequence(signals)
    }

    /// Drops the saved versions of some messages (their entries leave the edited history).
    public static func removeEditHistory(postbox: Postbox, accountId: AccountRecordId, messageIds: [MessageId]) -> Signal<Never, NoError> {
        let byPeer = Dictionary(grouping: messageIds, by: { $0.peerId })
        var signals: [Signal<Void, NoError>] = []
        for (peerId, ids) in byPeer {
            signals.append(postbox.transaction { transaction -> VGAntiDeleteSummary in
                for id in ids {
                    vgClearEditHistory(transaction, id: id)
                }
                var summary = VGAntiDeleteIndexStore.readSummary(transaction, kind: .edited)
                VGAntiDeleteIndexStore.remove(transaction, kind: .edited, peerId: peerId, refs: Set(ids.map { VGAntiDeleteMessageRef(namespace: $0.namespace, id: $0.id) }), summary: &summary)
                VGAntiDeleteIndexStore.writeSummary(transaction, kind: .edited, summary: summary)
                return summary
            }
            |> map { summary -> Void in
                VGAntiDeleteAccounts.shared.updateSummaries(account: accountId, [.edited: summary], flushedPeers: [])
                return Void()
            })
        }
        return VGAntiDeleteOperations.sequence(signals)
    }

    /// Clears a history: the deleted one deletes the kept messages for real; the edited one
    /// drops the saved versions (not the local edits, not the reactions). One transaction per chat.
    public static func clear(postbox: Postbox, accountId: AccountRecordId, kind: VGAntiDeleteLogKind, peerIds: [PeerId]? = nil) -> Signal<Never, NoError> {
        return postbox.transaction { transaction -> [PeerId] in
            if let peerIds {
                return peerIds
            }
            return VGAntiDeleteIndexStore.readSummary(transaction, kind: kind).peers.keys.map { PeerId(vgKey: $0) }
        }
        |> mapToSignal { peerIds -> Signal<Never, NoError> in
            var signals: [Signal<Void, NoError>] = []
            for peerId in peerIds {
                signals.append(postbox.transaction { transaction -> VGAntiDeleteSummary in
                    let log = VGAntiDeleteIndexStore.readLog(transaction, kind: kind, peerId: peerId)
                    VGAntiDeleteOperations.dropEntries(transaction, postbox: postbox, kind: kind, peerId: peerId, entries: log.entries)
                    VGAntiDeleteIndexStore.writeLog(transaction, kind: kind, peerId: peerId, log: VGAntiDeletePeerLog())
                    var summary = VGAntiDeleteIndexStore.readSummary(transaction, kind: kind)
                    summary.remove(peer: peerId.vgKey)
                    VGAntiDeleteIndexStore.writeSummary(transaction, kind: kind, summary: summary)
                    return summary
                }
                |> map { summary -> Void in
                    VGAntiDeleteAccounts.shared.updateSummaries(account: accountId, [kind: summary], flushedPeers: [peerId])
                    return Void()
                })
            }
            return VGAntiDeleteOperations.sequence(signals)
        }
    }

    /// What dropping index entries means for their messages.
    private static func dropEntries(_ transaction: Transaction, postbox: Postbox, kind: VGAntiDeleteLogKind, peerId: PeerId, entries: [VGAntiDeleteLogEntry]) {
        switch kind {
        case .deleted:
            var ids: [MessageId] = []
            for entry in entries {
                let id = MessageId(peerId: peerId, namespace: entry.namespace, id: entry.id)
                if entry.isArchiveOnly {
                    VGAntiDeleteIndexStore.writeArchived(transaction, id: id, content: nil)
                } else {
                    ids.append(id)
                }
            }
            vgDeleteKeptMessages(transaction, postbox: postbox, ids: ids)
        case .edited:
            for entry in entries {
                vgClearEditHistory(transaction, id: MessageId(peerId: peerId, namespace: entry.namespace, id: entry.id))
            }
        }
    }

    /// Drops index entries whose messages no longer exist (deleted by the user, chat removed).
    public static func reconcile(postbox: Postbox, accountId: AccountRecordId, kind: VGAntiDeleteLogKind, peerId: PeerId) -> Signal<Never, NoError> {
        return postbox.transaction { transaction -> VGAntiDeleteSummary? in
            var log = VGAntiDeleteIndexStore.readLog(transaction, kind: kind, peerId: peerId)
            var ids = Set<MessageId>()
            for entry in log.entries where !entry.isArchiveOnly {
                ids.insert(MessageId(peerId: peerId, namespace: entry.namespace, id: entry.id))
            }
            let missing = ids.subtracting(transaction.filterStoredMessageIds(ids))
            if missing.isEmpty {
                return nil
            }
            log.remove(Set(missing.map { VGAntiDeleteMessageRef(namespace: $0.namespace, id: $0.id) }))
            VGAntiDeleteIndexStore.writeLog(transaction, kind: kind, peerId: peerId, log: log)
            var summary = VGAntiDeleteIndexStore.readSummary(transaction, kind: kind)
            summary.update(peer: peerId.vgKey, log: log)
            VGAntiDeleteIndexStore.writeSummary(transaction, kind: kind, summary: summary)
            return summary
        }
        |> map { summary -> Void in
            if let summary {
                VGAntiDeleteAccounts.shared.updateSummaries(account: accountId, [kind: summary], flushedPeers: [])
            }
            return Void()
        }
        |> ignoreValues
    }

    /// Age limit («Автоочистка») for one account: entries older than `cutoff` go, chat by chat.
    public static func prune(postbox: Postbox, accountId: AccountRecordId, cutoff: Int32) -> Signal<Never, NoError> {
        var signals: [Signal<Void, NoError>] = []
        for kind in VGAntiDeleteLogKind.allCases {
            signals.append(postbox.transaction { transaction -> [PeerId] in
                let summary = VGAntiDeleteIndexStore.readSummary(transaction, kind: kind)
                return summary.peers.keys.map { PeerId(vgKey: $0) }
            }
            |> mapToSignal { peerIds -> Signal<Void, NoError> in
                var perPeer: [Signal<Void, NoError>] = []
                for peerId in peerIds {
                    perPeer.append(postbox.transaction { transaction -> VGAntiDeleteSummary? in
                        var log = VGAntiDeleteIndexStore.readLog(transaction, kind: kind, peerId: peerId)
                        let removed = log.prune(olderThan: cutoff)
                        if removed.isEmpty {
                            return nil
                        }
                        VGAntiDeleteOperations.dropEntries(transaction, postbox: postbox, kind: kind, peerId: peerId, entries: removed)
                        VGAntiDeleteIndexStore.writeLog(transaction, kind: kind, peerId: peerId, log: log)
                        var summary = VGAntiDeleteIndexStore.readSummary(transaction, kind: kind)
                        summary.update(peer: peerId.vgKey, log: log)
                        VGAntiDeleteIndexStore.writeSummary(transaction, kind: kind, summary: summary)
                        return summary
                    }
                    |> map { summary -> Void in
                        if let summary {
                            VGAntiDeleteAccounts.shared.updateSummaries(account: accountId, [kind: summary], flushedPeers: [])
                        }
                        return Void()
                    })
                }
                return VGAntiDeleteOperations.sequence(perPeer)
                |> map { _ -> Void in }
            })
        }
        return VGAntiDeleteOperations.sequence(signals)
    }

    /// The age limit for every running account (foreground task).
    public static func pruneAllAccounts() -> Signal<Never, NoError> {
        let retention = VGAntiDeleteRetention(settingValue: VGAntiDeleteSettings.autoClear.value)
        guard let cutoff = retention.cutoff(now: VGAntiDeleteOperations.now()) else {
            return .complete()
        }
        var result: Signal<Never, NoError> = .complete()
        for state in VGAntiDeleteAccounts.shared.allStates() {
            if let postbox = state.postbox {
                result = result |> then(VGAntiDeleteOperations.prune(postbox: postbox, accountId: state.id, cutoff: cutoff))
            }
        }
        return result
    }

    // MARK: Export / import

    /// What the export collects, chat by chat. One transaction per chat appends its whole batch; the
    /// transactions run one after another, so the arrays grow in place (no copy of everything
    /// collected so far on every record, which kept the Postbox queue busy on a big archive).
    private final class VGAntiDeleteExportAccumulator {
        var deleted: [VGAntiDeleteExportFile.Deleted] = []
        var edited: [VGAntiDeleteExportFile.Edited] = []
    }

    /// The histories of an account (secret chats excluded), built chat by chat.
    public static func export(postbox: Postbox, accountId: AccountRecordId) -> Signal<Data?, NoError> {
        let collected = Atomic<VGAntiDeleteExportAccumulator>(value: VGAntiDeleteExportAccumulator())
        let peersSignal = postbox.transaction { transaction -> [(VGAntiDeleteLogKind, PeerId)] in
            var result: [(VGAntiDeleteLogKind, PeerId)] = []
            for kind in VGAntiDeleteLogKind.allCases {
                for peer in VGAntiDeleteIndexStore.readSummary(transaction, kind: kind).peers.keys.sorted() where !VGAntiDeleteExportFile.isSecretChat(peer) {
                    result.append((kind, PeerId(vgKey: peer)))
                }
            }
            return result
        }
        return peersSignal
        |> mapToSignal { items -> Signal<Data?, NoError> in
            var signals: [Signal<Void, NoError>] = []
            for (kind, peerId) in items {
                signals.append(postbox.transaction { transaction -> Void in
                    let log = VGAntiDeleteIndexStore.readLog(transaction, kind: kind, peerId: peerId)
                    var deleted: [VGAntiDeleteExportFile.Deleted] = []
                    var edited: [VGAntiDeleteExportFile.Edited] = []
                    for entry in log.entries {
                        let id = MessageId(peerId: peerId, namespace: entry.namespace, id: entry.id)
                        switch kind {
                        case .deleted:
                            if let item = VGAntiDeleteOperations.exportDeleted(transaction, id: id, entry: entry) {
                                deleted.append(item)
                            }
                        case .edited:
                            if let message = transaction.getMessage(id), let history = VGAntiDeleteMessageState(attributes: message.attributes).history {
                                edited.append(VGAntiDeleteExportFile.Edited(message: id.vgKey, thread: message.threadId, author: message.author.flatMap { EnginePeer($0).debugDisplayTitle }, current: message.text, versions: history.versions.map { VGAntiDeleteExportFile.Version(text: $0.text, date: $0.date) }))
                            }
                        }
                    }
                    if !deleted.isEmpty || !edited.isEmpty {
                        collected.with { accumulator in
                            accumulator.deleted.append(contentsOf: deleted)
                            accumulator.edited.append(contentsOf: edited)
                        }
                    }
                })
            }
            return VGAntiDeleteOperations.value(after: VGAntiDeleteOperations.sequence(signals), {
                return collected.with { accumulator in
                    return (accumulator.deleted, accumulator.edited)
                }
            })
            // The file is encoded off the Postbox queue (the last transaction completes there).
            |> deliverOn(Queue.concurrentDefaultQueue())
            |> map { value -> Data? in
                let file = VGAntiDeleteExportFile(account: accountId.gg, exportedAt: VGAntiDeleteOperations.now(), deleted: value.0, edited: value.1)
                return file.encode()
            }
        }
    }

    private static func exportDeleted(_ transaction: Transaction, id: MessageId, entry: VGAntiDeleteLogEntry) -> VGAntiDeleteExportFile.Deleted? {
        if let message = transaction.getMessage(id) {
            var username: String?
            if let author = message.author {
                username = EnginePeer(author).addressName
            }
            return VGAntiDeleteExportFile.Deleted(message: id.vgKey, thread: message.threadId, date: message.timestamp, deletedAt: entry.time, author: message.author.flatMap { EnginePeer($0).debugDisplayTitle }, username: username, text: message.text, media: vgAntiDeleteMediaToken(message.media))
        }
        if let content = VGAntiDeleteIndexStore.readArchived(transaction, id: id) {
            return VGAntiDeleteExportFile.Deleted(message: id.vgKey, thread: entry.threadId, date: content.date, deletedAt: content.deletedAt, author: content.authorName, username: content.authorUsername, text: content.text, media: content.mediaDescription)
        }
        return nil
    }

    public struct ImportResult: Equatable {
        public var added: Int
        public var skipped: Int
    }

    /// Adds archive entries from an export file. A message that is still in the chat is never
    /// marked as deleted; versions are added only to the message the file describes (same text).
    public static func importFile(postbox: Postbox, accountId: AccountRecordId, file: VGAntiDeleteExportFile) -> Signal<ImportResult, NoError> {
        let result = Atomic<ImportResult>(value: ImportResult(added: 0, skipped: 0))
        var signals: [Signal<Void, NoError>] = []
        let deletedByPeer = Dictionary(grouping: file.deleted, by: { $0.message.peer })
        for (peer, items) in deletedByPeer {
            let peerId = PeerId(vgKey: peer)
            signals.append(postbox.transaction { transaction -> VGAntiDeleteSummary in
                var entries: [VGAntiDeleteLogEntry] = []
                var skipped = 0
                for item in items {
                    let id = MessageId(vgKey: item.message)
                    if transaction.getMessage(id) != nil || VGAntiDeleteIndexStore.readArchived(transaction, id: id) != nil {
                        skipped += 1
                        continue
                    }
                    VGAntiDeleteIndexStore.writeArchived(transaction, id: id, content: VGAntiDeleteArchivedContent(date: item.date, deletedAt: item.deletedAt, authorName: item.author, authorUsername: item.username, text: item.text, mediaDescription: item.media))
                    entries.append(VGAntiDeleteLogEntry(namespace: id.namespace, id: id.id, threadId: item.thread, time: item.deletedAt, source: VGAntiDeleteSource.imported.rawValue, isArchiveOnly: true))
                }
                var summary = VGAntiDeleteIndexStore.readSummary(transaction, kind: .deleted)
                VGAntiDeleteIndexStore.apply(transaction, kind: .deleted, peerId: peerId, entries: entries, summary: &summary)
                VGAntiDeleteIndexStore.writeSummary(transaction, kind: .deleted, summary: summary)
                let added = entries.count
                let _ = result.modify { value in
                    return ImportResult(added: value.added + added, skipped: value.skipped + skipped)
                }
                return summary
            }
            |> map { summary -> Void in
                VGAntiDeleteAccounts.shared.updateSummaries(account: accountId, [.deleted: summary], flushedPeers: [])
                return Void()
            })
        }
        let editedByPeer = Dictionary(grouping: file.edited, by: { $0.message.peer })
        for (peer, items) in editedByPeer {
            let peerId = PeerId(vgKey: peer)
            signals.append(postbox.transaction { transaction -> VGAntiDeleteSummary in
                var entries: [VGAntiDeleteLogEntry] = []
                var skipped = 0
                for item in items {
                    let id = MessageId(vgKey: item.message)
                    guard let message = transaction.getMessage(id), message.text == item.current, VGAntiDeleteMessageState(attributes: message.attributes).history == nil, !item.versions.isEmpty else {
                        skipped += 1
                        continue
                    }
                    let history = VGEditHistoryMessageAttribute(versions: item.versions.map { VGEditVersion(text: $0.text, entities: [], date: $0.date, mediaDescription: nil) })
                    transaction.updateMessage(id, update: { current in
                        return .update(vgStoreMessage(current, attributes: vgReplacingAttribute(current.attributes, with: history)))
                    })
                    entries.append(VGAntiDeleteLogEntry(namespace: id.namespace, id: id.id, threadId: message.threadId, time: item.versions.last?.date ?? message.timestamp, count: Int32(history.versions.count), isOutgoing: !message.flags.contains(.Incoming)))
                }
                var summary = VGAntiDeleteIndexStore.readSummary(transaction, kind: .edited)
                VGAntiDeleteIndexStore.apply(transaction, kind: .edited, peerId: peerId, entries: entries, summary: &summary)
                VGAntiDeleteIndexStore.writeSummary(transaction, kind: .edited, summary: summary)
                let added = entries.count
                let _ = result.modify { value in
                    return ImportResult(added: value.added + added, skipped: value.skipped + skipped)
                }
                return summary
            }
            |> map { summary -> Void in
                VGAntiDeleteAccounts.shared.updateSummaries(account: accountId, [.edited: summary], flushedPeers: [])
                return Void()
            })
        }
        return VGAntiDeleteOperations.value(after: VGAntiDeleteOperations.sequence(signals), {
            return result.with { $0 }
        })
    }
}
