import Foundation
import UIKit
import VGCore
import VGSettingsUI
import VGFeaturesShared

/// The «Приватность» preview: a mini chat as the other person sees you. The header is your own
/// avatar with «в сети» / «был(а) недавно»; while ghost mode keeps your read receipt their message
/// stays at one check (no mark by the time — the owner had it removed). It follows the switches of
/// the account the menu is open for.
enum VGGhostPreview {
    static func register() {
        VGMenuRegistry.register(VGMenuRow(
            id: "ghostMode.preview",
            section: .privacyPreview,
            order: 100,
            title: { "" },
            kind: .preview(.miniChat(VGMiniChatConfiguration(scope: "ghostMode", height: 196.0, content: { context in
                let account = context.accountID
                let hidesOnline = VGGhostPolicy.isFunctionOn(.online, account: account)
                let hidesReads = VGGhostPolicy.isFunctionOn(.readReceipts, account: account)
                let status: String
                let statusIsAccent: Bool
                if hidesOnline {
                    status = VGStrings.GhostMode.Preview.recently
                    statusIsAccent = false
                } else {
                    status = VGStrings.GhostMode.Preview.online
                    statusIsAccent = true
                }
                var question = VGPreviewMessage(id: 1, isOutgoing: true, text: VGStrings.GhostMode.Preview.question, ageSeconds: 240)
                if hidesReads {
                    question.isUnread = true
                }
                var messages = [question]
                if !hidesReads {
                    messages.append(VGPreviewMessage(id: 2, isOutgoing: false, text: VGStrings.GhostMode.Preview.answer, ageSeconds: 120))
                }
                return VGMiniChatContent(header: VGMiniChatHeader(peer: .account, status: status, statusIsAccent: statusIsAccent), messages: messages)
            })))
        ))
    }
}
