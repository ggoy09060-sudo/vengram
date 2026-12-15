import Foundation
import UIKit
import SwiftSignalKit
import Postbox
import Display
import TelegramCore
import TelegramPresentationData
import AccountContext
import ItemListUI
import ItemListPeerItem
import LocalizedPeerData
import VGCore
import VGSettingsUI
import VGFeaturesShared

/// «Безопасность»: «Защита чатов», «Код-пароль», «Аккаунты». «Двойное дно» registers nothing (not
/// ported, owner 2026-10-22), so that tab is not shown. The category, and the export / import / reset
/// of the settings, ask the common check while any protection is on — switching a protection off is
/// what an intruder with an unlocked phone would do.
enum VGSecurityMenu {
    static let chatsSection = VGMenuSectionID("security.chatProtection.chats")
    static let folderSection = VGMenuSectionID("security.chatProtection.folder")
    static let folderListSection = VGMenuSectionID("security.chatProtection.folderList")
    static let moreSection = VGMenuSectionID("security.chatProtection.more")
    static let passcodeOptionsSection = VGMenuSectionID("security.passcode.options")
    static let accountSettingsSection = VGMenuSectionID("security.accounts.settings")

    static func register() {
        VGSecurityMenu.registerAccessGate()
        VGSecurityMenu.registerChatProtection()
        VGSecurityMenu.registerPasscode()
        VGSecurityMenu.registerAccounts()
    }

    // MARK: Access

    /// A protection is on: entering «Безопасность» or exporting / importing / resetting needs the check.
    static func isAnyProtectionOn(account: VGAccountID) -> Bool {
        if VGSecuritySharedSettings.chatLockEnabled.value || VGSecuritySettings.accountSwitchAuth.value || VGSecuritySettings.passcodeLockOnLaunch.value {
            return true
        }
        return VGSecuritySettings.secretFolderId.value(for: account) != 0
    }

    private static let guardedActions: Set<String> = ["menu.export", "menu.import", "menu.reset"]

    private static func registerAccessGate() {
        VGMenuAccessGates.gate.register({ request, proceed in
            let isSecurity = request.path.contains(.category(.security)) && !request.unlocked.contains(.category(.security))
            var isGuardedAction = false
            if case let .action(rowId) = request.target {
                isGuardedAction = VGSecurityMenu.guardedActions.contains(rowId)
            }
            guard isSecurity || isGuardedAction else {
                return false
            }
            if !VGSecurityMenu.isAnyProtectionOn(account: request.context.account.id.gg) {
                return false
            }
            VGLocalAuthGate.shared.authenticate(context: request.context, reason: VGStrings.Security.Auth.reasonSettings, completion: { granted in
                if granted {
                    proceed()
                }
            })
            return true
        }, order: 100)
    }

    // MARK: Защита чатов

