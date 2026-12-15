// Multi-account: a gate before switching accounts (Face ID) and the account preview in Settings.
// Applied in SharedAccountContext. Hiding accounts from the UI («двойное дно») was removed with the
// feature (owner, 2026-10-27): nothing changes which accounts Telegram sees.

import Foundation
import SwiftSignalKit
import TelegramCore
import AccountContext
import VGCore

public enum VGAccountsHooks {
    /// Gate before switching to another account. Return `true` to take over: run your check,
    /// then call `proceed()` (which switches without asking again).
    public static let switchGate = VGHookPoint<(AccountRecordId, @escaping () -> Void) -> Bool>("accounts.switchGate")

    /// Policy (any `true`): a long press on another account in Settings shows its menu without the
    /// preview of that account's chat list (the preview would show the account before the switch
    /// gate asked anything). Main thread.
    public static let hidesAccountPreview = VGHookPoint<(AccountRecordId) -> Bool>("accounts.hidesAccountPreview")

    /// `false` while the point is empty (upstream).
    public static func hidesPreview(of id: AccountRecordId) -> Bool {
        if VGAccountsHooks.hidesAccountPreview.isEmpty {
            return false
        }
        for handler in VGAccountsHooks.hidesAccountPreview.handlers {
            if handler(id) {
                return true
            }
        }
        return false
    }

    private static var switchBypassId: AccountRecordId?

    /// Main thread. `true` = a gate took over; the call site returns and `proceed` re-enters it.
    public static func interceptSwitch(to id: AccountRecordId, proceed: @escaping () -> Void) -> Bool {
        if VGAccountsHooks.switchGate.isEmpty {
            return false
        }
        if VGAccountsHooks.switchBypassId == id {
            VGAccountsHooks.switchBypassId = nil
            return false
        }
        let continuation: () -> Void = {
            VGAccountsHooks.switchBypassId = id
            proceed()
        }
        for handler in VGAccountsHooks.switchGate.handlers {
            if handler(id, continuation) {
                return true
            }
        }
        return false
    }
}
