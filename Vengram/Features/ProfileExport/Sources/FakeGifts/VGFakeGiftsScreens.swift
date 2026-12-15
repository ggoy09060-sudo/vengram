import Foundation
import UIKit
import Display
import SwiftSignalKit
import Postbox
import TelegramCore
import AccountContext
import LocalizedPeerData
import ItemListUI
import VGCore
import VGSettingsUI

// More › Fake gifts: the switch, the account's list, "Delete all". One editor for a gift
// (sender — a chat, anonymous or none; caption; date; shown / pinned; delete), reached from the list
// and from the gift's own «…».

enum VGFakeGiftsMenu {
    static func register() {
        VGMenuRegistry.register(VGMenuRow(
            id: "fakeGifts.isEnabled",
            section: .main(of: .moreFakeGifts),
            order: 100,
            title: { VGStrings.FakeGifts.Menu.enable },
            subtitle: { VGStrings.FakeGifts.Menu.enableInfo },
            kind: .toggle(.global(VGFakeGiftsSettings.isEnabled)),
            searchKeywords: { [VGStrings.FakeGifts.Menu.keywords] }
        ))
        VGMenuRegistry.register(VGMenuRow(
            id: "fakeGifts.list",
            section: .main(of: .moreFakeGifts),
            order: 200,
            title: { VGStrings.FakeGifts.Menu.list },
            subtitle: { VGStrings.FakeGifts.Menu.listInfo },
            icon: .bundle("Chat/Context Menu/Gift"),
            kind: .action({ context in
                // Tiles like the profile's «Gifts» tab, with the catalog behind «Добавить».
                context.push(VGFakeGiftsGridController(context: context.context))
            }),
            isVisible: { _ in VGFakeGiftsSettings.isEnabled.value },
            searchKeywords: { [VGStrings.FakeGifts.Menu.keywords] },
            label: { context in
                let count = VGFakeGiftsStore.shared.records(accountPeerId: context.context.account.peerId).count
                return count == 0 ? nil : "\(count)"
            }
        ))
    }
}

func vgFakeGiftTitle(_ gift: StarGift, number: Int32?) -> String {
    switch gift {
    case let .unique(uniqueGift):
        return "\(uniqueGift.title) #\(uniqueGift.number)"
    case let .generic(generic):
        let title = generic.title ?? VGStrings.FakeGifts.List.giftTitle
        if let number = number {
            return "\(title) #\(number)"
        }
        return title
    }
}

private let vgFakeGiftDateFormatter: DateFormatter = {
    let formatter = DateFormatter()
    formatter.dateStyle = .medium
    formatter.timeStyle = .short
    return formatter
}()

/// Main thread only (the formatter is shared by the screens).
func vgFakeGiftDateString(_ date: Int32) -> String {
    assert(Thread.isMainThread)
    vgFakeGiftDateFormatter.locale = Locale(identifier: VGLocalization.shared.languageCode)
    return vgFakeGiftDateFormatter.string(from: Date(timeIntervalSince1970: TimeInterval(date)))
}

