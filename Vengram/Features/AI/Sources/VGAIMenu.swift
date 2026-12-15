import Foundation
import Display
import SwiftSignalKit
import AccountContext
import PromptUI
import VGCore
import VGSettingsUI

/// «Ещё › ИИ»: the switch, the service (a preset or any address), the model and the key.
enum VGAIMenu {
    static func register() {
        let tab = VGMenuTabID.moreAI
        let main = VGMenuSectionID.main(of: tab)
        let service = VGMenuSectionID("more.ai.service")
        VGMenuRegistry.register(section: VGMenuSectionDescriptor(id: service, screen: .tab(tab), order: 200, header: { VGStrings.Ai.Menu.serviceHeader }, footer: { _ in VGStrings.Ai.Menu.serviceFooter }, isVisible: { _ in VGAISettings.enabled.value }))

        VGMenuRegistry.register(VGMenuRow(id: "ai.enabled", section: main, order: 100, title: { VGStrings.Ai.Menu.enable }, subtitle: { VGStrings.Ai.Menu.enableInfo }, kind: .toggle(.global(VGAISettings.enabled)), searchKeywords: { [VGStrings.Ai.Menu.keywords] }))

        VGMenuRegistry.register(VGMenuRow(id: "ai.preset", section: service, order: 100, title: { VGStrings.Ai.Menu.preset }, kind: .action({ menuContext in
            vgAIActionSheet(menuContext: menuContext, title: VGStrings.Ai.Menu.preset, actions: VGAIPreset.all.map { preset in
                return (preset.title, {
                    VGAISettings.endpoint.set(preset.endpoint)
                    VGAISettings.model.set(preset.model)
                    menuContext.presentToast(VGStrings.Ai.Menu.presetApplied(name: preset.title))
                })
            })
        }), label: { _ in
            let endpoint = VGAISettings.endpoint.value
            return VGAIPreset.all.first(where: { $0.endpoint == endpoint })?.title ?? VGStrings.Ai.Menu.custom
        }))
        VGMenuRegistry.register(VGMenuRow(id: "ai.endpoint", section: service, order: 200, title: { VGStrings.Ai.Menu.endpoint }, kind: .action({ menuContext in
            menuContext.present(promptController(context: menuContext.context, text: VGStrings.Ai.Menu.endpoint, subtitle: VGStrings.Ai.Menu.endpointInfo, value: VGAISettings.endpoint.value, placeholder: "https://…/v1", characterLimit: 256, apply: { value in
                guard let value = value?.trimmingCharacters(in: .whitespacesAndNewlines), !value.isEmpty else {
                    return
                }
                guard let url = URL(string: value), VGAIClient.isSecure(url) else {
                    menuContext.presentToast(VGStrings.Ai.Error.insecure)
                    return
                }
                VGAISettings.endpoint.set(value)
            }))
        }), label: { _ in
            return VGAIClient.host
        }))
        VGMenuRegistry.register(VGMenuRow(id: "ai.model", section: service, order: 300, title: { VGStrings.Ai.Menu.model }, kind: .action({ menuContext in
            menuContext.present(promptController(context: menuContext.context, text: VGStrings.Ai.Menu.model, value: VGAISettings.model.value, characterLimit: 128, apply: { value in
                guard let value = value?.trimmingCharacters(in: .whitespacesAndNewlines), !value.isEmpty else {
                    return
                }
                VGAISettings.model.set(value)
            }))
        }), label: { _ in
            return VGAISettings.model.value
        }))
        VGMenuRegistry.register(VGMenuRow(id: "ai.key", section: service, order: 400, title: { VGStrings.Ai.Menu.key }, subtitle: { VGStrings.Ai.Menu.keyInfo }, kind: .action({ menuContext in
            menuContext.present(promptController(context: menuContext.context, text: VGStrings.Ai.Menu.key, subtitle: VGStrings.Ai.Menu.keyInfo, value: nil, placeholder: "sk-…", characterLimit: 512, apply: { value in
                guard let value else {
                    return
                }
                let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
                VGAIKeychain.setKey(trimmed.isEmpty ? nil : trimmed)
                menuContext.presentToast(trimmed.isEmpty ? VGStrings.Ai.Menu.keyRemoved : VGStrings.Ai.Menu.keySaved)
            }))
        }), label: { _ in
            return (VGAIKeychain.key ?? "").isEmpty ? VGStrings.Ai.Menu.keyMissing : VGStrings.Ai.Menu.keySet
        }))
        VGMenuRegistry.register(VGMenuRow(id: "ai.test", section: service, order: 500, title: { VGStrings.Ai.Menu.test }, kind: .action({ menuContext in
            guard VGAIClient.isConfigured else {
                menuContext.presentToast(VGStrings.Ai.Error.notConfigured)
                return
            }
            menuContext.presentToast(VGStrings.Ai.thinking)
            let _ = (VGAIClient.complete(system: "Reply with the single word OK.", user: "ping")
            |> deliverOnMainQueue).start(next: { _ in
                menuContext.presentToast(VGStrings.Ai.Menu.testOk)
            }, error: { error in
                menuContext.presentToast(VGAIModule.errorText(error))
            })
        })))
    }
}

/// A plain action sheet with one button per choice, and Cancel.
private func vgAIActionSheet(menuContext: VGMenuContext, title: String, actions: [(String, () -> Void)]) {
    let presentationData = menuContext.context.sharedContext.currentPresentationData.with { $0 }
    let actionSheet = ActionSheetController(presentationData: presentationData)
    var items: [ActionSheetItem] = [ActionSheetTextItem(title: title, parseMarkdown: false)]
    for (buttonTitle, action) in actions {
        items.append(ActionSheetButtonItem(title: buttonTitle, color: .accent, action: { [weak actionSheet] in
            actionSheet?.dismissAnimated()
            action()
        }))
    }
    actionSheet.setItemGroups([
        ActionSheetItemGroup(items: items),
        ActionSheetItemGroup(items: [
            ActionSheetButtonItem(title: presentationData.strings.Common_Cancel, color: .accent, font: .bold, action: { [weak actionSheet] in
                actionSheet?.dismissAnimated()
            })
        ])
    ])
    menuContext.present(actionSheet)
}
