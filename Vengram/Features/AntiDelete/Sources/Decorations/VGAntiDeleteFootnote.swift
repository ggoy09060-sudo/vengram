import Foundation
import UIKit
import TelegramCore
import AccountContext
import VGHooks
import VGFeaturesShared

/// «Показывать прежние версии под текстом»: the versions go into their own node under the text
/// of the bubble (`VGMessageDecoration.footnote`), so they are neither selected nor copied with
/// the message text and keep their own transparency.
/// Drawn by ChatMessageTextBubbleContentNode (`VGMessageFootnote`, `VGMessageDecoration.footnote`).
func vgApplyEditHistoryFootnote(_ decoration: inout VGMessageDecoration, history: VGEditHistoryMessageAttribute, context: AccountContext) {
    let presentationData = context.sharedContext.currentPresentationData.with { $0 }
    let value = VGAntiDeleteDecorations.versionsText(history, presentationData: presentationData)
    if value.text.isEmpty {
        return
    }
    let alpha = VGAntiDeleteSettings.alpha(forTransparency: VGAntiDeleteSettings.versionsTransparency.value)
    decoration.footnote = VGMessageFootnote(text: value.text, entities: value.entities, alpha: alpha)
}
