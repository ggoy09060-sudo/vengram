import Foundation
import UIKit
import Display
import Postbox
import SwiftSignalKit
import TelegramCore
import AccountContext
import PromptUI
import VGCore
import VGSettingsUI
import VGFeaturesShared

/// The profile the hyperlink stage links to. It is resolved when it is set: only a user this
/// account can see is accepted (a mention of an unknown user is dropped by Telegram silently when
/// the message is serialized), so a link never disappears without the user knowing.
enum VGHyperlinkTarget {
    private static var titles: [VGPeerKey: String] = [:]

    static func label(menuContext: VGMenuContext) -> String {
        guard let key = VGMessagesSettings.hyperlinkTarget.value(for: menuContext.accountID) else {
            return VGStrings.Sending.Menu.hyperlinkTargetNone
        }
        if let title = VGHyperlinkTarget.titles[key] {
            return title
        }
        let context = menuContext.context
        let _ = (context.engine.data.get(TelegramEngine.EngineData.Item.Peer.Peer(id: PeerId(vgKey: key)))
        |> deliverOnMainQueue).start(next: { peer in
            if let peer {
                VGHyperlinkTarget.titles[key] = peer.debugDisplayTitle
            }
        })
        return "\(key.id)"
    }

    static func edit(menuContext: VGMenuContext) {
        let context = menuContext.context
        let accountId = menuContext.accountID
        let current = VGMessagesSettings.hyperlinkTarget.value(for: accountId).map { "\($0.id)" }
        let controller = promptController(context: context, text: VGStrings.Sending.Hyperlink.promptTitle, subtitle: VGStrings.Sending.Hyperlink.promptText, value: current, characterLimit: 64, apply: { value in
            guard let value else {
                return
            }
            let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty {
                VGMessagesSettings.hyperlinkTarget.set(nil, for: accountId)
                return
            }
            VGHyperlinkTarget.resolve(trimmed, context: context, completion: { peer in
                guard let peer else {
                    menuContext.presentToast(VGStrings.Sending.Hyperlink.notFound)
                    return
                }
                guard case .user = peer else {
                    menuContext.presentToast(VGStrings.Sending.Hyperlink.notUser)
                    return
                }
                VGHyperlinkTarget.titles[peer.id.vgKey] = peer.debugDisplayTitle
                VGMessagesSettings.hyperlinkTarget.set(peer.id.vgKey, for: accountId)
            })
        })
        menuContext.present(controller)
    }

    private static func resolve(_ text: String, context: AccountContext, completion: @escaping (EnginePeer?) -> Void) {
        var value = text
        if value.hasPrefix("@") {
            value.removeFirst()
        }
        if let id = Int64(value), id > 0 {
            let peerId = PeerId(namespace: Namespaces.Peer.CloudUser, id: PeerId.Id._internalFromInt64Value(id))
            let _ = (context.engine.data.get(TelegramEngine.EngineData.Item.Peer.Peer(id: peerId))
            |> deliverOnMainQueue).start(next: { peer in
                completion(peer)
            })
            return
        }
        let _ = (context.engine.peers.resolvePeerByName(name: value, referrer: nil)
        |> mapToSignal { result -> Signal<EnginePeer?, NoError> in
            guard case let .result(peer) = result else {
                return .complete()
            }
            return .single(peer)
        }
        |> take(1)
        |> deliverOnMainQueue).start(next: { peer in
            completion(peer)
        })
    }
}