    private static func registerChatProtection() {
        let tab = VGMenuTabID.securityChatProtection
        let main = VGMenuSectionID.main(of: tab)
        let enabled: (VGMenuContext) -> Bool = { _ in VGSecuritySharedSettings.chatLockEnabled.value }

        VGMenuRegistry.register(section: VGMenuSectionDescriptor(
            id: VGSecurityMenu.chatsSection,
            screen: .tab(tab),
            order: 250,
            footer: { _ in VGStrings.Security.ChatLock.footer },
            isVisible: enabled
        ))
        VGMenuRegistry.register(section: VGMenuSectionDescriptor(id: VGSecurityMenu.folderSection, screen: .tab(tab), order: 300, header: { VGStrings.Security.Folder.header }, footer: { _ in VGStrings.Security.Folder.footer }))
        VGMenuRegistry.register(section: VGMenuSectionDescriptor(id: VGSecurityMenu.folderListSection, screen: .tab(tab), order: 350, header: { VGStrings.Security.Folder.chooseHeader }))
        VGMenuRegistry.register(section: VGMenuSectionDescriptor(id: VGSecurityMenu.moreSection, screen: .tab(tab), order: 400, footer: { _ in VGStrings.Security.Screenshot.footer }))

        VGMenuRegistry.register(VGMenuRow(
            id: "security.chatLock.enabled",
            section: main,
            order: 100,
            title: { VGStrings.Security.ChatLock.toggle },
            subtitle: { VGStrings.Security.ChatLock.toggleInfo },
            kind: .toggle(.global(VGSecuritySharedSettings.chatLockEnabled)),
            searchKeywords: { [VGStrings.Security.ChatLock.keywords] }
        ))
        VGMenuRegistry.register(VGMenuRow(
            id: "security.chatLock.allChats",
            section: main,
            order: 200,
            title: { VGStrings.Security.ChatLock.allChats },
            subtitle: { VGStrings.Security.ChatLock.allChatsInfo },
            kind: .toggle(.global(VGSecuritySharedSettings.chatLockAllChats)),
            isVisible: enabled
        ))
        VGMenuRegistry.register(VGMenuRow(
            id: "security.chatLock.autolock",
            section: main,
            order: 300,
            title: { VGStrings.Security.ChatLock.autolock },
            subtitle: { VGStrings.Security.ChatLock.autolockInfo },
            kind: .toggle(.global(VGSecuritySettings.chatLockAutolock)),
            isVisible: enabled
        ))
        VGMenuRegistry.register(VGMenuRow(
            id: "security.chatLock.autolockTimeout",
            section: main,
            order: 400,
            title: { VGStrings.Security.ChatLock.timeout },
            kind: .choice(.global(VGSecuritySettings.chatLockAutolockTimeout), options: [
                VGMenuChoiceOption(value: "0", title: { VGStrings.Security.ChatLock.timeoutImmediately }),
                VGMenuChoiceOption(value: "15", title: { VGStrings.Security.ChatLock.timeoutSeconds(count: 15) }),
                VGMenuChoiceOption(value: "30", title: { VGStrings.Security.ChatLock.timeoutSeconds(count: 30) }),
                VGMenuChoiceOption(value: "60", title: { VGStrings.Security.ChatLock.timeoutMinutes(count: 1) }),
                VGMenuChoiceOption(value: "300", title: { VGStrings.Security.ChatLock.timeoutMinutes(count: 5) })
            ]),
            isVisible: { _ in VGSecuritySharedSettings.chatLockEnabled.value && VGSecuritySettings.chatLockAutolock.value }
        ))

        // The chosen chats of the account.
        VGMenuRegistry.register(VGMenuRow(
            id: "security.chatLock.choose",
            section: VGSecurityMenu.chatsSection,
            order: 100,
            title: { VGStrings.Security.ChatLock.choose },
            icon: .bundle("Chat/Context Menu/AddUser"),
            kind: .action({ context in
                VGSecurityMenu.presentChatPicker(context)
            }),
            isVisible: { _ in !VGSecuritySharedSettings.chatLockAllChats.value },
            label: { context in
                let count = VGSecuritySharedSettings.chatLockPeers.value(for: context.accountID).count
                return count > 0 ? "\(count)" : nil
            }
        ))
        VGMenuRegistry.register(dynamicRowsIn: VGSecurityMenu.chatsSection, { context in
            return VGSecurityMenu.chatRows(context)
        })

        // Secret folder.
        VGMenuRegistry.register(VGMenuRow(
            id: "security.secretFolder.open",
            section: VGSecurityMenu.folderSection,
            order: 100,
            title: { VGStrings.Security.Folder.open },
            icon: .bundle("Chat/Context Menu/Lock"),
            kind: .action({ context in
                VGSecretFolder.shared.open(context)
            }),
            isVisible: { context in VGSecuritySettings.secretFolderId.value(for: context.accountID) != 0 },
            searchKeywords: { [VGStrings.Security.Folder.keywords] }
        ))
        VGMenuRegistry.register(VGMenuRow(
            id: "security.secretFolder.protectChats",
            section: VGSecurityMenu.folderSection,
            order: 200,
            title: { VGStrings.Security.Folder.protectChats },
            subtitle: { VGStrings.Security.Folder.protectChatsInfo },
            kind: .toggle(.account(VGSecuritySettings.secretFolderProtectChats)),
            isVisible: { context in VGSecuritySettings.secretFolderId.value(for: context.accountID) != 0 }
        ))
        VGMenuRegistry.register(dynamicRowsIn: VGSecurityMenu.folderListSection, { context in
            return VGSecurityMenu.folderRows(context)
        })

        // Accounts and screenshots.
        VGMenuRegistry.register(VGMenuRow(
            id: "security.accountSwitchAuth",
            section: VGSecurityMenu.moreSection,
            order: 100,
            title: { VGStrings.Security.Accounts.switchAuth },
            subtitle: { VGStrings.Security.Accounts.switchAuthInfo },
            kind: .toggle(.global(VGSecuritySettings.accountSwitchAuth))
        ))
        VGMenuRegistry.register(VGMenuRow(
            id: "security.screenshotPrivacy",
            section: VGSecurityMenu.moreSection,
            order: 200,
            title: { VGStrings.Security.Screenshot.toggle },
            subtitle: { VGStrings.Security.Screenshot.toggleInfo },
            kind: .toggle(.global(VGSecuritySettings.screenshotPrivacy)),
            searchKeywords: { [VGStrings.Security.Screenshot.keywords] }
        ))
        VGMenuRegistry.register(VGMenuRow(
            id: "security.screenshotPrivacyChatList",
            section: VGSecurityMenu.moreSection,
            order: 300,
            title: { VGStrings.Security.Screenshot.chatList },
            kind: .toggle(.global(VGSecuritySettings.screenshotPrivacyChatList)),
            isVisible: { _ in VGSecuritySettings.screenshotPrivacy.value }
        ))
    }

