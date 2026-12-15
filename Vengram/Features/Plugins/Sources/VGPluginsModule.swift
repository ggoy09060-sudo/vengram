import Foundation
import UIKit
import Display
import Postbox
import SwiftSignalKit
import TelegramCore
import AccountContext
import PromptUI
import VGCore
import VGHooks
import VGSettingsUI

/// «Плагины» (from AstraGram): JavaScript files run with JavaScriptCore. A plugin can add «.command»
/// commands, change or stop outgoing text (`onOutgoing`) and hide incoming messages (`shouldHide`).
/// Installed from the clipboard or an https link; nothing runs until the user switches a plugin on.
public enum VGPluginsModule {
    public static func register() {
        VGPluginSettings.declare()
        VGPluginsMenu.register()

        VGLifecycleHooks.rootControllersDidLoad.register({ _, _ in
            VGPluginManager.shared.start()
        })

        // After the templates (-100), before the replacement rules (0) and encryption (900).
        VGOutgoingHooks.textStages.register({ text, context in
            guard !VGPluginSettings.enabledIds.value.isEmpty else {
                return
            }
            switch VGPluginManager.shared.handleOutgoing(text: text.text, peerId: context.peerId) {
            case let .send(newText)?:
                text.text = newText
                text.entities = []
            case .drop?:
                text.text = ""
                text.entities = []
            case nil:
                break
            }
        }, order: -50)

        // A text emptied by a plugin (and left empty by the stages after it) is not sent at all.
        VGOutgoingHooks.messages.register({ messages, _ in
            guard !VGPluginSettings.enabledIds.value.isEmpty else {
                return
            }
            messages = messages.filter { message in
                if case let .message(text, _, _, mediaReference, _, _, _, _, _, _) = message, text.isEmpty, mediaReference == nil {
                    return false
                }
                return true
            }
        }, order: 900)

        VGChatScreenHooks.hidesMessage.register({ message, _, _ in
            if VGPluginSettings.enabledIds.value.isEmpty || !message.flags.contains(.Incoming) {
                return false
            }
            return VGPluginManager.shared.shouldHide(message)
        })
    }
}

/// «Ещё › Плагины»: install, the list (tap: on / off / remove), how to write one.
enum VGPluginsMenu {
    static let installSection = VGMenuSectionID("more.plugins.install")
    static let listSection = VGMenuSectionID("more.plugins.list")

    static let sample = """
    // @id      reverse
    // @name    Reverse
    // @version 1.0
    // @author  Vengram
    // @description .rev text — sends the text backwards; .shrug — sends ¯\\\\_(ツ)_/¯

    plugin.commands.rev = function (args, chat) { return args.split("").reverse().join("") }
    plugin.commands.shrug = function (args, chat) { return (args ? args + " " : "") + "¯\\\\_(ツ)_/¯" }
    """

    static func register() {
        let tab = VGMenuTabID.morePlugins
        VGMenuRegistry.register(section: VGMenuSectionDescriptor(id: VGPluginsMenu.installSection, screen: .tab(tab), order: 100, footer: { _ in VGStrings.Plugins.installFooter }))
        VGMenuRegistry.register(section: VGMenuSectionDescriptor(id: VGPluginsMenu.listSection, screen: .tab(tab), order: 200, header: { VGStrings.Plugins.listHeader }, footer: { _ in VGStrings.Plugins.listFooter }))

        VGMenuRegistry.register(VGMenuRow(id: "plugins.fromClipboard", section: VGPluginsMenu.installSection, order: 100, title: { VGStrings.Plugins.fromClipboard }, icon: .bundle("Chat/Context Menu/Copy"), kind: .action({ menuContext in
            guard let source = UIPasteboard.general.string, !source.isEmpty else {
                menuContext.presentToast(VGStrings.Plugins.clipboardEmpty)
                return
            }
            VGPluginsMenu.install(source: source, menuContext: menuContext)
        }), searchKeywords: { [VGStrings.Plugins.keywords] }))
        VGMenuRegistry.register(VGMenuRow(id: "plugins.fromLink", section: VGPluginsMenu.installSection, order: 200, title: { VGStrings.Plugins.fromLink }, icon: .bundle("Chat/Context Menu/Link"), kind: .action({ menuContext in
            menuContext.present(promptController(context: menuContext.context, text: VGStrings.Plugins.fromLink, subtitle: VGStrings.Plugins.linkInfo, value: nil, placeholder: "https://…/plugin.js", characterLimit: 512, apply: { value in
                guard let value = value?.trimmingCharacters(in: .whitespacesAndNewlines), let url = URL(string: value), url.scheme?.lowercased() == "https" else {
                    if value != nil {
                        menuContext.presentToast(VGStrings.Plugins.linkInvalid)
                    }
                    return
                }
                VGPluginsMenu.download(url: url, menuContext: menuContext)
            }))
        })))
        VGMenuRegistry.register(VGMenuRow(id: "plugins.sample", section: VGPluginsMenu.installSection, order: 300, title: { VGStrings.Plugins.sample }, subtitle: { VGStrings.Plugins.sampleInfo }, icon: .bundle("Chat/Context Menu/Add"), kind: .action({ menuContext in
            VGPluginsMenu.install(source: VGPluginsMenu.sample, menuContext: menuContext)
        })))

        VGMenuRegistry.register(dynamicRowsIn: VGPluginsMenu.listSection, { _ in
            return VGPluginManager.shared.plugins
            |> map { infos -> [VGMenuRow] in
                if infos.isEmpty {
                    return [VGMenuRow(id: "plugins.empty", section: VGPluginsMenu.listSection, order: 0, title: { VGStrings.Plugins.empty }, kind: .action({ _ in }), isEnabled: { _ in false })]
                }
                return infos.enumerated().map { index, info in
                    return VGPluginsMenu.row(info, order: index)
                }
            }
        })
    }

