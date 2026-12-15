import Foundation
import Postbox
import VGCore

/// Stories (compiled into TelegramCore).
public enum VGStoryDeletionHooks {
    /// Another peer's story that the server reported deleted (or answered without), read from the store
    /// just before Telegram drops it. Notification only: Telegram removes the story exactly as upstream.
    /// Called inside a Postbox transaction: handlers only copy what they need and return.
    /// VGAntiDelete («Удалённые истории», after TGExtra).
    public static let storyDeleted = VGHookPoint<(PeerId, Stories.Item) -> Void>("story.deleted")
}

/// `_internal_applyStoryUpdate` (deleted) and `_internal_dropStoryFromActiveList` (missing).
func vgNotifyStoryDeleted(transaction: Transaction, peerId: PeerId, id: Int32) {
    if VGStoryDeletionHooks.storyDeleted.isEmpty {
        return
    }
    var item: Stories.Item?
    for entry in transaction.getStoryItems(peerId: peerId) where entry.id == id {
        if case let .item(value) = entry.value.get(Stories.StoredItem.self) {
            item = value
        }
    }
    if item == nil, case let .item(value) = transaction.getStory(id: StoryId(peerId: peerId, id: id))?.get(Stories.StoredItem.self) {
        item = value
    }
    guard let item, !item.isMy else {
        return
    }
    for handler in VGStoryDeletionHooks.storyDeleted.handlers {
        handler(peerId, item)
    }
}
