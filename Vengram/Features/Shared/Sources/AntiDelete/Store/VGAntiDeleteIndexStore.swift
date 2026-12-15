import Foundation
import Postbox
import SwiftSignalKit
import TelegramCore
import VGCore

/// The anti-delete index inside the account's own Postbox (ItemCache): encrypted like the rest of
/// the account, removed together with it, readable reactively through `combinedView`.
/// Collection ids 120–124 belong to Vengram (upstream uses 0…59, `Namespaces.CachedItemCollection`).
public enum VGAntiDeleteIndexStore {
    static let deletedLogsCollection: Int8 = 120
    static let editedLogsCollection: Int8 = 121
    static let bookmarksCollection: Int8 = 122
    static let archivedCollection: Int8 = 123
    static let summariesCollection: Int8 = 124

    private static func logsCollection(_ kind: VGAntiDeleteLogKind) -> Int8 {
        switch kind {
        case .deleted:
            return VGAntiDeleteIndexStore.deletedLogsCollection
        case .edited:
            return VGAntiDeleteIndexStore.editedLogsCollection
        }
    }

    private static func peerKey(_ peerId: PeerId) -> ValueBoxKey {
        let key = peerId.vgKey
        let result = ValueBoxKey(length: 4 + 8)
        result.setInt32(0, value: key.namespace)
        result.setInt64(4, value: key.id)
        return result
    }

    private static func messageKey(_ id: MessageId) -> ValueBoxKey {
        let key = id.peerId.vgKey
        let result = ValueBoxKey(length: 4 + 8 + 4 + 4)
        result.setInt32(0, value: key.namespace)
        result.setInt64(4, value: key.id)
        result.setInt32(12, value: id.namespace)
        result.setInt32(16, value: id.id)
        return result
    }

    private static func singleKey(_ value: UInt8) -> ValueBoxKey {
        let result = ValueBoxKey(length: 1)
        result.setUInt8(0, value: value)
        return result
    }

    // MARK: Entry ids (also the keys of reactive views)

    public static func logEntryId(kind: VGAntiDeleteLogKind, peerId: PeerId) -> ItemCacheEntryId {
        return ItemCacheEntryId(collectionId: VGAntiDeleteIndexStore.logsCollection(kind), key: VGAntiDeleteIndexStore.peerKey(peerId))
    }

    public static func summaryEntryId(kind: VGAntiDeleteLogKind) -> ItemCacheEntryId {
        return ItemCacheEntryId(collectionId: VGAntiDeleteIndexStore.summariesCollection, key: VGAntiDeleteIndexStore.singleKey(kind.rawValue))
    }

    public static var bookmarksEntryId: ItemCacheEntryId {
        return ItemCacheEntryId(collectionId: VGAntiDeleteIndexStore.bookmarksCollection, key: VGAntiDeleteIndexStore.singleKey(0))
    }

    public static func archivedEntryId(_ id: MessageId) -> ItemCacheEntryId {
        return ItemCacheEntryId(collectionId: VGAntiDeleteIndexStore.archivedCollection, key: VGAntiDeleteIndexStore.messageKey(id))
    }

    // MARK: Read / write (inside a transaction)

    public static func readLog(_ transaction: Transaction, kind: VGAntiDeleteLogKind, peerId: PeerId) -> VGAntiDeletePeerLog {
        guard let entry = transaction.retrieveItemCacheEntry(id: VGAntiDeleteIndexStore.logEntryId(kind: kind, peerId: peerId)) else {
            return VGAntiDeletePeerLog()
        }
        return VGAntiDeletePeerLog(data: entry.data) ?? VGAntiDeletePeerLog()
    }

    static func writeLog(_ transaction: Transaction, kind: VGAntiDeleteLogKind, peerId: PeerId, log: VGAntiDeletePeerLog) {
        let id = VGAntiDeleteIndexStore.logEntryId(kind: kind, peerId: peerId)
        if log.isEmpty {
            transaction.removeItemCacheEntry(id: id)
        } else {
            transaction.putItemCacheEntry(id: id, entry: CodableEntry(data: log.encode()))
        }
    }

    public static func readSummary(_ transaction: Transaction, kind: VGAntiDeleteLogKind) -> VGAntiDeleteSummary {
        guard let entry = transaction.retrieveItemCacheEntry(id: VGAntiDeleteIndexStore.summaryEntryId(kind: kind)) else {
            return VGAntiDeleteSummary()
        }
        return VGAntiDeleteSummary(data: entry.data) ?? VGAntiDeleteSummary()
    }

    static func writeSummary(_ transaction: Transaction, kind: VGAntiDeleteLogKind, summary: VGAntiDeleteSummary) {
        let id = VGAntiDeleteIndexStore.summaryEntryId(kind: kind)
        if summary.peers.isEmpty {
            transaction.removeItemCacheEntry(id: id)
        } else {
            transaction.putItemCacheEntry(id: id, entry: CodableEntry(data: summary.encode()))
        }
    }

    public static func readBookmarks(_ transaction: Transaction) -> VGBookmarkList {
        guard let entry = transaction.retrieveItemCacheEntry(id: VGAntiDeleteIndexStore.bookmarksEntryId) else {
            return VGBookmarkList()
        }
        return VGBookmarkList(data: entry.data) ?? VGBookmarkList()
    }