    private static func row(_ info: VGPluginInfo, order: Int) -> VGMenuRow {
        let subtitle = [info.version.isEmpty ? nil : "v" + info.version, info.author.isEmpty ? nil : info.author, info.error ?? (info.description.isEmpty ? nil : info.description)].compactMap { $0 }.joined(separator: " · ")
        return VGMenuRow(id: "plugins.item." + info.id, section: VGPluginsMenu.listSection, order: order, title: { info.name }, subtitle: subtitle.isEmpty ? nil : ({ subtitle } as () -> String), kind: .action({ menuContext in
            VGPluginsMenu.presentActions(info, menuContext: menuContext)
        }), label: { _ in
            if info.error != nil {
                return VGStrings.Plugins.stateError
            }
            return info.isEnabled ? VGStrings.Plugins.stateOn : VGStrings.Plugins.stateOff
        })
    }

    private static func presentActions(_ info: VGPluginInfo, menuContext: VGMenuContext) {
        let presentationData = menuContext.context.sharedContext.currentPresentationData.with { $0 }
        let actionSheet = ActionSheetController(presentationData: presentationData)
        actionSheet.setItemGroups([
            ActionSheetItemGroup(items: [
                ActionSheetTextItem(title: info.name, parseMarkdown: false),
                ActionSheetButtonItem(title: info.isEnabled ? VGStrings.Plugins.disable : VGStrings.Plugins.enable, color: .accent, action: { [weak actionSheet] in
                    actionSheet?.dismissAnimated()
                    VGPluginManager.shared.setEnabled(id: info.id, enabled: !info.isEnabled)
                }),
                ActionSheetButtonItem(title: VGStrings.Plugins.remove, color: .destructive, action: { [weak actionSheet] in
                    actionSheet?.dismissAnimated()
                    VGPluginManager.shared.remove(id: info.id)
                })
            ]),
            ActionSheetItemGroup(items: [
                ActionSheetButtonItem(title: presentationData.strings.Common_Cancel, color: .accent, font: .bold, action: { [weak actionSheet] in
                    actionSheet?.dismissAnimated()
                })
            ])
        ])
        menuContext.present(actionSheet)
    }

    /// Installs switched off: a plugin runs only after the user has seen what it is and turned it on.
    static func install(source: String, menuContext: VGMenuContext) {
        guard let info = VGPluginManager.info(of: source) else {
            menuContext.presentToast(VGStrings.Plugins.invalid)
            return
        }
        guard VGPluginManager.shared.install(source: source, enable: false) != nil else {
            menuContext.presentToast(VGStrings.Plugins.invalid)
            return
        }
        menuContext.presentToast(VGStrings.Plugins.installed(name: info.name))
    }

    private static func download(url: URL, menuContext: VGMenuContext) {
        var request = URLRequest(url: url)
        request.timeoutInterval = 30.0
        let task = URLSession.shared.dataTask(with: request, completionHandler: { data, response, _ in
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            let source = data.flatMap { $0.count <= 512 * 1024 ? String(data: $0, encoding: .utf8) : nil }
            Queue.mainQueue().async {
                guard status == 200, let source else {
                    menuContext.presentToast(VGStrings.Plugins.downloadFailed)
                    return
                }
                VGPluginsMenu.install(source: source, menuContext: menuContext)
            }
        })
        task.resume()
    }
}
