import Foundation
import UIKit
import Display
import SwiftSignalKit
import Postbox
import TelegramCore
import TelegramPresentationData
import AccountContext
import AlertUI
import PresentationDataUtils
import LocalizedPeerData
import VGCore

// Screens of «Подмены»: phone number, profile substitution. A typed number stays in the screen until
// «Готово»: nothing is written per keystroke.

func vgSpoofMakePhoneController(context: AccountContext) -> ViewController {
    let account = context.account.id.gg
    weak var weakController: ViewController?
    let draft = ValuePromise<String?>(nil, ignoreRepeated: true)
    let draftValue = Atomic<String?>(value: nil)

    let model = combineLatest(queue: .mainQueue(), VGNetworkSpoofSettings.fakePhoneEnabled.signal(for: account), VGNetworkSpoofSettings.fakePhone.signal(for: account), draft.get(), VGLocalization.shared.languageCodeSignal)
    |> map { enabled, number, draftText, _ -> VGSpoofScreenModel in
        var model = VGSpoofScreenModel(title: VGStrings.NetworkSpoof.Phone.title)
        model.sections.append([
            VGSpoofRow(id: "enabled", kind: .toggle(title: VGStrings.NetworkSpoof.Phone.enable, value: enabled, enabled: !number.isEmpty || enabled)),
            VGSpoofRow(id: "number.header", kind: .header(VGStrings.NetworkSpoof.Phone.numberHeader)),
            VGSpoofRow(id: "number", kind: .numberInput(title: "+", text: draftText ?? number, placeholder: "79991234567")),
            VGSpoofRow(id: "footer", kind: .footer(VGStrings.NetworkSpoof.Phone.footer))
        ])
        model.toggle["enabled"] = { value in
            VGNetworkSpoofSettings.fakePhoneEnabled.set(value, for: account)
        }
        model.text["number"] = { value in
            let digits = String(value.filter { $0.isASCII && $0.isNumber }.prefix(15))
            let _ = draftValue.swap(digits)
            draft.set(digits)
        }
        if draftText != nil {
            model.rightButton = (VGStrings.NetworkSpoof.done, {
                if let digits = draftValue.swap(nil) {
                    VGNetworkSpoofSettings.fakePhone.set(digits, for: account)
                    if digits.isEmpty {
                        VGNetworkSpoofSettings.fakePhoneEnabled.set(false, for: account)
                    }
                }
                draft.set(nil)
                weakController?.view.endEditing(true)
            })
        }
        return model
    }
    let controller = vgSpoofMakeListController(context: context, model: model)
    weakController = controller
    return controller
}

