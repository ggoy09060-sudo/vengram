import Foundation
import UIKit
import Display
import Postbox
import SwiftSignalKit
import TelegramCore
import TelegramPresentationData
import AccountContext
import ContextUI
import AppBundle
import PromptUI
import UndoUI
import PresentationDataUtils
import VGCore
import VGHooks
import VGSettingsUI

/// «ИИ» (from AstraGram, FullGram and Darkgram, one module): an OpenAI-compatible service with the
/// user's own key. Message menu: summary, explanation, reply ideas. Long press on Send: fix, formal,
/// friendly. Nothing leaves the device until an action is chosen, and the first request to a server
/// asks whether the text may go there.
public enum VGAIModule {
    public static func register() {
        VGAISettings.declare()
        VGAIMenu.register()

        VGMessageMenuHooks.items.register({ menu in
            return VGAIModule.messageItems(menu)
        }, order: 400)
        VGChatScreenHooks.sendMenuItems.register({ menu in
            return VGAIModule.sendMenuItems(menu)
        }, order: 400)
    }

    static func languageName(_ context: AccountContext) -> String {
        let code = context.sharedContext.currentPresentationData.with { $0 }.strings.baseLanguageCode
        return Locale(identifier: "en").localizedString(forLanguageCode: code) ?? "English"
    }

    private static func icon(_ name: String) -> (PresentationTheme) -> UIImage? {
        return { theme in
            return generateTintedImage(image: UIImage(bundleImageName: name), color: theme.contextMenu.primaryColor)
        }
    }

    static func present(_ controller: ViewController, context: AccountContext) {
        context.sharedContext.mainWindow?.present(controller, on: .root)
    }

    static func toast(_ text: String, context: AccountContext) {
        let presentationData = context.sharedContext.currentPresentationData.with { $0 }
        VGAIModule.present(UndoOverlayController(presentationData: presentationData, content: .info(title: nil, text: text, timeout: nil, customUndoText: nil), elevatedLayout: false, action: { _ in return false }), context: context)
    }

    static func errorText(_ error: VGAIError) -> String {
        switch error {
        case .notConfigured:
            return VGStrings.Ai.Error.notConfigured
        case .insecureEndpoint:
            return VGStrings.Ai.Error.insecure
        case let .network(text), let .server(text):
            return VGStrings.Ai.Error.failed(text: text)
        case .empty:
            return VGStrings.Ai.Error.empty
        }
    }

    /// Asks once per server whether chat text may be sent there.
    static func withConsent(context: AccountContext, _ proceed: @escaping () -> Void) {
        let host = VGAIClient.host
        if VGAISettings.consentedHosts.value.contains(host) {
            proceed()
            return
        }
        let presentationData = context.sharedContext.currentPresentationData.with { $0 }
        let alert = textAlertController(context: context, title: VGStrings.Ai.Consent.title, text: VGStrings.Ai.Consent.text(host: host), actions: [
            TextAlertAction(type: .genericAction, title: presentationData.strings.Common_Cancel, action: {}),
            TextAlertAction(type: .defaultAction, title: VGStrings.Ai.Consent.allow, action: {
                VGAISettings.consentedHosts.set(VGAISettings.consentedHosts.value + [host])
                proceed()
            })
        ])
        VGAIModule.present(alert, context: context)
    }

    /// Runs an action and shows the answer with a Copy button.
    static func run(_ action: VGAIAction, text: String, context: AccountContext, title: String) {
        guard VGAIClient.isConfigured else {
            VGAIModule.toast(VGStrings.Ai.Error.notConfigured, context: context)
            return
        }
        VGAIModule.withConsent(context: context, {
            VGAIModule.toast(VGStrings.Ai.thinking, context: context)
            let _ = (VGAIClient.complete(system: action.prompt(language: VGAIModule.languageName(context)), user: text)
            |> deliverOnMainQueue).start(next: { answer in
                let presentationData = context.sharedContext.currentPresentationData.with { $0 }
                let alert = textAlertController(context: context, title: title, text: answer, actions: [
                    TextAlertAction(type: .genericAction, title: presentationData.strings.Conversation_ContextMenuCopy, action: {
                        UIPasteboard.general.string = answer
                    }),
                    TextAlertAction(type: .defaultAction, title: presentationData.strings.Common_OK, action: {})
                ])
                VGAIModule.present(alert, context: context)
            }, error: { error in
                VGAIModule.toast(VGAIModule.errorText(error), context: context)
            })
        })
    }

    // MARK: Message menu

    private static func messageItems(_ menu: VGMessageMenuContext) -> [VGMessageMenuEntry] {
        guard VGAISettings.enabled.value, menu.messages.count == 1, let message = menu.messages.first else {
            return []
        }
        let text = message.text.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.isEmpty {
            return []
        }
        let context = menu.context
        let actions: [(VGAIAction, String, String)] = [
            (.summarize, VGStrings.Ai.Action.summarize, "Chat/Context Menu/Bots"),
            (.explain, VGStrings.Ai.Action.explain, "Chat/Context Menu/Info"),
            (.replies, VGStrings.Ai.Action.replies, "Chat/Context Menu/Reply")
        ]
        return actions.map { action, title, iconName in
            return VGMessageMenuEntry(position: .bottom, item: .action(ContextMenuActionItem(text: title, icon: VGAIModule.icon(iconName), action: { _, f in
                f(.default)
                VGAIModule.run(action, text: text, context: context, title: title)
            })))
        }
    }

    // MARK: Send button menu

    private static func sendMenuItems(_ menu: VGSendMenuContext) -> [ContextMenuItem] {
        guard VGAISettings.enabled.value else {
            return []
        }
        let text = menu.inputText.string
        if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return []
        }
        let context = menu.context
        let replaceInput = menu.replaceInput
        let dismiss = menu.dismiss
        let actions: [(VGAIAction, String)] = [
            (.improve, VGStrings.Ai.Action.improve),
            (.formal, VGStrings.Ai.Action.formal),
            (.friendly, VGStrings.Ai.Action.friendly)
        ]
        return actions.map { action, title in
            return .action(ContextMenuActionItem(text: title, icon: VGAIModule.icon("Chat/Context Menu/Edit"), action: { _, _ in
                dismiss()
                guard VGAIClient.isConfigured else {
                    VGAIModule.toast(VGStrings.Ai.Error.notConfigured, context: context)
                    return
                }
                VGAIModule.withConsent(context: context, {
                    VGAIModule.toast(VGStrings.Ai.thinking, context: context)
                    let _ = (VGAIClient.complete(system: action.prompt(language: VGAIModule.languageName(context)), user: text)
                    |> deliverOnMainQueue).start(next: { answer in
                        replaceInput(NSAttributedString(string: answer))
                    }, error: { error in
                        VGAIModule.toast(VGAIModule.errorText(error), context: context)
                    })
                })
            }))
        }
    }
}
