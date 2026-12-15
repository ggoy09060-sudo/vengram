import Foundation
import UIKit
import Display
import Postbox
import SwiftSignalKit
import TelegramCore
import AccountContext
import PresentationDataUtils
import PromptUI
import VGCore
import VGSettingsUI
import VGFeaturesShared

// MARK: - Replacement rules

/// One rule set (the old visible and hidden systems are merged). A rule is added or edited with
/// two prompts; the setting is written once per completed edit, never per keystroke.
func vgMakeReplacementRulesScreen(menuContext: VGMenuContext) -> ViewController {
    let context = menuContext.context
    func edit(index: Int?) {
        let rules = VGOutgoingPipeline.replacementRules.value
        let current = index.flatMap { $0 < rules.count ? rules[$0] : nil }
        menuContext.present(promptController(context: context, text: VGStrings.Sending.Rules.sourcePrompt, value: current?.source, characterLimit: 128, apply: { source in
            guard let source = source?.trimmingCharacters(in: .whitespacesAndNewlines), !source.isEmpty else {
                return
            }
            menuContext.present(promptController(context: context, text: VGStrings.Sending.Rules.replacementPrompt, value: current?.replacement, characterLimit: 512, apply: { replacement in
                guard let replacement else {
                    return
                }
                var updated = VGOutgoingPipeline.replacementRules.value
                let rule = VGTextReplacementRule(source: source, replacement: replacement)
                if let index, index < updated.count {
                    updated[index] = rule
                } else {
                    updated.removeAll(where: { $0.source.lowercased() == source.lowercased() })
                    updated.append(rule)
                }
                VGOutgoingPipeline.replacementRules.set(updated)
            }))
        }))
    }
    return vgMakeEditableListScreen(context: context, content: {
        let items = VGOutgoingPipeline.replacementRules.value.enumerated().map { index, rule in
            return VGEditableListItem(id: "\(index)", title: rule.source + " → " + rule.replacement)
        }
        return VGEditableListContent(title: VGStrings.Sending.Rules.title, addTitle: VGStrings.Sending.Rules.add, emptyText: VGStrings.Sending.Rules.empty, footer: VGStrings.Sending.Rules.footer, items: items)
    }, add: {
        edit(index: nil)
    }, select: { id in
        guard let index = Int(id) else {
            return
        }
        vgPresentActionSheet(context: context, title: nil, actions: [
            (VGStrings.Sending.Rules.edit, false, {
                edit(index: index)
            }),
            (VGStrings.Sending.Rules.delete, true, {
                var updated = VGOutgoingPipeline.replacementRules.value
                if index < updated.count {
                    updated.remove(at: index)
                    VGOutgoingPipeline.replacementRules.set(updated)
                }
            })
        ], present: { menuContext.present($0) })
    })
}

// MARK: - Keyword filter

func vgMakeKeywordsScreen(menuContext: VGMenuContext) -> ViewController {
    let context = menuContext.context
    return vgMakeEditableListScreen(context: context, content: {
        let items = VGMessagesSettings.keywords.value.enumerated().map { index, word in
            return VGEditableListItem(id: "\(index)", title: word)
        }
        return VGEditableListContent(title: VGStrings.Chats.Keywords.title, addTitle: VGStrings.Chats.Keywords.add, emptyText: VGStrings.Chats.Keywords.empty, footer: VGStrings.Chats.Keywords.footer, items: items)
    }, add: {
        menuContext.present(promptController(context: context, text: VGStrings.Chats.Keywords.prompt, value: nil, characterLimit: 128, apply: { value in
            guard let word = value?.trimmingCharacters(in: .whitespacesAndNewlines), !word.isEmpty else {
                return
            }
            var words = VGMessagesSettings.keywords.value
            if !words.contains(where: { $0.caseInsensitiveCompare(word) == .orderedSame }) {
                words.append(word)
                VGMessagesSettings.keywords.set(words)
            }
        }))
    }, select: { id in
        guard let index = Int(id) else {
            return
        }
        vgPresentActionSheet(context: context, title: nil, actions: [
            (VGStrings.Chats.Keywords.delete, true, {
                var words = VGMessagesSettings.keywords.value
                if index < words.count {
                    words.remove(at: index)
                    VGMessagesSettings.keywords.set(words)
                }
            })
        ], present: { menuContext.present($0) })
    })
}

