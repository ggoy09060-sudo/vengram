// The attributed text of a text bubble after entities are applied and before layout (color
// swatches after hex colors…). Call site: ChatMessageTextBubbleContentNode, for every layout of a
// text bubble: handlers cache their own work per message version.

import Foundation
import UIKit
import Postbox
import TelegramCore
import AccountContext
import VGCore

public struct VGMessageTextContext {
    public let message: Message
    public let context: AccountContext
}

public enum VGMessageTextHooks {
    /// Transformer of the attributed text of a text bubble. Return the same object when nothing applies.
    public static let attributedText = VGHookPoint<(NSAttributedString, VGMessageTextContext) -> NSAttributedString>("messageText.attributedText")

    public static func attributedText(_ text: NSAttributedString, message: Message, context: AccountContext) -> NSAttributedString {
        if VGMessageTextHooks.attributedText.isEmpty {
            return text
        }
        let textContext = VGMessageTextContext(message: message, context: context)
        var result = text
        for handler in VGMessageTextHooks.attributedText.handlers {
            result = handler(result, textContext)
        }
        return result
    }
}
