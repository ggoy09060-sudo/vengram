import Foundation
import TelegramCore
import VGCore
import VGFeaturesShared

/// The «Чаты» section. Most of it is read directly by upstream forks through `VGMessagesPolicy`
/// (greeting sticker, channel button, pull to the next channel / topic, «Send as»); here are the
/// parts that go through hook points. «Безлимитные закрепы» — `VGPinnedChats`.
enum VGChatsHandlers {
    /// «История поиска без лимита» keeps up to this many recent chats (upstream: 20). Every entry is
    /// observed when the search opens, so the list is long but never unbounded.
    static let recentSearchCeiling = 200

    static func register() {
        VGLimitHooks.recentSearchLimit.register({ limit in
            if VGMessagesSettings.unlimitedSearchHistory.value {
                return max(limit, VGChatsHandlers.recentSearchCeiling)
            }
            return nil
        })
    }
}