func vgSpoofMakeProfilesController(context: AccountContext) -> ViewController {
    let account = context.account.id.gg
    weak var weakController: ViewController?
    let push: (ViewController) -> Void = { controller in
        (weakController?.navigationController as? NavigationController)?.pushViewController(controller)
    }

    let redirects = VGNetworkSpoofSettings.profileRedirects.signal(for: account)
    let peers = redirects
    |> mapToSignal { redirects -> Signal<[EnginePeer.Id: EnginePeer], NoError> in
        var ids: [EnginePeer.Id] = []
        for (source, target) in redirects {
            if let key = VGPeerKey(string: source) {
                ids.append(PeerId(vgKey: key))
            }
            ids.append(PeerId(vgKey: target))
        }
        return context.engine.data.get(EngineDataMap(ids.map(TelegramEngine.EngineData.Item.Peer.Peer.init)))
        |> map { result -> [EnginePeer.Id: EnginePeer] in
            var peers: [EnginePeer.Id: EnginePeer] = [:]
            for (id, peer) in result {
                if let peer {
                    peers[id] = peer
                }
            }
            return peers
        }
    }

    let model = combineLatest(queue: .mainQueue(), VGNetworkSpoofSettings.profileRedirectEnabled.signal(for: account), redirects, peers, VGLocalization.shared.languageCodeSignal)
    |> map { enabled, redirects, peers, _ -> VGSpoofScreenModel in
        let presentationData = context.sharedContext.currentPresentationData.with { $0 }
        let name: (EnginePeer.Id) -> String = { id in
            return peers[id]?.displayTitle(strings: presentationData.strings, displayOrder: presentationData.nameDisplayOrder) ?? VGStrings.NetworkSpoof.Profiles.unknownPeer
        }
        var model = VGSpoofScreenModel(title: VGStrings.NetworkSpoof.Profiles.title)
        model.sections.append([
            VGSpoofRow(id: "enabled", kind: .toggle(title: VGStrings.NetworkSpoof.Profiles.enable, value: enabled, enabled: true)),
            VGSpoofRow(id: "enabled.footer", kind: .footer(VGStrings.NetworkSpoof.Profiles.footer))
        ])
        model.toggle["enabled"] = { value in
            VGNetworkSpoofSettings.profileRedirectEnabled.set(value, for: account)
        }

        var rows: [VGSpoofRow] = [VGSpoofRow(id: "pairs.header", kind: .header(VGStrings.NetworkSpoof.Profiles.pairsHeader))]
        for source in redirects.keys.sorted() {
            guard let sourceKey = VGPeerKey(string: source), let target = redirects[source] else {
                continue
            }
            let rowId = "pair.\(source)"
            rows.append(VGSpoofRow(id: rowId, kind: .disclosure(title: VGStrings.NetworkSpoof.Profiles.pair(source: name(PeerId(vgKey: sourceKey)), target: name(PeerId(vgKey: target))), label: "")))
            model.tap[rowId] = {
                let alert = textAlertController(context: context, title: nil, text: VGStrings.NetworkSpoof.Profiles.removeConfirm, actions: [
                    TextAlertAction(type: .genericAction, title: presentationData.strings.Common_Cancel, action: {}),
                    TextAlertAction(type: .destructiveAction, title: VGStrings.NetworkSpoof.Profiles.remove, action: {
                        var current = VGNetworkSpoofSettings.profileRedirects.value(for: account)
                        current.removeValue(forKey: source)
                        VGNetworkSpoofSettings.profileRedirects.set(current, for: account)
                    })
                ])
                weakController?.present(alert, in: .window(.root))
            }
        }
        rows.append(VGSpoofRow(id: "pairs.add", kind: .action(title: VGStrings.NetworkSpoof.Profiles.add, destructive: false, enabled: true)))
        model.tap["pairs.add"] = {
            let sourcePicker = context.sharedContext.makePeerSelectionController(PeerSelectionControllerParams(context: context, filter: [.excludeSavedMessages, .excludeSecretChats, .doNotSearchMessages], hasContactSelector: false, title: VGStrings.NetworkSpoof.Profiles.pickSource))
            sourcePicker.peerSelected = { [weak sourcePicker] sourcePeer, _ in
                let targetPicker = context.sharedContext.makePeerSelectionController(PeerSelectionControllerParams(context: context, filter: [.excludeSavedMessages, .excludeSecretChats, .doNotSearchMessages], hasContactSelector: false, title: VGStrings.NetworkSpoof.Profiles.pickTarget))
                targetPicker.peerSelected = { [weak targetPicker] targetPeer, _ in
                    if targetPeer.id != sourcePeer.id {
                        var current = VGNetworkSpoofSettings.profileRedirects.value(for: account)
                        current[sourcePeer.id.vgKey.stringValue] = targetPeer.id.vgKey
                        VGNetworkSpoofSettings.profileRedirects.set(current, for: account)
                        if !VGNetworkSpoofSettings.profileRedirectEnabled.value(for: account) {
                            VGNetworkSpoofSettings.profileRedirectEnabled.set(true, for: account)
                        }
                    }
                    targetPicker?.dismiss()
                }
                sourcePicker?.dismiss()
                push(targetPicker)
            }
            push(sourcePicker)
        }
        model.sections.append(rows)
        return model
    }
    let controller = vgSpoofMakeListController(context: context, model: model)
    weakController = controller
    return controller
}
