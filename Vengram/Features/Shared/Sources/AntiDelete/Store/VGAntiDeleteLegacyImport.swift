import Foundation
import Postbox
import SwiftSignalKit
import TelegramCore
import VGCore

/// One-time import of what the old Vengram kept (same bundle id, so its files are in place),
/// per account, off the main thread:
/// - an archived deletion becomes the Vengram attribute of the very message it describes
///   (same chat, id, date and text) — never of another account's message with the same id;
///   without such a message it becomes an archive entry of a chat this account knows;
/// - previous versions, local edits, bookmarks go to their messages (replaced reactions are not
///   imported: the feature was removed on 2026-10-27; their files are only deleted).
/// The plain-text files (secret chat content included) are deleted once every account imported
/// them: from then on everything lives in the encrypted database of its account.
public enum VGAntiDeleteLegacyImport {
    private static let stashName = "vengram_antidelete_legacy.bin"
    private static let chunkSize = 300

    private struct Sources {
        var deleted: [VGLegacyDeletedEntry] = []
        var edits: [VGLegacyEditEntry] = []
        var localEdits: [VGLegacyLocalEdit] = []
        var bookmarks: [VGLegacyBookmark] = []

        var isEmpty: Bool {
            return self.deleted.isEmpty && self.edits.isEmpty && self.localEdits.isEmpty && self.bookmarks.isEmpty
        }
    }

    private static var cachedSources: Sources?

    private static var documentsPath: String? {
        return FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first?.path
    }

    private static var stashPath: String? {
        return VGAntiDeleteLegacyImport.documentsPath.map { $0 + "/" + VGAntiDeleteLegacyImport.stashName }
    }

    /// The global migration (main thread) hands over the UserDefaults blobs; they are written to
    /// the stash on the anti-delete queue and only then removed from UserDefaults.
    public static func stash(editHistory: Data?, archiveMirror: Data?, didStash: @escaping () -> Void) {
        let stash = VGAntiDeleteLegacyStash(editHistory: editHistory, archiveMirror: archiveMirror)
        if stash.isEmpty {
            didStash()
            return
        }
        VGAntiDeleteAccounts.shared.queue.justDispatch {
            guard let path = VGAntiDeleteLegacyImport.stashPath else {
                return
            }
            do {
                try stash.encode().write(to: URL(fileURLWithPath: path), options: [.atomic])
                didStash()
            } catch {
                VGLog.warning("antiDelete", "legacy stash failed, the old data stays in place")
            }
        }
    }

    private static func readFile(_ name: String) -> Data? {
        guard let documentsPath = VGAntiDeleteLegacyImport.documentsPath else {
            return nil
        }
        return try? Data(contentsOf: URL(fileURLWithPath: documentsPath + "/" + name))
    }

    /// Anti-delete queue.
    private static func loadSources() -> Sources {
        if let cached = VGAntiDeleteLegacyImport.cachedSources {
            return cached
        }
        var sources = Sources()
        var stash: VGAntiDeleteLegacyStash?
        if let path = VGAntiDeleteLegacyImport.stashPath, let data = try? Data(contentsOf: URL(fileURLWithPath: path)) {
            stash = VGAntiDeleteLegacyStash(data: data)
        }
        for name in VGAntiDeleteLegacyParser.deletedArchiveFiles {
            if let data = VGAntiDeleteLegacyImport.readFile(name) {
                let entries = VGAntiDeleteLegacyParser.deletedArchive(data)
                if !entries.isEmpty {
                    sources.deleted = entries
                    break
                }
            }
        }
        if sources.deleted.isEmpty, let mirror = stash?.archiveMirror {
            sources.deleted = VGAntiDeleteLegacyParser.deletedArchive(mirror)
        }
        if let editHistory = stash?.editHistory {
            sources.edits = VGAntiDeleteLegacyParser.editHistory(editHistory)
        }
        if let data = VGAntiDeleteLegacyImport.readFile(VGAntiDeleteLegacyParser.localEditsFile) {
            sources.localEdits = VGAntiDeleteLegacyParser.localEdits(data)
        }
        if let data = VGAntiDeleteLegacyImport.readFile(VGAntiDeleteLegacyParser.bookmarksFile) {
            sources.bookmarks = VGAntiDeleteLegacyParser.bookmarks(data)
        }
        VGAntiDeleteLegacyImport.cachedSources = sources
        return sources
    }

