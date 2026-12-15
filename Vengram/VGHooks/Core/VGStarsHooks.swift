// Compiled into TelegramCore (filegroup //Vengram/VGHooks:TelegramCoreHookSources).
// The account's Stars balance as features show it («Локальные звёзды»: a number shown on this
// device only). TON balances are never touched.

import Foundation
import SwiftSignalKit
import VGCore

public enum VGStarsHooks {
    /// Policy: the Stars balance shown instead of the real one (first non-nil wins; nil = the real
    /// one). Asked on the main queue on every publish of a Stars balance (`StarsContext`) and on
    /// every read of its `currentState`: answer from memory.
    public static let displayedBalance = VGHookPoint<(StarsAmount) -> StarsAmount?>("stars.displayedBalance")

    /// Every live Stars balance publishes its state again through `displayedBalance` — call after
    /// the shown balance changed. Any thread.
    public static func invalidate() {
        vgStarsBalanceInvalidations.putNext(Void())
    }
}

private let vgStarsBalanceInvalidations = ValuePipe<Void>()

/// GHOST hook target: `StarsContextImpl` (publish) and `StarsContext.currentState` — the state as
/// features show it. A TON state passes as it is.
func vgDisplayedStarsState(_ state: StarsContext.State, ton: Bool) -> StarsContext.State {
    if ton || VGStarsHooks.displayedBalance.isEmpty {
        return state
    }
    for handler in VGStarsHooks.displayedBalance.handlers {
        if let balance = handler(state.balance) {
            var state = state
            state.balance = balance
            return state
        }
    }
    return state
}

/// GHOST hook target: `StarsContextImpl.init`. `republish` runs on the main queue after
/// `VGStarsHooks.invalidate()`. Nil — nothing subscribed — for TON and while no feature changes
/// the shown balance.
func vgObserveStarsBalanceInvalidation(ton: Bool, _ republish: @escaping () -> Void) -> Disposable? {
    if ton || VGStarsHooks.displayedBalance.isEmpty {
        return nil
    }
    return vgStarsBalanceInvalidations.signal().start(next: { _ in
        Queue.mainQueue().async {
            republish()
        }
    })
}
