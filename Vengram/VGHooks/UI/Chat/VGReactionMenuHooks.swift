// The menu of a long press on a reaction under a message (who reacted, the emoji pack): features add
// their actions (OWN1108-B item 11: «Добавить в мой набор» of «Набор реакций»). One call site: the end of
// `ChatControllerImpl.openMessageReactionContextMenu` (ChatControllerOpenMessageReactionContextMenu.swift),
// through `vgAppendReactionMenuActions` (VGHooks/TelegramUI).

import Foundation
import TelegramCore
import AccountContext
import VGCore

public struct VGReactionMenuAction {
    public let title: String
    /// Bundle image of the icon ("Chat/Context Menu/…").
    public let iconName: String
    /// Runs after the menu is dismissed.
    public let perform: () -> Void

    public init(title: String, iconName: String, perform: @escaping () -> Void) {
        self.title = title
        self.iconName = iconName
        self.perform = perform
    }
}

public enum VGReactionMenuHooks {
    /// Providers (all, in order): actions for the long-pressed reaction of a message. Main thread.
    public static let actions = VGHookPoint<(AccountContext, MessageReaction.Reaction) -> [VGReactionMenuAction]>("reactionMenu.actions")

    public static func collect(context: AccountContext, reaction: MessageReaction.Reaction) -> [VGReactionMenuAction] {
        var result: [VGReactionMenuAction] = []
        for handler in VGReactionMenuHooks.actions.handlers {
            result.append(contentsOf: handler(context, reaction))
        }
        return result
    }
}
