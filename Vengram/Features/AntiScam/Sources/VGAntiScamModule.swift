import Foundation
import UIKit
import Display
import Postbox
import TelegramCore
import AccountContext
import PresentationDataUtils
import VGCore
import VGHooks
import VGSettingsUI

/// «Защита от скама» (from FullGram): a warning under incoming messages that look like phishing or
/// scam, and a confirmation before a risky file (an app, a script, a profile) is opened.
public enum VGAntiScamModule {
    public static func register() {
        VGAntiScamSettings.declare()
        VGAntiScamMenu.register()

        VGMessageDecorationHooks.decorations.register({ decoration, context in
            VGAntiScamModule.decorate(&decoration, context: context)
        }, order: 800)

        VGChatScreenHooks.openDocument.register({ request in
            return VGAntiScamModule.guardDocument(request)
        }, order: -100)
    }

    private static func decorate(_ decoration: inout VGMessageDecoration, context: VGMessageDecorationContext) {
        let message = context.message
        guard VGAntiScamSettings.enabled.value, message.effectivelyIncoming(context.context.account.peerId), !message.text.isEmpty else {
            return
        }
        // Telegram's own service messages and verified senders are not second-guessed.
        if message.author?.id.namespace == Namespaces.Peer.CloudUser, message.author?.id.id._internalGetInt64Value() == 777000 {
            return
        }
        guard let verdict = VGAntiScamDetector.inspectMessage(message.text) else {
            return
        }
        let title = verdict.isHigh ? VGStrings.AntiScam.Warning.high : VGStrings.AntiScam.Warning.low
        let lines = verdict.reasons.prefix(3).map { "• " + $0.text }
        let warning = ([title] + lines).joined(separator: "\n")
        if let footnote = decoration.footnote {
            decoration.footnote = VGMessageFootnote(text: footnote.text + "\n\n" + warning, entities: footnote.entities, alpha: footnote.alpha)
        } else {
            decoration.footnote = VGMessageFootnote(text: warning, entities: [MessageTextEntity(range: 0 ..< (title as NSString).length, type: .Bold)], alpha: 1.0)
        }
    }

    private static func guardDocument(_ request: VGOpenDocumentRequest) -> Bool {
        guard VGAntiScamSettings.enabled.value, VGAntiScamSettings.files.value, VGAntiScamDetector.isDangerousFile(request.fileName) else {
            return false
        }
        let context = request.context
        let path = request.path
        let presentationData = context.sharedContext.currentPresentationData.with { $0 }
        let alert = textAlertController(context: context, title: VGStrings.AntiScam.File.title, text: VGStrings.AntiScam.File.text(name: request.fileName), actions: [
            TextAlertAction(type: .genericAction, title: VGStrings.AntiScam.File.openAnyway, action: {
                let url = URL(fileURLWithPath: path)
                let activity = UIActivityViewController(activityItems: [url], applicationActivities: nil)
                context.sharedContext.mainWindow?.presentNative(activity)
            }),
            TextAlertAction(type: .defaultAction, title: presentationData.strings.Common_Cancel, action: {})
        ])
        context.sharedContext.mainWindow?.present(alert, on: .root)
        return true
    }
}

/// «Безопасность › Защита от скама».
enum VGAntiScamMenu {
    static func register() {
        let main = VGMenuSectionID.main(of: .securityAntiScam)
        func toggle(_ id: String, order: Int, setting: VGSetting<Bool>, title: @escaping () -> String, subtitle: @escaping () -> String) -> VGMenuRow {
            return VGMenuRow(id: id, section: main, order: order, title: title, subtitle: subtitle, kind: .toggle(.global(setting)), isEnabled: { _ in VGAntiScamSettings.enabled.value })
        }
        VGMenuRegistry.register(VGMenuRow(id: "antiScam.enabled", section: main, order: 100, title: { VGStrings.AntiScam.Menu.enable }, subtitle: { VGStrings.AntiScam.Menu.enableInfo }, kind: .toggle(.global(VGAntiScamSettings.enabled)), searchKeywords: { [VGStrings.AntiScam.Menu.keywords] }))
        VGMenuRegistry.register(toggle("antiScam.messages", order: 200, setting: VGAntiScamSettings.messages, title: { VGStrings.AntiScam.Menu.messages }, subtitle: { VGStrings.AntiScam.Menu.messagesInfo }))
        VGMenuRegistry.register(toggle("antiScam.links", order: 300, setting: VGAntiScamSettings.links, title: { VGStrings.AntiScam.Menu.links }, subtitle: { VGStrings.AntiScam.Menu.linksInfo }))
        VGMenuRegistry.register(toggle("antiScam.shorteners", order: 400, setting: VGAntiScamSettings.shorteners, title: { VGStrings.AntiScam.Menu.shorteners }, subtitle: { VGStrings.AntiScam.Menu.shortenersInfo }))
        VGMenuRegistry.register(toggle("antiScam.offers", order: 500, setting: VGAntiScamSettings.offers, title: { VGStrings.AntiScam.Menu.offers }, subtitle: { VGStrings.AntiScam.Menu.offersInfo }))
        VGMenuRegistry.register(toggle("antiScam.files", order: 600, setting: VGAntiScamSettings.files, title: { VGStrings.AntiScam.Menu.files }, subtitle: { VGStrings.AntiScam.Menu.filesInfo }))
    }
}
