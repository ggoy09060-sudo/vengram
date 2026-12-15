import Foundation
import UIKit
import UserNotifications
import Display
import SwiftSignalKit
import TelegramCore
import AccountContext
import VGCore
import VGHooks
import VGFeaturesShared

/// One message template: «;name» sent alone becomes `text` (from AstraGram).
struct VGMessageTemplate: Codable, Equatable, VGSettingValue {
    var name: String
    var text: String
}

/// Tools from AstraGram, placed in «Сообщения»: templates, keyword alerts, «mute all».
enum VGMessageToolsSettings {
    static let templates = VGSetting<[VGMessageTemplate]>("tools.templates", default: [])
    static let keywordAlerts = VGSetting<Bool>("tools.keywordAlerts", default: false)
    static let keywordAlertWords = VGSetting<[String]>("tools.keywordAlertWords", default: [])

    static func declare() {
        let _ = VGMessageToolsSettings.templates
        let _ = VGMessageToolsSettings.keywordAlerts
        let _ = VGMessageToolsSettings.keywordAlertWords
    }
}

// MARK: - Templates

enum VGMessageTemplates {
    static func register() {
        // Before the replacement rules and every other stage: the template's text is what they see.
        VGOutgoingHooks.textStages.register({ text, _ in
            if let expanded = VGMessageTemplates.expand(text.text) {
                text.text = expanded
                text.entities = []
            }
        }, order: -100)
    }

    /// «;name» (the whole message) → the template's text; «\n» in a template is a line break.
    static func expand(_ text: String) -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.hasPrefix(";"), trimmed.count > 1 else {
            return nil
        }
        let name = trimmed.dropFirst().trimmingCharacters(in: .whitespaces).lowercased()
        guard !name.isEmpty, let template = VGMessageToolsSettings.templates.value.first(where: { $0.name.lowercased() == name }) else {
            return nil
        }
        return template.text.replacingOccurrences(of: "\\n", with: "\n")
    }
}

// MARK: - Keyword alerts

/// A local notification when a message with one of the words arrives in a chat whose notifications are
/// off. Works while Vengram runs (open or just sent to the background): there is no server, so nothing
/// can wake the app for a muted chat.
final class VGKeywordAlerts {
    static let shared = VGKeywordAlerts()

    private var disposables: [Int64: Disposable] = [:]
    private var notified = Set<String>()

    static func register() {
        VGLifecycleHooks.rootControllersDidLoad.register({ context, _ in
            VGKeywordAlerts.shared.start(context: context)
        })
    }

    static func matches(_ text: String) -> Bool {
        let words = VGMessageToolsSettings.keywordAlertWords.value
        if words.isEmpty || text.isEmpty {
            return false
        }
        let lowercased = text.lowercased()
        return words.contains(where: { !$0.isEmpty && lowercased.contains($0.lowercased()) })
    }

    private func start(context: AccountContext) {
        let accountKey = context.account.id.int64
        self.disposables[accountKey]?.dispose()
        self.disposables[accountKey] = (context.account.stateManager.notificationMessages
        |> deliverOnMainQueue).start(next: { [weak self, weak context] list in
            guard let self, let context, VGMessageToolsSettings.keywordAlerts.value else {
                return
            }
            for (messages, _, notify, _) in list {
                // Chats with notifications on already alert as usual.
                if notify {
                    continue
                }
                for message in messages where message.flags.contains(.Incoming) && VGKeywordAlerts.matches(message.text) {
                    self.post(context: context, message: EngineMessage(message))
                }
            }
        })
    }

    private func post(context: AccountContext, message: EngineMessage) {
        let key = "\(context.account.id.int64).\(message.id.peerId.toInt64()).\(message.id.id)"
        if self.notified.contains(key) {
            return
        }
        self.notified.insert(key)
        if self.notified.count > 500 {
            self.notified.removeAll()
        }
        let presentationData = context.sharedContext.currentPresentationData.with { $0 }
        let content = UNMutableNotificationContent()
        if let peer = message.peers[message.id.peerId] {
            content.title = EnginePeer(peer).displayTitle(strings: presentationData.strings, displayOrder: presentationData.nameDisplayOrder)
        } else {
            content.title = "Vengram"
        }
        content.subtitle = VGStrings.Tools.KeywordAlerts.notificationSubtitle
        var body = message.text
        if body.count > 300 {
            body = String(body.prefix(300)) + "…"
        }
        content.body = body
        content.sound = .default
        let request = UNNotificationRequest(identifier: "vengram.keyword." + key, content: content, trigger: nil)
        UNUserNotificationCenter.current().add(request, withCompletionHandler: nil)
    }
}

// MARK: - Mute all groups and channels

/// «Заглушить все группы и каналы» (AstraGram's DEDSEC button): turns notifications off, for good, in
/// every group and channel of the chat list and the archive that still has them on. Private chats and
/// bots stay as they are.
enum VGMuteAll {
    static func run(context: AccountContext, completion: @escaping (Int) -> Void) {
        let lists = combineLatest(
            context.engine.messages.chatList(group: .root, count: 2000) |> filter { !$0.isLoading } |> take(1),
            context.engine.messages.chatList(group: .archive, count: 2000) |> filter { !$0.isLoading } |> take(1)
        )
        let _ = (lists
        |> deliverOnMainQueue).start(next: { root, archive in
            var peerIds: [EnginePeer.Id] = []
            var seen = Set<EnginePeer.Id>()
            for item in root.items + archive.items {
                guard !item.isMuted, let peer = item.renderedPeer.chatMainPeer, !seen.contains(peer.id) else {
                    continue
                }
                switch peer {
                case .legacyGroup, .channel:
                    seen.insert(peer.id)
                    peerIds.append(peer.id)
                default:
                    break
                }
            }
            if peerIds.isEmpty {
                completion(0)
                return
            }
            let updates = peerIds.map { context.engine.peers.updatePeerMuteSetting(peerId: $0, threadId: nil, muteInterval: Int32.max) }
            let _ = (combineLatest(updates)
            |> take(1)
            |> deliverOnMainQueue).start(completed: {
                completion(peerIds.count)
            })
        })
    }
}
