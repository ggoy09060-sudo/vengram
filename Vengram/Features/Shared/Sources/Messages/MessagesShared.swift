import Foundation
import TelegramCore
import VGCore

/// The part of VGMessages that the extensions (notification service, share) also link: settings with
/// `.extensions`, NSE handlers, attribute declarations. Owner: W2-3.
public enum VGMessagesShared {
    /// Called from `VGFeaturesShared.registerForApp()` and `.registerForExtension()`; check
    /// `VGCore.environment?.process` for what only one of them needs.
    public static func register() {
        VGMessagesSettings.declare()
        // The verbatim marker can reach Postbox on paths that skip the outgoing transformer: every
        // process that opens an account must be able to decode it.
        VGMessageAttributeHooks.declareEncodables.register({
            vgDeclareMessagesEncodables()
        })
        // SG-H1 (pinned / mention pushes): the decision is `VGNotificationFilter.decision`.
        VGNotificationServiceHooks.content.register({ content, context in
            guard let mode = VGNotificationFilter.decision(isPinnedMessage: context.isPinnedMessage, isMentionOrReply: context.isMentionOrReply, accountId: context.accountId, peerId: context.peerId) else {
                return
            }
            switch mode {
            case .disabled:
                content.isHidden = true
            case .silent:
                content.isSilent = true
            case .standard:
                break
            }
        })
    }
}