func vgMakeFakeGiftsListScreen(context: AccountContext) -> ViewController {
    let accountPeerId = context.account.peerId
    weak var controllerRef: ItemListController?

    let model = combineLatest(queue: .mainQueue(), VGFakeGiftsStore.shared.recordsSignal(accountPeerId: accountPeerId), VGLocalization.shared.languageCodeSignal)
    |> map { records, _ -> VGPEScreenModel in
        var model = VGPEScreenModel(title: VGStrings.FakeGifts.List.title)
        var rows: [VGPERow] = [VGPERow(id: "header", kind: .header(VGStrings.FakeGifts.List.header))]
        if records.isEmpty {
            rows.append(VGPERow(id: "empty", kind: .info(VGStrings.FakeGifts.List.empty)))
        }
        for record in records {
            var label = vgFakeGiftDateString(record.date)
            if record.pinnedToTop {
                label = VGStrings.FakeGifts.List.pinned + " · " + label
            } else if !record.savedToProfile {
                label = VGStrings.FakeGifts.List.hidden + " · " + label
            }
            let id = "gift\(record.localId)"
            rows.append(VGPERow(id: id, kind: .disclosure(title: vgFakeGiftTitle(record.gift, number: record.number), label: label, icon: nil, enabled: true)))
            let localId = record.localId
            model.tap[id] = {
                controllerRef?.push(vgMakeFakeGiftEditor(context: context, localId: localId))
            }
        }
        rows.append(VGPERow(id: "footer", kind: .footer(VGStrings.FakeGifts.List.footer)))
        model.sections.append(rows)
        if !records.isEmpty {
            model.sections.append([VGPERow(id: "deleteAll", kind: .action(title: VGStrings.FakeGifts.List.deleteAll, destructive: true, enabled: true))])
            model.tap["deleteAll"] = {
                vgPEConfirmDestructive(context: context, from: controllerRef, title: VGStrings.FakeGifts.List.deleteAllTitle, text: VGStrings.FakeGifts.List.deleteAllText, confirm: VGStrings.FakeGifts.List.deleteAllConfirm, action: {
                    VGFakeGiftsStore.shared.removeAll(accountPeerId: accountPeerId)
                })
            }
        }
        return model
    }
    let controller = vgPEMakeListController(context: context, model: model)
    controllerRef = controller
    return controller
}

