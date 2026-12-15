import Foundation
import Postbox
import SwiftSignalKit
import TelegramCore
import VGCore
import VGHooks
import VGFeaturesShared

/// Answers Telegram's translation requests with the chosen service. Telegram (the default) answers
/// nil: upstream does the request. Google is used only after the user accepted the notice
/// (`VGMessagesPolicy.translationService`); system translation only on iOS 18+.
enum VGTranslationProviders {
    static func register() {
        VGTranslationHooks.translateTexts.register({ request in
            let service = VGMessagesPolicy.translationService
            if service == .telegram {
                return nil
            }
            return VGTranslationEngine.translate(request.texts, toLang: request.toLang, service: service)
        })
        VGTranslationHooks.translateMessages.register({ request in
            let service = VGMessagesPolicy.translationService
            if service == .telegram {
                return nil
            }
            return VGTranslationProviders.translateMessages(request, service: service)
        })
    }

    /// Like upstream: translates the stored messages and keeps the result in
    /// `TranslationMessageAttribute` (text, poll options and solution, voice transcription), through
    /// `VGStoredMessagesTranslation` (VGFeaturesShared), which the chat translation without Premium
    /// shares. Rich messages (an InstantPage body) are left to Telegram: `vgTranslateMessages`
    /// (VGHooks) sends them to Telegram's translation next to this one.
    static func translateMessages(_ request: VGMessagesTranslationRequest, service: VGTranslationServiceKind) -> Signal<Void, TranslationError> {
        let toLang = request.toLang
        return VGStoredMessagesTranslation.translate(postbox: request.account.postbox, messageIds: request.messageIds, toLang: toLang, translateTexts: { texts in
            return VGTranslationEngine.translate(texts, toLang: toLang, service: service)
        })
    }
}