    /// Account start (app). Runs once per account; does nothing when there is nothing old.
    static func importIfNeeded(accountId: AccountRecordId, postbox: Postbox) {
        VGAntiDeleteAccounts.shared.queue.justDispatch {
            if VGAntiDeleteSettings.legacyImportDone.value(for: accountId.gg) {
                return
            }
            let sources = VGAntiDeleteLegacyImport.loadSources()
            if sources.isEmpty {
                VGAntiDeleteSettings.legacyImportDone.set(true, for: accountId.gg)
                VGAntiDeleteLegacyImport.removeFilesIfEveryAccountImported()
                return
            }
            // Read here, not inside a transaction (a directory listing).
            let isSingleAccount = VGLegacyAccounts.isSingleAccount
            var signals: [Signal<Never, NoError>] = []
            var offset = 0
            while offset < sources.deleted.count {
                let chunk = Array(sources.deleted[offset ..< min(offset + VGAntiDeleteLegacyImport.chunkSize, sources.deleted.count)])
                signals.append(postbox.transaction { transaction -> Void in
                    VGAntiDeleteLegacyImport.importDeleted(transaction, entries: chunk)
                } |> ignoreValues)
                offset += VGAntiDeleteLegacyImport.chunkSize
            }
            signals.append(postbox.transaction { transaction -> Void in
                VGAntiDeleteLegacyImport.importOthers(transaction, sources: sources, isSingleAccount: isSingleAccount)
            } |> ignoreValues)

            var chain: Signal<Never, NoError> = .complete()
            for signal in signals {
                chain = chain |> then(signal)
            }
            let _ = (chain |> deliverOn(VGAntiDeleteAccounts.shared.queue)).start(completed: {
                VGAntiDeleteSettings.legacyImportDone.set(true, for: accountId.gg)
                VGLog.info("antiDelete", "legacy archive imported into an account")
                // Summaries changed under the account: reload them.
                let _ = (postbox.transaction { transaction -> [VGAntiDeleteLogKind: VGAntiDeleteSummary] in
                    var result: [VGAntiDeleteLogKind: VGAntiDeleteSummary] = [:]
                    for kind in VGAntiDeleteLogKind.allCases {
                        result[kind] = VGAntiDeleteIndexStore.readSummary(transaction, kind: kind)
                    }
                    return result
                } |> deliverOn(VGAntiDeleteAccounts.shared.queue)).start(next: { summaries in
                    VGAntiDeleteAccounts.shared.updateSummaries(account: accountId, summaries, flushedPeers: [])
                    VGAntiDeleteLegacyImport.removeFilesIfEveryAccountImported()
                })
            })
        }
    }

    /// The message an old record describes in this account, if it is really that message.
    private static func matchingMessage(_ transaction: Transaction, peerId: PeerId, id: Int32, timestamp: Int32, text: String) -> Message? {
        let namespaces: [MessageId.Namespace]
        if peerId.namespace == Namespaces.Peer.SecretChat {
            namespaces = [Namespaces.Message.SecretIncoming, Namespaces.Message.Local]
        } else {
            namespaces = [Namespaces.Message.Cloud]
        }
        for namespace in namespaces {
            guard let message = transaction.getMessage(MessageId(peerId: peerId, namespace: namespace, id: id)) else {
                continue
            }
            if timestamp != 0 && message.timestamp != timestamp {
                continue
            }
            if !text.isEmpty && message.text != text {
                continue
            }
            return message
        }
        return nil
    }