    /// «Выбрать чаты»: Telegram's chat picker over the chats protected so far.
    private static func presentChatPicker(_ menuContext: VGMenuContext) {
        let context = menuContext.context
        let account = context.account.id.gg
        let presentationData = context.sharedContext.currentPresentationData.with { $0 }
        var selected = Set<EnginePeer.Id>()
        for key in VGSecuritySharedSettings.chatLockPeers.value(for: account) {
            selected.insert(PeerId(vgKey: key))
        }
        let controller = context.sharedContext.makeContactMultiselectionController(ContactMultiselectionControllerParams(context: context, mode: .chatSelection(ContactMultiselectionControllerMode.ChatSelection(
            title: VGStrings.Security.ChatLock.choose,
            searchPlaceholder: presentationData.strings.Common_Search,
            selectedChats: selected,
            additionalCategories: nil,
            chatListFilters: nil
        )), alwaysEnabled: true))
        let _ = (controller.result
        |> take(1)
        |> deliverOnMainQueue).start(next: { [weak controller] result in
            guard case let .result(peerIds, _) = result else {
                controller?.dismiss()
                return
            }
            var keys = Set<VGPeerKey>()
            for peerId in peerIds {
                if case let .peer(value) = peerId {
                    keys.insert(value.vgKey)
                }
            }
            VGSecuritySharedSettings.chatLockPeers.set(keys, for: account)
            controller?.dismiss()
        })
        menuContext.present(controller, arguments: ViewControllerPresentationArguments(presentationAnimation: .modalSheet))
    }