    static func writeBookmarks(_ transaction: Transaction, list: VGBookmarkList) {
        if list.isEmpty {
            transaction.removeItemCacheEntry(id: VGAntiDeleteIndexStore.bookmarksEntryId)
        } else {
            transaction.putItemCacheEntry(id: VGAntiDeleteIndexStore.bookmarksEntryId, entry: CodableEntry(data: list.encode()))
        }
    }

    /// Bookmarks the list's cap pushed out lose their mark on the message too: a «🔖» that no list
    /// shows would be a bookmark the user can not find.
    static func deactivateBookmarks(_ transaction: Transaction, _ entries: [VGBookmarkEntry], now: Int32) {
        for entry in entries {
            transaction.updateMessage(MessageId(vgKey: entry.message), update: { current in
                let isActive = current.attributes.contains(where: { attribute in
                    return (attribute as? VGBookmarkMessageAttribute)?.isActive == true
                })
                if !isActive {
                    return .skip
                }
                return .update(vgStoreMessage(current, attributes: vgReplacingAttribute(current.attributes, with: VGBookmarkMessageAttribute(title: "", createdAt: now, isActive: false))))
            })
        }
    }

    public static func readArchived(_ transaction: Transaction, id: MessageId) -> VGAntiDeleteArchivedContent? {
        guard let entry = transaction.retrieveItemCacheEntry(id: VGAntiDeleteIndexStore.archivedEntryId(id)) else {
            return nil
        }
        return VGAntiDeleteArchivedContent(data: entry.data)
    }

    static func writeArchived(_ transaction: Transaction, id: MessageId, content: VGAntiDeleteArchivedContent?) {
        let entryId = VGAntiDeleteIndexStore.archivedEntryId(id)
        if let content {
            transaction.putItemCacheEntry(id: entryId, entry: CodableEntry(data: content.encode()))
        } else {
            transaction.removeItemCacheEntry(id: entryId)
        }
    }

    /// Adds entries of one chat and updates the summary. Returns the new summary and what the cap
    /// pushed out (their messages are deleted for real by the caller: nothing lists them anymore).
    @discardableResult
    static func apply(_ transaction: Transaction, kind: VGAntiDeleteLogKind, peerId: PeerId, entries: [VGAntiDeleteLogEntry], summary: inout VGAntiDeleteSummary) -> [VGAntiDeleteLogEntry] {
        var log = VGAntiDeleteIndexStore.readLog(transaction, kind: kind, peerId: peerId)
        let dropped = log.upsert(entries)
        VGAntiDeleteIndexStore.writeLog(transaction, kind: kind, peerId: peerId, log: log)
        summary.update(peer: peerId.vgKey, log: log)
        return dropped
    }

    /// Removes entries of one chat and updates the summary.
    static func remove(_ transaction: Transaction, kind: VGAntiDeleteLogKind, peerId: PeerId, refs: Set<VGAntiDeleteMessageRef>, summary: inout VGAntiDeleteSummary) {
        if refs.isEmpty {
            return
        }
        var log = VGAntiDeleteIndexStore.readLog(transaction, kind: kind, peerId: peerId)
        if log.remove(refs) == 0 {
            return
        }
        VGAntiDeleteIndexStore.writeLog(transaction, kind: kind, peerId: peerId, log: log)
        summary.update(peer: peerId.vgKey, log: log)
    }

    // MARK: Reactive reads (UI)

    public static func summarySignal(postbox: Postbox, kind: VGAntiDeleteLogKind) -> Signal<VGAntiDeleteSummary, NoError> {
        let key = PostboxViewKey.cachedItem(VGAntiDeleteIndexStore.summaryEntryId(kind: kind))
        return postbox.combinedView(keys: [key])
        |> map { views -> VGAntiDeleteSummary in
            guard let view = views.views[key] as? CachedItemView, let value = view.value else {
                return VGAntiDeleteSummary()
            }
            return VGAntiDeleteSummary(data: value.data) ?? VGAntiDeleteSummary()
        }
        |> distinctUntilChanged
    }

    public static func logSignal(postbox: Postbox, kind: VGAntiDeleteLogKind, peerId: PeerId) -> Signal<VGAntiDeletePeerLog, NoError> {
        let key = PostboxViewKey.cachedItem(VGAntiDeleteIndexStore.logEntryId(kind: kind, peerId: peerId))
        return postbox.combinedView(keys: [key])
        |> map { views -> VGAntiDeletePeerLog in
            guard let view = views.views[key] as? CachedItemView, let value = view.value else {
                return VGAntiDeletePeerLog()
            }
            return VGAntiDeletePeerLog(data: value.data) ?? VGAntiDeletePeerLog()
        }
        |> distinctUntilChanged
    }

    public static func bookmarksSignal(postbox: Postbox) -> Signal<VGBookmarkList, NoError> {
        let key = PostboxViewKey.cachedItem(VGAntiDeleteIndexStore.bookmarksEntryId)
        return postbox.combinedView(keys: [key])
        |> map { views -> VGBookmarkList in
            guard let view = views.views[key] as? CachedItemView, let value = view.value else {
                return VGBookmarkList()
            }
            return VGBookmarkList(data: value.data) ?? VGBookmarkList()
        }
        |> distinctUntilChanged
    }
}