/// The editor works on a draft; "Done" writes it once.
func vgMakeFakeGiftEditor(context: AccountContext, localId: Int64) -> ViewController {
    let accountPeerId = context.account.peerId
    weak var controllerRef: ItemListController?

    guard let initial = VGFakeGiftsStore.shared.records(accountPeerId: accountPeerId).first(where: { $0.localId == localId }) else {
        return vgMakeFakeGiftsListScreen(context: context)
    }
    let draft = ValuePromise<VGFakeGiftRecord>(initial, ignoreRepeated: true)
    let draftValue = Atomic<VGFakeGiftRecord>(value: initial)
    let updateDraft: ((inout VGFakeGiftRecord) -> Void) -> Void = { transform in
        var value = draftValue.with { $0 }
        transform(&value)
        let _ = draftValue.swap(value)
        draft.set(value)
    }

    let sender: Signal<EnginePeer?, NoError> = draft.get()
    |> map { record -> EnginePeer.Id? in
        return record.fromPeer.map(PeerId.init(vgKey:))
    }
    |> distinctUntilChanged
    |> mapToSignal { peerId -> Signal<EnginePeer?, NoError> in
        guard let peerId = peerId else {
            return .single(nil)
        }
        return context.engine.data.get(TelegramEngine.EngineData.Item.Peer.Peer(id: peerId))
    }

    let model = combineLatest(queue: .mainQueue(), draft.get(), sender, VGLocalization.shared.languageCodeSignal)
    |> map { record, senderPeer, _ -> VGPEScreenModel in
        let presentationData = context.sharedContext.currentPresentationData.with { $0 }
        var model = VGPEScreenModel(title: vgFakeGiftTitle(record.gift, number: record.number))

        let senderLabel: String
        if record.nameHidden {
            senderLabel = VGStrings.FakeGifts.Editor.anonymous
        } else if let senderPeer = senderPeer {
            senderLabel = senderPeer.displayTitle(strings: presentationData.strings, displayOrder: presentationData.nameDisplayOrder)
        } else {
            senderLabel = VGStrings.FakeGifts.Editor.noSender
        }
        model.sections.append([
            VGPERow(id: "senderHeader", kind: .header(VGStrings.FakeGifts.Editor.senderHeader)),
            VGPERow(id: "sender", kind: .peer(title: VGStrings.FakeGifts.Editor.sender, label: senderLabel, peer: record.nameHidden ? nil : senderPeer))
        ])
        model.tap["sender"] = {
            vgPEPresentActionSheet(context: context, from: controllerRef, buttons: [
                (title: VGStrings.FakeGifts.Editor.chooseSender, isDestructive: false, action: {
                    let picker = context.sharedContext.makePeerSelectionController(PeerSelectionControllerParams(context: context, filter: [.excludeSecretChats, .doNotSearchMessages], hasContactSelector: true, title: VGStrings.FakeGifts.Editor.chooseSender))
                    picker.peerSelected = { [weak picker] peer, _ in
                        updateDraft { record in
                            record.fromPeer = peer.id.vgKey
                            record.nameHidden = false
                        }
                        picker?.dismiss()
                    }
                    controllerRef?.push(picker)
                }),
                (title: VGStrings.FakeGifts.Editor.anonymous, isDestructive: false, action: {
                    updateDraft { record in
                        record.nameHidden = true
                    }
                }),
                (title: VGStrings.FakeGifts.Editor.noSender, isDestructive: false, action: {
                    updateDraft { record in
                        record.fromPeer = nil
                        record.nameHidden = false
                    }
                })
            ])
        }

        model.sections.append([
            VGPERow(id: "captionHeader", kind: .header(VGStrings.FakeGifts.Editor.captionHeader)),
            VGPERow(id: "caption", kind: .multilineInput(text: record.text ?? "", placeholder: VGStrings.FakeGifts.Editor.captionPlaceholder))
        ])
        model.text["caption"] = { text in
            updateDraft { record in
                let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
                if record.text != text {
                    // A typed caption has no entities of its own.
                    record.entities = nil
                }
                record.text = trimmed.isEmpty ? nil : text
            }
        }

        model.sections.append([
            VGPERow(id: "dateHeader", kind: .header(VGStrings.FakeGifts.Editor.dateHeader)),
            VGPERow(id: "date", kind: .disclosure(title: VGStrings.FakeGifts.Editor.date, label: vgFakeGiftDateString(record.date), icon: nil, enabled: true))
        ])
        model.tap["date"] = {
            let now = Int32(Date().timeIntervalSince1970)
            let day: Int32 = 24 * 60 * 60
            let presets: [(String, Int32)] = [
                (VGStrings.FakeGifts.Editor.dateNow, now),
                (VGStrings.FakeGifts.Editor.dateYesterday, now - day),
                (VGStrings.FakeGifts.Editor.dateWeek, now - 7 * day),
                (VGStrings.FakeGifts.Editor.dateMonth, now - 30 * day),
                (VGStrings.FakeGifts.Editor.dateYear, now - 365 * day)
            ]
            vgPEPresentActionSheet(context: context, from: controllerRef, buttons: presets.map { preset in
                return (title: preset.0, isDestructive: false, action: {
                    updateDraft { record in
                        record.date = preset.1
                    }
                })
            })
        }

        model.sections.append([
            VGPERow(id: "shown", kind: .toggle(title: VGStrings.FakeGifts.Editor.shown, value: record.savedToProfile, enabled: true)),
            VGPERow(id: "pinned", kind: .toggle(title: VGStrings.FakeGifts.Editor.pinned, value: record.pinnedToTop, enabled: true)),
            VGPERow(id: "flagsFooter", kind: .footer(VGStrings.FakeGifts.Editor.flagsFooter))
        ])
        model.toggle["shown"] = { value in
            updateDraft { record in
                record.savedToProfile = value
                if !value {
                    record.pinnedToTop = false
                }
            }
        }
        model.toggle["pinned"] = { value in
            updateDraft { record in
                record.pinnedToTop = value
                if value {
                    record.savedToProfile = true
                }
            }
        }

        model.sections.append([VGPERow(id: "delete", kind: .action(title: VGStrings.FakeGifts.Editor.delete, destructive: true, enabled: true))])
        model.tap["delete"] = {
            vgPEConfirmDestructive(context: context, from: controllerRef, title: VGStrings.FakeGifts.Editor.deleteTitle, text: VGStrings.FakeGifts.Editor.deleteText, confirm: VGStrings.FakeGifts.Editor.delete, action: {
                VGFakeGiftsStore.shared.remove(accountPeerId: accountPeerId, localId: localId)
                controllerRef?.dismiss()
            })
        }

        model.rightButton = (title: presentationData.strings.Common_Done, enabled: true, action: {
            let value = draftValue.with { $0 }
            VGFakeGiftsStore.shared.update(accountPeerId: accountPeerId, localId: localId, { record in
                record = value
            })
            controllerRef?.dismiss()
        })
        return model
    }
    let controller = vgPEMakeListController(context: context, model: model)
    controllerRef = controller
    return controller
}