    /// The protected chats of the account, sorted by name; swipe to remove.
    private static func chatRows(_ providerContext: VGMenuContext) -> Signal<[VGMenuRow], NoError> {
        let context = providerContext.context
        let account = context.account.id.gg
        let revealed = ValuePromise<EnginePeer.Id?>(nil, ignoreRepeated: true)
        let peers: Signal<[EnginePeer], NoError> = VGSecuritySharedSettings.chatLockPeers.signal(for: account)
        |> map { keys -> [EnginePeer.Id] in
            return keys.map { PeerId(vgKey: $0) }
        }
        |> mapToSignal { peerIds -> Signal<[EnginePeer], NoError> in
            return context.engine.data.subscribe(EngineDataMap(peerIds.map(TelegramEngine.EngineData.Item.Peer.Peer.init)))
            |> map { map -> [EnginePeer] in
                return map.values.compactMap { $0 }
            }
        }
        return combineLatest(peers, revealed.get(), context.sharedContext.presentationData, VGSecuritySharedSettings.chatLockAllChats.signal)
        |> map { peers, revealedPeerId, presentationData, allChats -> [VGMenuRow] in
            if allChats {
                return []
            }
            let sorted = peers.sorted(by: { lhs, rhs in
                let lhsTitle = lhs.displayTitle(strings: presentationData.strings, displayOrder: presentationData.nameDisplayOrder)
                let rhsTitle = rhs.displayTitle(strings: presentationData.strings, displayOrder: presentationData.nameDisplayOrder)
                return lhsTitle.localizedCaseInsensitiveCompare(rhsTitle) == .orderedAscending
            })
            var rows: [VGMenuRow] = []
            for (index, peer) in sorted.enumerated() {
                let peerId = peer.id
                let isRevealed = revealedPeerId == peerId
                rows.append(VGMenuRow(id: "security.chatLock.peer.\(peerId.vgKey.stringValue)", section: VGSecurityMenu.chatsSection, order: 1000 + index, title: { "" }, kind: .custom({ rowContext in
                    let presentationData = rowContext.presentationData
                    let remove: (EnginePeer.Id) -> Void = { peerId in
                        var keys = VGSecuritySharedSettings.chatLockPeers.value(for: account)
                        keys.remove(peerId.vgKey)
                        VGSecuritySharedSettings.chatLockPeers.set(keys, for: account)
                    }
                    return ItemListPeerItem(presentationData: rowContext.itemListPresentationData, systemStyle: .glass, dateTimeFormat: presentationData.dateTimeFormat, nameDisplayOrder: presentationData.nameDisplayOrder, context: rowContext.context, peer: peer, presence: nil, text: .none, label: .none, editing: ItemListPeerItemEditing(editable: true, editing: false, revealed: isRevealed), revealOptions: ItemListPeerItemRevealOptions(options: [ItemListPeerItemRevealOption(type: .destructive, title: VGStrings.Security.ChatLock.remove, action: {
                        remove(peerId)
                    })]), switchValue: nil, enabled: true, selectable: false, sectionId: rowContext.sectionId, action: nil, setPeerIdWithRevealedOptions: { peerId, fromPeerId in
                        if peerId != nil || fromPeerId != nil {
                            revealed.set(peerId)
                        }
                    }, removePeer: { peerId in
                        remove(peerId)
                    })
                })))
            }
            return rows
        }
    }

    /// The account's folders as a single choice («Нет» first).
    private static func folderRows(_ providerContext: VGMenuContext) -> Signal<[VGMenuRow], NoError> {
        let context = providerContext.context
        let account = context.account.id.gg
        return combineLatest(VGSecretFolder.folderChoices(context: context), VGSecuritySettings.secretFolderId.signal(for: account))
        |> map { folders, selectedId -> [VGMenuRow] in
            var choices: [(Int32, String?)] = [(0, nil)]
            for (id, title) in folders {
                choices.append((id, title))
            }
            var rows: [VGMenuRow] = []
            for (index, choice) in choices.enumerated() {
                let id = choice.0
                let title = choice.1
                let checked = id == selectedId
                rows.append(VGMenuRow(id: "security.secretFolder.choice.\(id)", section: VGSecurityMenu.folderListSection, order: 1000 + index, title: { title ?? VGStrings.Security.Folder.none }, kind: .custom({ rowContext in
                    return ItemListCheckboxItem(presentationData: rowContext.itemListPresentationData, systemStyle: .glass, title: title ?? VGStrings.Security.Folder.none, style: .left, checked: checked, zeroSeparatorInsets: false, sectionId: rowContext.sectionId, action: {
                        if VGSecuritySettings.secretFolderId.value(for: account) != id {
                            VGSecuritySettings.secretFolderId.set(id, for: account)
                            // A newly chosen folder starts locked.
                            VGSecretFolder.shared.lockAll()
                        }
                    })
                })))
            }
            if folders.isEmpty {
                rows.append(VGMenuRow(id: "security.secretFolder.empty", section: VGSecurityMenu.folderListSection, order: 5000, title: { "" }, kind: .custom({ rowContext in
                    return ItemListTextItem(presentationData: rowContext.itemListPresentationData, text: .plain(VGStrings.Security.Folder.noFolders), sectionId: rowContext.sectionId)
                })))
            }
            return rows
        }
    }

