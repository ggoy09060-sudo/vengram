// Compiled into TopMessageReactions (filegroup //Vengram/Features/Interface:TopMessageReactionsPointSources).
// Owner: W2-5 («Свои недавние реакции»).

import Foundation
import SwiftSignalKit
import TelegramCore
import AccountContext
import VGCore

public enum VGRecentReactionsHooks {
    /// Transformer of the "top" reactions a message's reaction panel starts with (Telegram's
    /// cloud list). Called once per panel: return signals, keep resolved files cached.
    public static let topReactions = VGHookPoint<(Signal<[RecentReactionItem], NoError>, AccountContext, EngineRawMessage) -> Signal<[RecentReactionItem], NoError>>("reactions.top")
}

func vgTopReactions(_ signal: Signal<[RecentReactionItem], NoError>, context: AccountContext, message: EngineRawMessage) -> Signal<[RecentReactionItem], NoError> {
    if VGRecentReactionsHooks.topReactions.isEmpty {
        return signal
    }
    var result = signal
    for handler in VGRecentReactionsHooks.topReactions.handlers {
        result = handler(result, context, message)
    }
    return result
}