// MARK: - Peers of the account (local creator mode, notification exceptions)

/// Peers for a list screen: loaded once per set of keys, the list rebuilds when they arrive.
private final class VGPeerTitles {
    private(set) var peers: [VGPeerKey: EnginePeer] = [:]
    private let updated = ValuePromise<Int>(0, ignoreRepeated: false)
    private var counter = 0
    private var requested = Set<VGPeerKey>()

    var signal: Signal<Void, NoError> {
        return self.updated.get() |> map { _ in Void() }
    }

    func load(_ keys: [VGPeerKey], context: AccountContext) {
        let missing = keys.filter { !self.requested.contains($0) }
        if missing.isEmpty {
            return
        }
        for key in missing {
            self.requested.insert(key)
        }
        let _ = (context.engine.data.get(EngineDataMap(missing.map { TelegramEngine.EngineData.Item.Peer.Peer(id: PeerId(vgKey: $0)) }))
        |> deliverOnMainQueue).start(next: { [weak self] result in
            guard let self else {
                return
            }
            for (peerId, peer) in result {
                if let peer {
                    self.peers[peerId.vgKey] = peer
                }
            }
            self.counter += 1
            self.updated.set(self.counter)
        })
    }
}

func vgMakeLocalCreatorScreen(menuContext: VGMenuContext) -> ViewController {
    let context = menuContext.context
    let accountId = menuContext.accountID
    let titles = VGPeerTitles()
    return vgMakeEditableListScreen(context: context, extra: titles.signal, content: {
        let keys = VGMessagesSettings.localCreatorChannels.value(for: accountId).sorted()
        titles.load(keys, context: context)
        let items = keys.map { key -> VGEditableListItem in
            let peer = titles.peers[key]
            return VGEditableListItem(id: key.stringValue, title: peer?.debugDisplayTitle ?? key.stringValue, peer: peer)
        }
        return VGEditableListContent(title: VGStrings.Chats.LocalCreator.title, addTitle: nil, emptyText: VGStrings.Chats.LocalCreator.empty, footer: VGStrings.Chats.LocalCreator.footer, items: items)
    }, add: nil, select: { id in
        guard let key = VGPeerKey(string: id) else {
            return
        }
        vgPresentActionSheet(context: context, title: nil, actions: [
            (VGStrings.Chats.LocalCreator.disable, true, {
                VGLocalCreatorMode.setLocalMode(false, peerId: PeerId(vgKey: key), accountId: accountId)
            })
        ], present: { menuContext.present($0) })
    })
}

/// Per-chat exceptions of SG-H1 (the old client read them in the extension, nothing wrote them).
enum VGNotificationExceptions {
    static func peerKeys(accountId: VGAccountID) -> [VGPeerKey] {
        let pinned = VGMessagesSettings.pinnedNotificationExceptions.value(for: accountId)
        let mentions = VGMessagesSettings.mentionNotificationExceptions.value(for: accountId)
        var keys = Set<VGPeerKey>()
        for key in pinned.keys {
            if let value = VGPeerKey(string: key) {
                keys.insert(value)
            }
        }
        for key in mentions.keys {
            if let value = VGPeerKey(string: key) {
                keys.insert(value)
            }
        }
        return keys.sorted()
    }

    static func modeTitle(_ value: String?) -> String {
        guard let value, let mode = VGNotificationDeliveryMode(rawValue: value) else {
            return VGStrings.Notifications.Exceptions.general
        }
        switch mode {
        case .standard:
            return VGStrings.Notifications.Menu.modeStandard
        case .silent:
            return VGStrings.Notifications.Menu.modeSilent
        case .disabled:
            return VGStrings.Notifications.Menu.modeDisabled
        }
    }

    static func set(_ mode: VGNotificationDeliveryMode?, kind: VGNotificationFilter.Kind, peer: VGPeerKey, accountId: VGAccountID) {
        let setting: VGAccountSetting<[String: String]>
        switch kind {
        case .pinnedMessage:
            setting = VGMessagesSettings.pinnedNotificationExceptions
        case .mentionOrReply:
            setting = VGMessagesSettings.mentionNotificationExceptions
        }
        var values = setting.value(for: accountId)
        values[peer.stringValue] = mode?.rawValue
        setting.set(values, for: accountId)
    }