    // MARK: Код-пароль

    private static func registerPasscode() {
        let tab = VGMenuTabID.securityPasscode
        let main = VGMenuSectionID.main(of: tab)
        VGMenuRegistry.register(section: VGMenuSectionDescriptor(id: VGSecurityMenu.passcodeOptionsSection, screen: .tab(tab), order: 300, footer: { _ in VGStrings.Security.Passcode.footer }))

        VGMenuRegistry.register(VGMenuRow(
            id: "security.passcode.open",
            section: main,
            order: 100,
            title: { VGStrings.Security.Passcode.open },
            icon: .bundle("Chat/Context Menu/Lock"),
            kind: .action({ context in
                VGPasscodeExtras.openTelegramPasscode(context)
            }),
            searchKeywords: { [VGStrings.Security.Passcode.keywords] }
        ))
        VGMenuRegistry.register(VGMenuRow(
            id: "security.passcode.lockNow",
            section: main,
            order: 200,
            title: { VGStrings.Security.Passcode.lockNow },
            subtitle: { VGStrings.Security.Passcode.lockNowInfo },
            kind: .action({ context in
                VGPasscodeExtras.lockNow(context)
            })
        ))
        VGMenuRegistry.register(VGMenuRow(
            id: "security.passcode.lockOnLaunch",
            section: VGSecurityMenu.passcodeOptionsSection,
            order: 100,
            title: { VGStrings.Security.Passcode.lockOnLaunch },
            subtitle: { VGStrings.Security.Passcode.lockOnLaunchInfo },
            kind: .toggle(.global(VGSecuritySettings.passcodeLockOnLaunch))
        ))
        VGMenuRegistry.register(VGMenuRow(
            id: "security.passcode.moreAutolockOptions",
            section: VGSecurityMenu.passcodeOptionsSection,
            order: 200,
            title: { VGStrings.Security.Passcode.moreAutolock },
            subtitle: { VGStrings.Security.Passcode.moreAutolockInfo },
            kind: .toggle(.global(VGSecuritySettings.passcodeMoreAutolockOptions))
        ))
    }

    // MARK: Аккаунты

    private static func registerAccounts() {
        let tab = VGMenuTabID.securityAccounts
        let main = VGMenuSectionID.main(of: tab)
        VGMenuRegistry.register(section: VGMenuSectionDescriptor(id: VGSecurityMenu.accountSettingsSection, screen: .tab(tab), order: 300, header: { VGStrings.Security.AccountSettings.header }, footer: { _ in VGStrings.Security.AccountSettings.footer }))

        VGMenuRegistry.register(VGMenuRow(
            id: "security.accounts.headerButton",
            section: main,
            order: 100,
            title: { VGStrings.Security.Accounts.headerButton },
            subtitle: { VGStrings.Security.Accounts.headerButtonInfo },
            kind: .toggle(.global(VGSecuritySettings.accountsHeaderButton))
        ))
        VGMenuRegistry.register(VGMenuRow(
            id: "security.accounts.copySettings",
            section: VGSecurityMenu.accountSettingsSection,
            order: 100,
            title: { VGStrings.Security.AccountSettings.copy },
            icon: .bundle("Chat/Context Menu/Copy"),
            kind: .action({ context in
                VGAccountSettingsCopy.present(context)
            }),
            searchKeywords: { [VGStrings.Security.AccountSettings.keywords] }
        ))
    }
}
