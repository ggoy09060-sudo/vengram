import Foundation
import UIKit
import Display
import SwiftSignalKit
import TelegramCore
import TelegramPresentationData
import AccountContext
import PresentationDataUtils
import AlertUI
import LocalizedPeerData
import VGCore
import VGHooks
import VGFeaturesShared

/// «Следы»: what gives you away besides ghost mode itself.
///
/// - «Скрыть свой номер в Настройках» — the number is decided at every display (Settings header and
///   row, own profile), so the switch applies at once, without a restart, and has one place.
/// - «Подтверждать звонки» — a question before an outgoing call (point `VGCallHooks.outgoingCall`,
///   request R1).
/// - «Предупреждать перед историей» — before stories open, and only when the view would really be
///   sent (ghost mode does not keep it); the stories wait and nothing is marked as seen until the
///   answer (point `VGStoryHooks.openGate`, request R2).
enum VGGhostTraces {
    static func register() {
        // Ahead of a replaced (fake) number: hiding wins.
        VGPeerInfoHooks.displayedPhoneNumber.register({ request in
            if request.isAccountPeer && VGGhostSettings.hidePhoneInSettings.value {
                return .hidden
            }
            return nil
        }, order: -100)

        VGCallHooks.outgoingCall.register({ request, proceed in
            if !VGGhostSettings.confirmCalls.value {
                return false
            }
            VGGhostTraces.confirmCall(request, proceed: proceed)
            return true
        }, order: 100)

        VGStoryHooks.openGate.register({ request, completion in
            if !VGGhostSettings.warnBeforeStories.value {
                return false
            }
            if let peerId = request.peerId, VGGhostPolicy.hides(.storyViews, peerId: peerId, account: request.context.account.id.gg) {
                // Ghost mode keeps the view: nothing to warn about.
                return false
            }
            VGGhostTraces.warnBeforeStories(request, completion: completion)
            return true
        }, order: 100)
    }

    private static func confirmCall(_ request: VGOutgoingCallRequest, proceed: @escaping () -> Void) {
        let context = request.context
        let _ = (context.engine.data.get(TelegramEngine.EngineData.Item.Peer.Peer(id: request.peerId))
        |> deliverOnMainQueue).start(next: { peer in
            let presentationData = context.sharedContext.currentPresentationData.with { $0 }
            let name = peer?.compactDisplayTitle ?? ""
            let text = request.isVideo ? VGStrings.GhostMode.Call.confirmVideo(name: name) : VGStrings.GhostMode.Call.confirmAudio(name: name)
            context.sharedContext.mainWindow?.present(textAlertController(context: context, title: nil, text: text, actions: [
                TextAlertAction(type: .genericAction, title: presentationData.strings.Common_Cancel, action: {}),
                TextAlertAction(type: .defaultAction, title: VGStrings.GhostMode.Call.call, action: {
                    proceed()
                })
            ]), on: .root)
        })
    }

    private static func warnBeforeStories(_ request: VGStoryOpenRequest, completion: @escaping (Bool) -> Void) {
        let context = request.context
        let alert = textAlertController(context: context, title: VGStrings.GhostMode.Stories.warnTitle, text: VGStrings.GhostMode.Stories.warnText, actions: [
            TextAlertAction(type: .genericAction, title: VGStrings.GhostMode.Stories.close, action: {
                completion(false)
            }),
            TextAlertAction(type: .defaultAction, title: VGStrings.GhostMode.Stories.watch, action: {
                completion(true)
            })
        ], dismissOnOutsideTap: false)
        if let controller = request.controller {
            controller.present(alert, in: .window(.root))
        } else {
            context.sharedContext.mainWindow?.present(alert, on: .root)
        }
    }
}