    static func chooseMode(kind: VGNotificationFilter.Kind, peer: VGPeerKey, accountId: VGAccountID, menuContext: VGMenuContext) {
        let title = kind == .pinnedMessage ? VGStrings.Notifications.Menu.pinned : VGStrings.Notifications.Menu.mentions
        vgPresentActionSheet(context: menuContext.context, title: title, actions: [
            (VGStrings.Notifications.Exceptions.general, false, {
                VGNotificationExceptions.set(nil, kind: kind, peer: peer, accountId: accountId)
            }),
            (VGStrings.Notifications.Menu.modeStandard, false, {
                VGNotificationExceptions.set(.standard, kind: kind, peer: peer, accountId: accountId)
            }),
            (VGStrings.Notifications.Menu.modeSilent, false, {
                VGNotificationExceptions.set(.silent, kind: kind, peer: peer, accountId: accountId)
            }),
            (VGStrings.Notifications.Menu.modeDisabled, false, {
                VGNotificationExceptions.set(.disabled, kind: kind, peer: peer, accountId: accountId)
            })
        ], present: { menuContext.present($0) })
    }
}

func vgMakeNotificationExceptionsScreen(menuContext: VGMenuContext) -> ViewController {
    let context = menuContext.context
    let accountId = menuContext.accountID
    let titles = VGPeerTitles()
    let edit: (VGPeerKey) -> Void = { key in
        vgPresentActionSheet(context: context, title: nil, actions: [
            (VGStrings.Notifications.Menu.pinned, false, {
                VGNotificationExceptions.chooseMode(kind: .pinnedMessage, peer: key, accountId: accountId, menuContext: menuContext)
            }),
            (VGStrings.Notifications.Menu.mentions, false, {
                VGNotificationExceptions.chooseMode(kind: .mentionOrReply, peer: key, accountId: accountId, menuContext: menuContext)
            }),
            (VGStrings.Notifications.Exceptions.remove, true, {
                VGNotificationExceptions.set(nil, kind: .pinnedMessage, peer: key, accountId: accountId)
                VGNotificationExceptions.set(nil, kind: .mentionOrReply, peer: key, accountId: accountId)
            })
        ], present: { menuContext.present($0) })
    }
    return vgMakeEditableListScreen(context: context, extra: titles.signal, content: {
        let keys = VGNotificationExceptions.peerKeys(accountId: accountId)
        titles.load(keys, context: context)
        let pinned = VGMessagesSettings.pinnedNotificationExceptions.value(for: accountId)
        let mentions = VGMessagesSettings.mentionNotificationExceptions.value(for: accountId)
        let items = keys.map { key -> VGEditableListItem in
            let peer = titles.peers[key]
            let label = VGStrings.Notifications.Exceptions.pinnedValue(mode: VGNotificationExceptions.modeTitle(pinned[key.stringValue])) + " · " + VGStrings.Notifications.Exceptions.mentionsValue(mode: VGNotificationExceptions.modeTitle(mentions[key.stringValue]))
            return VGEditableListItem(id: key.stringValue, title: peer?.debugDisplayTitle ?? key.stringValue, label: label, peer: peer)
        }
        return VGEditableListContent(title: VGStrings.Notifications.Exceptions.title, addTitle: VGStrings.Notifications.Exceptions.add, emptyText: VGStrings.Notifications.Exceptions.empty, footer: VGStrings.Notifications.Menu.footer, items: items)
    }, add: {
        guard let navigationController = menuContext.navigationController else {
            return
        }
        let controller = context.sharedContext.makePeerSelectionController(PeerSelectionControllerParams(context: context, filter: [.excludeSecretChats, .doNotSearchMessages], hasFilters: true, hasContactSelector: false))
        controller.peerSelected = { [weak controller] peer, _ in
            controller?.dismiss()
            edit(peer.id.vgKey)
        }
        navigationController.pushViewController(controller)
    }, select: { id in
        if let key = VGPeerKey(string: id) {
            edit(key)
        }
    })
}
