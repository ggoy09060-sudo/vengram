import Foundation
import UIKit
import Display
import SwiftSignalKit
import TelegramCore
import TelegramPresentationData
import AccountContext
import PresentationDataUtils
import TranslateUI
import VGCore
import VGHooks
import VGSettingsUI
import VGFeaturesShared

/// The service choice of the «Перевод» tab. Google is a third-party service: before it is used the
/// user sees what is sent where and confirms; declining keeps Telegram. A Google choice migrated
/// from the old client asks once at launch (nothing goes to Google until then).
enum VGTranslationMenu {
    static func register() {
        VGLifecycleHooks.rootControllersDidLoad.register({ context, _ in
            VGTranslationMenu.askMigratedConsentIfNeeded(context: context)
        })
    }

    static func serviceTitle(_ kind: VGTranslationServiceKind) -> String {
        switch kind {
        case .telegram:
            return VGStrings.Translation.Menu.serviceTelegram
        case .google:
            return VGStrings.Translation.Menu.serviceGoogle
        case .system:
            return VGStrings.Translation.Menu.serviceSystem
        }
    }

    static func chooseService(menuContext: VGMenuContext) {
        let context = menuContext.context
        vgPresentActionSheet(context: context, title: VGStrings.Translation.Menu.service, actions: [
            (VGTranslationMenu.serviceTitle(.telegram), false, {
                VGMessagesSettings.translationService.set(VGTranslationServiceKind.telegram.rawValue)
            }),
            (VGTranslationMenu.serviceTitle(.google), false, {
                VGTranslationMenu.confirmGoogle(context: context, present: { menuContext.present($0) })
            }),
            (VGTranslationMenu.serviceTitle(.system), false, {
                if #available(iOS 18.0, *) {
                    VGMessagesSettings.translationService.set(VGTranslationServiceKind.system.rawValue)
                } else {
                    menuContext.presentToast(VGStrings.Translation.systemUnavailable)
                }
            })
        ], present: { menuContext.present($0) })
    }

    static func confirmGoogle(context: AccountContext, present: @escaping (ViewController) -> Void) {
        if VGMessagesSettings.translationThirdPartyAccepted.value {
            VGMessagesSettings.translationService.set(VGTranslationServiceKind.google.rawValue)
            return
        }
        let presentationData = context.sharedContext.currentPresentationData.with { $0 }
        present(textAlertController(context: context, title: VGStrings.Translation.Consent.title, text: VGStrings.Translation.Consent.text, actions: [
            TextAlertAction(type: .genericAction, title: presentationData.strings.Common_Cancel, action: {}),
            TextAlertAction(type: .defaultAction, title: VGStrings.Translation.Consent.accept, action: {
                VGMessagesSettings.translationThirdPartyAccepted.set(true)
                VGMessagesSettings.translationService.set(VGTranslationServiceKind.google.rawValue)
            })
        ]))
    }

    private static var askedMigratedConsent = false

    private static func askMigratedConsentIfNeeded(context: AccountContext) {
        if VGTranslationMenu.askedMigratedConsent {
            return
        }
        VGTranslationMenu.askedMigratedConsent = true
        guard VGMessagesSettings.translationService.value == VGTranslationServiceKind.google.rawValue, !VGMessagesSettings.translationThirdPartyAccepted.value else {
            return
        }
        let presentationData = context.sharedContext.currentPresentationData.with { $0 }
        let alert = textAlertController(context: context, title: VGStrings.Translation.Consent.title, text: VGStrings.Translation.Consent.text, actions: [
            TextAlertAction(type: .genericAction, title: presentationData.strings.Common_Cancel, action: {
                VGMessagesSettings.translationService.set(VGTranslationServiceKind.telegram.rawValue)
            }),
            TextAlertAction(type: .defaultAction, title: VGStrings.Translation.Consent.accept, action: {
                VGMessagesSettings.translationThirdPartyAccepted.set(true)
            })
        ])
        context.sharedContext.mainWindow?.present(alert, on: .root)
    }

    /// Languages for «Язык отправки»: popular first, then every supported one, named in the
    /// language of the interface.
    static func languageOptions() -> [VGMenuChoiceOption] {
        var codes: [String] = []
        var seen = Set<String>()
        for code in popularTranslationLanguages + supportedTranslationLanguages where seen.insert(code).inserted {
            codes.append(code)
        }
        return codes.map { code in
            return VGMenuChoiceOption(value: code, title: {
                return VGTranslationMenu.languageName(code)
            })
        }
    }

    static func languageName(_ code: String) -> String {
        let locale = Locale(identifier: VGLocalization.shared.languageCode)
        let name = locale.localizedString(forLanguageCode: code) ?? code
        return name.prefix(1).uppercased() + name.dropFirst()
    }
}