    private static func importDeleted(_ transaction: Transaction, entries: [VGLegacyDeletedEntry]) {
        var summary = VGAntiDeleteIndexStore.readSummary(transaction, kind: .deleted)
        var byPeer: [PeerId: [VGAntiDeleteLogEntry]] = [:]
        for entry in entries {
            let peerId = PeerId(vgKey: entry.peer)
            // Only chats this account knows: the old archive mixed all accounts.
            if transaction.getPeer(peerId) == nil {
                continue
            }
            let deletedAt = entry.deletedAt != 0 ? entry.deletedAt : entry.timestamp
            if let message = VGAntiDeleteLegacyImport.matchingMessage(transaction, peerId: peerId, id: entry.messageId, timestamp: entry.timestamp, text: entry.text) {
                if !message.vgIsDeleted {
                    transaction.updateMessage(message.id, update: { current in
                        return .update(vgStoreMessage(current, attributes: vgReplacingAttribute(current.attributes, with: VGDeletedMessageAttribute(deletedAt: deletedAt, source: .imported))))
                    })
                }
                byPeer[peerId, default: []].append(VGAntiDeleteLogEntry(namespace: message.id.namespace, id: message.id.id, threadId: message.threadId, time: deletedAt, source: VGAntiDeleteSource.imported.rawValue, isOutgoing: !message.flags.contains(.Incoming)))
            } else {
                let id = MessageId(peerId: peerId, namespace: Namespaces.Message.Cloud, id: entry.messageId)
                if transaction.getMessage(id) != nil {
                    // A live message with the same id but other content: not ours to mark.
                    continue
                }
                VGAntiDeleteIndexStore.writeArchived(transaction, id: id, content: VGAntiDeleteArchivedContent(date: entry.timestamp, deletedAt: deletedAt, authorName: entry.authorName, authorUsername: entry.authorUsername, text: entry.text, mediaDescription: entry.mediaDescription))
                byPeer[peerId, default: []].append(VGAntiDeleteLogEntry(namespace: id.namespace, id: id.id, threadId: entry.threadId, time: deletedAt, source: VGAntiDeleteSource.imported.rawValue, isArchiveOnly: true))
            }
        }
        for (peerId, logEntries) in byPeer {
            VGAntiDeleteIndexStore.apply(transaction, kind: .deleted, peerId: peerId, entries: logEntries, summary: &summary)
        }
        VGAntiDeleteIndexStore.writeSummary(transaction, kind: .deleted, summary: summary)
    }

    /// Whether a message id names the same message in every account: channels (and supergroups) number
    /// their messages themselves; private chats, basic groups and secret chats use the account's own
    /// counter, so the same id in another account is another message.
    private static func idIsSharedByAccounts(_ id: MessageId) -> Bool {
        return id.peerId.namespace == Namespaces.Peer.CloudChannel
    }

    /// The old edit records carry no date or text of the message itself: in a chat with per-account ids
    /// and several accounts, only a message that was edited and already existed at the first recorded
    /// edit can be the one (the device clock may be behind the server: 15 minutes of slack).
    private static func mayBeRecordedEditedMessage(_ message: Message, firstEditDate: Int32) -> Bool {
        if !message.attributes.contains(where: { $0 is EditedMessageAttribute }) {
            return false
        }
        if firstEditDate != 0 && message.timestamp > firstEditDate + 15 * 60 {
            return false
        }
        return true
    }

