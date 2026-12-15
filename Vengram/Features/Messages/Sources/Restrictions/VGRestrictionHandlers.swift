import Foundation
import Postbox
import SwiftSignalKit
import TelegramCore
import AccountContext
import VGCore
import VGHooks
import VGFeaturesShared

/// Restrictions: every predicate is answered once at its source point (copy protection,
/// platform restrictions, capture protection, screenshot notices, sponsored messages, content
/// consumption), so all screens that ask the same question get the same answer. Copy protection
/// and platform restrictions are lifted always, without a setting; screenshot notices and
/// self-destructing media are left to Telegram (Vengram). Sponsored messages follow their toggle: off answers nil and upstream
/// decides.
enum VGRestrictionHandlers {
    static func register() {
        // Admins and owners too: their settings screens read the raw flag
        // (`ChannelVisibilityController`), so this never hides the real state there.
        VGRestrictionHooks.copyProtection.register({ _ in
            return false
        })
        VGStoryHooks.forwardingDisabled.register({ _ in
            return false
        })

        // Forced protection (a feature that hides a chat from screenshots) registers with a lower
        // order and wins; this one only lifts what the server imposed.
        VGChatScreenHooks.captureProtection.register({ request in
            return request.upstreamValue ? false : nil
        }, order: 900)
        // Vengram: screenshot notices and view-once / self-destructing media behave as in Telegram.
        // Hiding a screenshot from the sender or keeping media the sender chose to self-destruct
        // overrides the other person's choice, so those Ghostgram handlers are not ported.

        // Forwards the server refuses (protected content with the bypass, kept self-destructing media)
        // go as copies on every path: the share sheet of a channel post, profile media, search, the
        // forward panel. The chat's own forward flow converts before it gets here (with its alerts).
        VGOutgoingHooks.forwardCopies.register({ account, messages in
            return VGRestrictionHandlers.forwardCopies(account: account, messages: messages)
        })

        VGChatScreenHooks.showsAdMessages.register({ _, _ in
            return VGMessagesSettings.blockAds.value ? false : nil
        })

        VGRestrictionHooks.peerRestriction.register({ _ in
            return false
        })
        VGRestrictionHooks.messageRestriction.register({ _ in
            return false
        })
    }

    /// nil when the batch has no forwards; otherwise the batch with the forwards that need it replaced
    /// by copies (`VGForwardCopy`), the others as they are.
    static func forwardCopies(account: Account, messages: [EnqueueMessage]) -> Signal<[EnqueueMessage], NoError>? {
        var sourceIds: [MessageId] = []
        var options: ForwardOptionsMessageAttribute?
        for message in messages {
            if case let .forward(source, _, _, attributes, _) = message {
                sourceIds.append(source)
                if options == nil {
                    options = attributes.first(where: { $0 is ForwardOptionsMessageAttribute }) as? ForwardOptionsMessageAttribute
                }
            }
        }
        if sourceIds.isEmpty {
            return nil
        }
        let hideCaptions = options?.hideCaptions ?? false
        return account.postbox.transaction { transaction -> [Message] in
            return sourceIds.compactMap { transaction.getMessage($0) }
        }
        |> mapToSignal { sources -> Signal<[EnqueueMessage], NoError> in
            guard VGForwardCopy.needsCopy(sources) else {
                return .single(messages)
            }
            return VGForwardCopy.convert(messages, sources: sources, account: account, hideCaptions: hideCaptions)
            |> map { result -> [EnqueueMessage] in
                return result.messages
            }
        }
    }

    /// View-once and short-timer media — photo, video, voice, round video — in cloud and secret
    /// chats (`containsSecretMedia`: a timer of a minute or less, or view once). Long chat-wide
    /// timers of secret chats are not «исчезающие медиа» and keep working. The raw answer:
    /// `containsSecretMedia` itself says false (`secretMediaDisplay` above).
    static func isSelfDestructing(_ message: Message) -> Bool {
        return message.vgRawContainsSecretMedia
    }
}
