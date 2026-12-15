import Foundation
import UIKit
import Display
import SwiftSignalKit
import Postbox
import TelegramCore
import TelegramPresentationData
import AccountContext
import ChatListUI
import LocalizedPeerData
import VGCore
import VGFeaturesShared

// «Исключения»: kinds of chats (groups, bots, channels), chats picked by hand, folders of THIS
// account. Folder membership is computed by the app (category folders included) and kept in an
// account setting the notification service reads too; it follows folder changes while the
// account runs and is refreshed when the app comes back.

enum VGAntiDeleteFolderSync {
    private static var started: [AccountRecordId: Disposable] = [:]
    private static var activeAccountsDisposable: Disposable?

    /// Recomputes the chats of the excluded folders of one account.
    static func sync(context: AccountContext) -> Signal<Never, NoError> {
        let account = context.account.id.gg
        let folderIds = VGAntiDeleteSettings.excludedFolders.value(for: account)
        if folderIds.isEmpty {
            return Signal { subscriber in
                if !VGAntiDeleteSettings.excludedFolderPeers.value(for: account).isEmpty {
                    VGAntiDeleteSettings.excludedFolderPeers.set([], for: account)
                }
                subscriber.putCompletion()
                return EmptyDisposable
            }
        }
        let accountPeerId = context.account.peerId
        let postbox = context.account.postbox
        return context.engine.peers.currentChatListFilters()
        |> take(1)
        |> mapToSignal { filters -> Signal<Set<VGPeerKey>, NoError> in
            var selected: [ChatListFilterData] = []
            for filter in filters {
                if case let .filter(id, _, _, data) = filter, folderIds.contains(id) {
                    selected.append(data)
                }
            }
            return postbox.transaction { transaction -> Set<VGPeerKey> in
                var result = Set<VGPeerKey>()
                for var data in selected {
                    // Membership must not change on every read or mute.
                    data.excludeRead = false
                    data.excludeMuted = false
                    let predicate = chatListFilterPredicate(filter: data, accountPeerId: accountPeerId)
                    for peer in transaction.getChatListPeers(groupId: .root, filterPredicate: predicate, additionalFilter: nil) {
                        result.insert(peer.id.vgKey)
                    }
                    if !data.excludeArchived {
                        for peer in transaction.getChatListPeers(groupId: Namespaces.PeerGroup.archive, filterPredicate: predicate, additionalFilter: nil) {
                            result.insert(peer.id.vgKey)
                        }
                    }
                    for peerId in data.includePeers.peers + data.includePeers.pinnedPeers {
                        result.insert(peerId.vgKey)
                    }
                }
                return result
            }
        }
        |> deliverOn(VGAntiDeleteAccounts.shared.queue)
        |> map { peers -> Void in
            if VGAntiDeleteSettings.excludedFolderPeers.value(for: account) != peers {
                VGAntiDeleteSettings.excludedFolderPeers.set(peers, for: account)
            }
            return Void()
        }
        |> ignoreValues
    }

    /// Follows the folders and the excluded-folder setting of every running account (main thread).
    static func start(sharedContext: SharedAccountContext) {
        if VGAntiDeleteFolderSync.activeAccountsDisposable != nil {
            return
        }
        VGAntiDeleteFolderSync.activeAccountsDisposable = (sharedContext.activeAccountContexts
        |> deliverOnMainQueue).start(next: { accounts in
            var alive = Set<AccountRecordId>()
            for (id, context, _) in accounts.accounts {
                alive.insert(id)
                if VGAntiDeleteFolderSync.started[id] != nil {
                    continue
                }
                let trigger = combineLatest(context.engine.peers.updatedChatListFilters(), VGAntiDeleteSettings.excludedFolders.signal(for: id.gg))
                // A burst of folder updates becomes one recomputation (the previous wait is dropped).
                VGAntiDeleteFolderSync.started[id] = (trigger
                |> mapToSignal { _ -> Signal<Never, NoError> in
                    return Signal<Void, NoError>.single(Void())
                    |> delay(1.0, queue: VGAntiDeleteAccounts.shared.queue)
                    |> mapToSignal { _ -> Signal<Never, NoError> in
                        return VGAntiDeleteFolderSync.sync(context: context)
                    }
                }).start()
            }
            for (id, disposable) in VGAntiDeleteFolderSync.started where !alive.contains(id) {
                disposable.dispose()
                VGAntiDeleteFolderSync.started.removeValue(forKey: id)
            }
        })
    }

    /// Foreground refresh: chats move between category folders without a folder change.
    static func refreshAll(sharedContext: SharedAccountContext) -> Signal<Never, NoError> {
        return sharedContext.activeAccountContexts
        |> take(1)
        |> mapToSignal { accounts -> Signal<Never, NoError> in
            var signal: Signal<Never, NoError> = .complete()
            for (_, context, _) in accounts.accounts {
                signal = signal |> then(VGAntiDeleteFolderSync.sync(context: context))
            }
            return signal
        }
    }
}

