import Foundation
import UIKit
import Postbox
import SwiftSignalKit
import TelegramCore
import AccountContext
import ChatMessageItemCommon
import VGCore
import VGHooks
import VGFeaturesShared

/// Input field and gestures:
/// - SG-F8 «Отправка по Return» — `VGInputPanelHooks.sendOnReturn` (chat and attachment composers);
/// - SG-G6 «Скрыть кнопку записи» — `VGInputPanelHooks.hidesRecordButton`;
/// - SG-G7 «Без эффекта удаления» — `VGChatScreenHooks.deleteEffect`;
/// - SG-G2 double tap on an own message → edit (`VGMessageGestureHooks.tap`), SG-G10 no
///   picture-in-picture swipe (`VGGalleryHooks.swipeToPictureInPicture`);
/// - SG-E2 the quick translate button beside a bubble (`VGMessageDecorationHooks.translateButtonLanguage`).
enum VGInputAndGestures {
    static func register() {
        VGInputPanelHooks.sendOnReturn.register({ request in
            if VGMessagesSettings.sendOnReturn.value {
                // Shift+Return still makes a new line on hardware keyboards.
                return !request.modifierFlags.contains(.shift)
            }
            return nil
        })
        VGInputPanelHooks.hidesRecordButton.register({ _ in
            return VGMessagesSettings.hideRecordButton.value
        })
        VGChatScreenHooks.deleteEffect.register({ _ in
            return VGMessagesSettings.disableDeleteEffect.value ? false : nil
        })
        VGMessageGestureHooks.tap.register({ request in
            guard request.tapCount == 2, let action = VGInputAndGestures.doubleTapAction(message: request.message, context: request.context) else {
                return false
            }
            switch action {
            case .edit:
                return request.startEditing()
            }
        })
        VGGalleryHooks.swipeToPictureInPicture.register({ context in
            return VGInputAndGestures.allowsSwipeToPictureInPicture(context: context)
        })
        VGMessageDecorationHooks.translateButtonLanguage.register({ message, context in
            return VGQuickTranslateButton.sourceLanguage(message: message, context: context)
        })
    }

    enum DoubleTapAction {
        case edit
    }

    /// SG-G2: what a double tap on `message` does instead of the quick reaction; nil = upstream.
    static func doubleTapAction(message: Message, context: AccountContext) -> DoubleTapAction? {
        guard VGMessagesSettings.doubleTapToEdit.value else {
            return nil
        }
        if message.effectivelyIncoming(context.account.peerId) {
            return nil
        }
        if message.id.namespace != Namespaces.Message.Cloud {
            return nil
        }
        if message.text.isEmpty && !message.media.contains(where: { $0 is TelegramMediaImage || $0 is TelegramMediaFile }) {
            return nil
        }
        // The rule behind Telegram's own «Edit» (time limit, forwards, stickers, round videos, rights
        // in channels and gigagroups): what cannot be edited keeps the double-tap reaction.
        let limits = EngineConfiguration.Limits(context.currentLimitsConfiguration.with { $0 })
        if !canEditMessage(accountPeerId: context.account.peerId, limitsConfiguration: limits, message: message) {
            return nil
        }
        return .edit
    }

    /// SG-G10: false = a vertical swipe on a gallery video dismisses it instead of starting
    /// picture-in-picture; nil = upstream.
    static func allowsSwipeToPictureInPicture(context: AccountContext) -> Bool? {
        return VGMessagesSettings.disableVideoPipSwipe.value ? false : nil
    }
}
