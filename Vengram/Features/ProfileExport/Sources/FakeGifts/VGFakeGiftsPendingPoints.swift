import Foundation
import SwiftSignalKit
import Postbox
import TelegramCore
import VGCore

// Handlers for the two points of requests/W4-1.md R2 (added by W4-R, Vengram/VGHooks/Core/VGGiftHooks.swift):
//   - `VGGiftHooks.hasLocalGifts` — the own profile shows its "Gifts" tab when it has only fake
//     gifts (the tab is decided in the frozen PeerInfoData.swift from the server's gift count);
//   - `VGGiftHooks.invalidate()` — an open own profile re-publishes its gift list after a fake gift
//     was added, edited or deleted (otherwise it updates on its next page load).

enum VGFakeGiftsPendingPoints {
    static func register() {
        VGGiftHooks.hasLocalGifts.register({ account, peerId in
            guard VGFakeGiftsSettings.isEnabled.value, peerId == account.peerId else {
                return false
            }
            return !VGFakeGiftsStore.shared.resolvedGifts(accountPeerId: peerId).isEmpty
        })
    }

    /// The store published a new list for an account.
    static func storeDidChange() {
        VGGiftHooks.invalidate()
    }
}