    private static func importOthers(_ transaction: Transaction, sources: Sources, isSingleAccount: Bool) {
        let now = Int32(Date().timeIntervalSince1970)

        var editedSummary = VGAntiDeleteIndexStore.readSummary(transaction, kind: .edited)
        var editedByPeer: [PeerId: [VGAntiDeleteLogEntry]] = [:]
        for entry in sources.edits {
            let id = MessageId(vgKey: entry.message)
            guard transaction.getPeer(id.peerId) != nil, let message = transaction.getMessage(id) else {
                continue
            }
            if !isSingleAccount && !VGAntiDeleteLegacyImport.idIsSharedByAccounts(id) && !VGAntiDeleteLegacyImport.mayBeRecordedEditedMessage(message, firstEditDate: entry.versions.first?.date ?? 0) {
                // Another account's message with the same id: not ours to attach versions to.
                continue
            }
            if VGAntiDeleteMessageState(attributes: message.attributes).history != nil {
                continue
            }
            let history = VGEditHistoryMessageAttribute(versions: entry.versions.map { VGEditVersion(text: $0.text, entities: [], date: $0.date, mediaDescription: nil) })
            transaction.updateMessage(id, update: { current in
                return .update(vgStoreMessage(current, attributes: vgReplacingAttribute(current.attributes, with: history)))
            })
            editedByPeer[id.peerId, default: []].append(VGAntiDeleteLogEntry(namespace: id.namespace, id: id.id, threadId: message.threadId, time: entry.versions.last?.date ?? message.timestamp, count: Int32(history.versions.count), isOutgoing: !message.flags.contains(.Incoming)))
        }
        for (peerId, entries) in editedByPeer {
            VGAntiDeleteIndexStore.apply(transaction, kind: .edited, peerId: peerId, entries: entries, summary: &editedSummary)
        }
        VGAntiDeleteIndexStore.writeSummary(transaction, kind: .edited, summary: editedSummary)

        for entry in sources.localEdits {
            let id = MessageId(vgKey: entry.message)
            // A local edit keeps only its new text: nothing to check the message against. With several
            // accounts it is taken only where ids are the same message in every account.
            if !isSingleAccount && !VGAntiDeleteLegacyImport.idIsSharedByAccounts(id) {
                continue
            }
            guard transaction.getPeer(id.peerId) != nil, let message = transaction.getMessage(id) else {
                continue
            }
            if VGAntiDeleteMessageState(attributes: message.attributes).localEdit != nil {
                continue
            }
            transaction.updateMessage(id, update: { current in
                return .update(vgStoreMessage(current, attributes: vgReplacingAttribute(current.attributes, with: VGLocalEditMessageAttribute(text: entry.text, entities: [], date: now, isActive: true))))
            })
        }

        var bookmarks = VGAntiDeleteIndexStore.readBookmarks(transaction)
        var evicted: [VGBookmarkEntry] = []
        for entry in sources.bookmarks {
            let id = MessageId(vgKey: entry.message)
            if entry.messageDate == 0 && !isSingleAccount && !VGAntiDeleteLegacyImport.idIsSharedByAccounts(id) {
                // No date to check the message against, and the id may be another account's message.
                continue
            }
            guard transaction.getPeer(id.peerId) != nil, let message = transaction.getMessage(id) else {
                continue
            }
            if entry.messageDate != 0 && message.timestamp != entry.messageDate {
                continue
            }
            let createdAt = entry.createdAt != 0 ? entry.createdAt : now
            transaction.updateMessage(id, update: { current in
                return .update(vgStoreMessage(current, attributes: vgReplacingAttribute(current.attributes, with: VGBookmarkMessageAttribute(title: entry.title, createdAt: createdAt, isActive: true))))
            })
            evicted.append(contentsOf: bookmarks.set(VGBookmarkEntry(message: entry.message, threadId: message.threadId, title: entry.title, createdAt: createdAt, messageDate: message.timestamp)))
        }
        // Over the cap: the oldest lose their mark as well (a later import may bring one back, so only
        // what is not in the list in the end).
        let kept = Set(bookmarks.entries.map(\.message))
        VGAntiDeleteIndexStore.deactivateBookmarks(transaction, evicted.filter { !kept.contains($0.message) }, now: now)
        VGAntiDeleteIndexStore.writeBookmarks(transaction, list: bookmarks)
    }

    /// Deletes the old plain-text files once no registered account still needs them.
    private static func removeFilesIfEveryAccountImported() {
        for account in VGSettingsStore.shared.registeredAccounts where !VGAntiDeleteSettings.legacyImportDone.value(for: account) {
            return
        }
        guard let documentsPath = VGAntiDeleteLegacyImport.documentsPath else {
            return
        }
        var names = VGAntiDeleteLegacyParser.deletedArchiveFiles
        names.append(VGAntiDeleteLegacyParser.localEditsFile)
        names.append(VGAntiDeleteLegacyParser.bookmarksFile)
        names.append(contentsOf: VGAntiDeleteLegacyParser.editedReactionsFiles)
        names.append(contentsOf: VGAntiDeleteLegacyParser.deletedReactionsFiles)
        names.append(VGAntiDeleteLegacyImport.stashName)
        for name in names {
            let path = documentsPath + "/" + name
            if FileManager.default.fileExists(atPath: path) {
                let _ = try? FileManager.default.removeItem(atPath: path)
            }
        }
        VGAntiDeleteLegacyImport.cachedSources = nil
    }
}