func vgMakeAntiDeleteExclusionsController(context: AccountContext) -> ViewController {
    let account = context.account.id.gg
    weak var weakController: ViewController?

    let peers = VGAntiDeleteSettings.excludedPeers.signal(for: account)
    |> mapToSignal { keys -> Signal<[EnginePeer], NoError> in
        let ids = keys.sorted().map { PeerId(vgKey: $0) }
        return context.engine.data.get(EngineDataMap(ids.map(TelegramEngine.EngineData.Item.Peer.Peer.init)))
        |> map { result -> [EnginePeer] in
            return ids.compactMap { id in
                return result[id] ?? nil
            }
        }
    }

    // A folder hidden from the app (a locked secret folder) is not listed; an exclusion already set
    // on it stays in force (the folder sync reads every folder).
    let model = combineLatest(queue: .mainQueue(), VGSettingsStore.shared.revision, peers, vgChatListFolders(context.engine.peers.updatedChatListFilters(), context: context))
    |> map { _, peers, filters -> VGADScreenModel in
        var model = VGADScreenModel(title: .text(VGStrings.AntiDelete.Exclusions.title), sections: [])

        let kinds: [(id: String, title: String, setting: VGSetting<Bool>)] = [
            ("groups", VGStrings.AntiDelete.Exclusions.groups, VGAntiDeleteSettings.excludeGroups),
            ("bots", VGStrings.AntiDelete.Exclusions.bots, VGAntiDeleteSettings.excludeBots),
            ("channels", VGStrings.AntiDelete.Exclusions.channels, VGAntiDeleteSettings.excludeChannels)
        ]
        var kindRows: [VGADRow] = [VGADRow(id: "kinds.header", kind: .header(VGStrings.AntiDelete.Exclusions.kindsHeader))]
        for item in kinds {
            kindRows.append(VGADRow(id: "kind.\(item.id)", kind: .toggle(title: item.title, value: item.setting.value)))
            let setting = item.setting
            model.toggle["kind.\(item.id)"] = { value in
                setting.set(value)
            }
        }
        kindRows.append(VGADRow(id: "kind.edits", kind: .toggle(title: VGStrings.AntiDelete.Exclusions.editsInExclusions, value: VGAntiDeleteSettings.editsInExclusions.value)))
        model.toggle["kind.edits"] = { value in
            VGAntiDeleteSettings.editsInExclusions.set(value)
        }
        kindRows.append(VGADRow(id: "kinds.footer", kind: .footer(VGStrings.AntiDelete.Exclusions.kindsFooter)))
        model.sections.append(VGADSection(id: "kinds", rows: kindRows))

        var chatRows: [VGADRow] = [VGADRow(id: "chats.header", kind: .header(VGStrings.AntiDelete.Exclusions.chatsHeader))]
        chatRows.append(VGADRow(id: "chats.add", kind: .action(title: VGStrings.AntiDelete.Exclusions.addChat, destructive: false)))
        model.tap["chats.add"] = {
            let controller = context.sharedContext.makePeerSelectionController(PeerSelectionControllerParams(context: context, filter: [.excludeSavedMessages, .doNotSearchMessages], hasContactSelector: false, title: VGStrings.AntiDelete.Exclusions.addChat))
            controller.peerSelected = { [weak controller] peer, _ in
                var current = VGAntiDeleteSettings.excludedPeers.value(for: account)
                current.insert(peer.id.vgKey)
                VGAntiDeleteSettings.excludedPeers.set(current, for: account)
                controller?.dismiss()
            }
            (weakController?.navigationController as? NavigationController)?.pushViewController(controller)
        }
        for peer in peers {
            let rowId = "chat.\(peer.id.vgKey.stringValue)"
            chatRows.append(VGADRow(id: rowId, kind: .peer(peer: peer, text: "", label: "", removeTitle: VGStrings.AntiDelete.Exclusions.remove)))
            let key = peer.id.vgKey
            model.remove[rowId] = {
                var current = VGAntiDeleteSettings.excludedPeers.value(for: account)
                current.remove(key)
                VGAntiDeleteSettings.excludedPeers.set(current, for: account)
            }
        }
        chatRows.append(VGADRow(id: "chats.footer", kind: .footer(VGStrings.AntiDelete.Exclusions.chatsFooter)))
        model.sections.append(VGADSection(id: "chats", rows: chatRows))

        var folderRows: [VGADRow] = [VGADRow(id: "folders.header", kind: .header(VGStrings.AntiDelete.Exclusions.foldersHeader))]
        let excludedFolders = VGAntiDeleteSettings.excludedFolders.value(for: account)
        var hasFolders = false
        for filter in filters {
            guard case let .filter(id, title, emoticon, _) = filter else {
                continue
            }
            hasFolders = true
            let rowId = "folder.\(id)"
            folderRows.append(VGADRow(id: rowId, kind: .toggle(title: (emoticon.map { $0 + " " } ?? "") + title.text, value: excludedFolders.contains(id))))
            model.toggle[rowId] = { value in
                var current = VGAntiDeleteSettings.excludedFolders.value(for: account)
                if value {
                    current.insert(id)
                } else {
                    current.remove(id)
                }
                VGAntiDeleteSettings.excludedFolders.set(current, for: account)
                let _ = VGAntiDeleteFolderSync.sync(context: context).start()
            }
        }
        folderRows.append(VGADRow(id: "folders.footer", kind: .footer(hasFolders ? VGStrings.AntiDelete.Exclusions.foldersFooter : VGStrings.AntiDelete.Exclusions.foldersEmpty)))
        model.sections.append(VGADSection(id: "folders", rows: folderRows))
        return model
    }

    let controller = vgMakeADListController(context: context, model: model)
    weakController = controller
    return controller
}
