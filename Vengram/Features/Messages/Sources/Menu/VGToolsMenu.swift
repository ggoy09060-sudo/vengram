import Foundation
import UIKit
import Display
import SwiftSignalKit
import TelegramCore
import AccountContext
import PromptUI
import VGCore
import VGSettingsUI
import VGFeaturesShared

/// Rows of AstraGram's tools inside «Сообщения»: templates in «Отправка», keyword alerts in
/// «Уведомления», «mute all» in «Чаты».
enum VGToolsMenu {
    static let templatesTab = VGMenuTabID("sending.templates")
    static let keywordAlertsTab = VGMenuTabID("notifications.keywordAlerts")

    static func register() {
        VGMenuRegistry.register(tab: VGMenuTabDescriptor(id: VGToolsMenu.templatesTab, parent: .category(.messages), title: { VGStrings.Tools.Templates.title }, makeScreen: { context in
            return vgMakeTemplatesScreen(menuContext: context)
        }))
        VGMenuRegistry.register(VGMenuRow(id: "sending.templates", section: VGMessagesMenu.sendingTextSection, order: 250, title: { VGStrings.Tools.Templates.title }, subtitle: { VGStrings.Tools.Templates.rowInfo }, kind: .tab(VGToolsMenu.templatesTab), searchKeywords: { [VGStrings.Tools.Templates.keywords] }, label: { _ in
            let count = VGMessageToolsSettings.templates.value.count
            return count == 0 ? "" : "\(count)"
        }))

        VGMenuRegistry.register(VGMenuRow(id: "notifications.keywordAlerts", section: VGMessagesMenu.notificationsSection, order: 400, title: { VGStrings.Tools.KeywordAlerts.toggle }, subtitle: { VGStrings.Tools.KeywordAlerts.toggleInfo }, kind: .toggle(.global(VGMessageToolsSettings.keywordAlerts)), searchKeywords: { [VGStrings.Tools.KeywordAlerts.keywords] }))
        VGMenuRegistry.register(tab: VGMenuTabDescriptor(id: VGToolsMenu.keywordAlertsTab, parent: .category(.messages), title: { VGStrings.Tools.KeywordAlerts.title }, makeScreen: { context in
            return vgMakeKeywordAlertsScreen(menuContext: context)
        }))
        VGMenuRegistry.register(VGMenuRow(id: "notifications.keywordAlertWords", section: VGMessagesMenu.notificationsSection, order: 500, title: { VGStrings.Tools.KeywordAlerts.title }, kind: .tab(VGToolsMenu.keywordAlertsTab), isVisible: { _ in VGMessageToolsSettings.keywordAlerts.value }, label: { _ in
            let count = VGMessageToolsSettings.keywordAlertWords.value.count
            return count == 0 ? "" : "\(count)"
        }))

        VGMenuRegistry.register(VGMenuRow(id: "chats.muteAll", section: .messagesChats, order: 1200, title: { VGStrings.Tools.MuteAll.title }, subtitle: { VGStrings.Tools.MuteAll.info }, kind: .action({ menuContext in
            let context = menuContext.context
            vgPresentActionSheet(context: context, title: VGStrings.Tools.MuteAll.confirm, actions: [
                (VGStrings.Tools.MuteAll.action, true, {
                    VGMuteAll.run(context: context, completion: { count in
                        menuContext.presentToast(count == 0 ? VGStrings.Tools.MuteAll.nothing : VGStrings.Tools.MuteAll.done(count: count))
                    })
                })
            ], present: { menuContext.present($0) })
        }), searchKeywords: { [VGStrings.Tools.MuteAll.keywords] }))
    }
}

// MARK: - Screens

func vgMakeTemplatesScreen(menuContext: VGMenuContext) -> ViewController {
    let context = menuContext.context
    func edit(index: Int?) {
        let templates = VGMessageToolsSettings.templates.value
        let current = index.flatMap { $0 < templates.count ? templates[$0] : nil }
        menuContext.present(promptController(context: context, text: VGStrings.Tools.Templates.namePrompt, value: current?.name, characterLimit: 32, apply: { name in
            guard let name = name?.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: ";", with: ""), !name.isEmpty else {
                return
            }
            menuContext.present(promptController(context: context, text: VGStrings.Tools.Templates.textPrompt, value: current?.text, characterLimit: 2048, apply: { text in
                guard let text, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                    return
                }
                var updated = VGMessageToolsSettings.templates.value
                let template = VGMessageTemplate(name: name, text: text)
                if let index, index < updated.count {
                    updated[index] = template
                } else {
                    updated.removeAll(where: { $0.name.lowercased() == name.lowercased() })
                    updated.append(template)
                }
                VGMessageToolsSettings.templates.set(updated)
            }))
        }))
    }
    return vgMakeEditableListScreen(context: context, content: {
        let items = VGMessageToolsSettings.templates.value.enumerated().map { index, template in
            return VGEditableListItem(id: "\(index)", title: ";" + template.name, label: String(template.text.prefix(40)))
        }
        return VGEditableListContent(title: VGStrings.Tools.Templates.title, addTitle: VGStrings.Tools.Templates.add, emptyText: VGStrings.Tools.Templates.empty, footer: VGStrings.Tools.Templates.footer, items: items)
    }, add: {
        edit(index: nil)
    }, select: { id in
        guard let index = Int(id) else {
            return
        }
        vgPresentActionSheet(context: context, title: nil, actions: [
            (VGStrings.Tools.Templates.edit, false, {
                edit(index: index)
            }),
            (VGStrings.Tools.Templates.delete, true, {
                var updated = VGMessageToolsSettings.templates.value
                if index < updated.count {
                    updated.remove(at: index)
                    VGMessageToolsSettings.templates.set(updated)
                }
            })
        ], present: { menuContext.present($0) })
    })
}

func vgMakeKeywordAlertsScreen(menuContext: VGMenuContext) -> ViewController {
    let context = menuContext.context
    return vgMakeEditableListScreen(context: context, content: {
        let items = VGMessageToolsSettings.keywordAlertWords.value.enumerated().map { index, word in
            return VGEditableListItem(id: "\(index)", title: word)
        }
        return VGEditableListContent(title: VGStrings.Tools.KeywordAlerts.title, addTitle: VGStrings.Tools.KeywordAlerts.add, emptyText: VGStrings.Tools.KeywordAlerts.empty, footer: VGStrings.Tools.KeywordAlerts.footer, items: items)
    }, add: {
        menuContext.present(promptController(context: context, text: VGStrings.Tools.KeywordAlerts.prompt, value: nil, characterLimit: 128, apply: { value in
            guard let word = value?.trimmingCharacters(in: .whitespacesAndNewlines), !word.isEmpty else {
                return
            }
            var words = VGMessageToolsSettings.keywordAlertWords.value
            if !words.contains(where: { $0.caseInsensitiveCompare(word) == .orderedSame }) {
                words.append(word)
                VGMessageToolsSettings.keywordAlertWords.set(words)
            }
        }))
    }, select: { id in
        guard let index = Int(id) else {
            return
        }
        vgPresentActionSheet(context: context, title: nil, actions: [
            (VGStrings.Tools.KeywordAlerts.delete, true, {
                var words = VGMessageToolsSettings.keywordAlertWords.value
                if index < words.count {
                    words.remove(at: index)
                    VGMessageToolsSettings.keywordAlertWords.set(words)
                }
            })
        ], present: { menuContext.present($0) })
    })
}
