// The message context menu: features add items («Прочитать», «История», «Изменить локально»,
// «Закладка», «Скопировать без защиты»…) and filter Telegram's own (SG-G1). One call site:
// the end of `contextMenuForChatPresentationInterfaceState` (ChatInterfaceStateContextMenus.swift).

import Foundation
import UIKit
import Display
import Postbox
import TelegramCore
import TelegramPresentationData
import AccountContext
import ContextUI
import VGCore

public struct VGMessageMenuContext {
    public let context: AccountContext
    public let chatLocation: ChatLocation
    /// The long-pressed message group (one message unless it is an album).
    public let messages: [Message]
    public let presentationData: PresentationData
    /// The chat forbids copying and forwarding (the chat's own protection, with features applied —
    /// `ChatPresentationInterfaceState.copyProtectionEnabled`); a message's own flag is
    /// `Message.isCopyProtected()`.
    public let isCopyProtectionEnabled: Bool

    public init(context: AccountContext, chatLocation: ChatLocation, messages: [Message], presentationData: PresentationData, isCopyProtectionEnabled: Bool = false) {
        self.context = context
        self.chatLocation = chatLocation
        self.messages = messages
        self.presentationData = presentationData
        self.isCopyProtectionEnabled = isCopyProtectionEnabled
    }
}

public struct VGMessageMenuEntry {
    public enum Position {
        /// Before Telegram's first item.
        case top
        /// After Telegram's items, before nothing.
        case bottom
    }

    public let position: Position
    public let item: ContextMenuItem

    public init(position: Position, item: ContextMenuItem) {
        self.position = position
        self.item = item
    }
}

public enum VGMessageMenuHooks {
    /// Providers of extra items. Actions dismiss the menu through the action's `f(.default)`.
    public static let items = VGHookPoint<(VGMessageMenuContext) -> [VGMessageMenuEntry]>("messageMenu.items")

    /// Transformer over the final list (hide Telegram's items, reorder).
    public static let filter = VGHookPoint<([ContextMenuItem], VGMessageMenuContext) -> [ContextMenuItem]>("messageMenu.filter")

    public static var isEmpty: Bool {
        return VGMessageMenuHooks.items.isEmpty && VGMessageMenuHooks.filter.isEmpty
    }

    public static func apply(_ actions: [ContextMenuItem], context: VGMessageMenuContext) -> [ContextMenuItem] {
        var top: [ContextMenuItem] = []
        var bottom: [ContextMenuItem] = []
        for handler in VGMessageMenuHooks.items.handlers {
            for entry in handler(context) {
                switch entry.position {
                case .top:
                    top.append(entry.item)
                case .bottom:
                    bottom.append(entry.item)
                }
            }
        }
        var result = actions
        if !top.isEmpty {
            result = top + [.separator] + result
        }
        if !bottom.isEmpty {
            result = result + [.separator] + bottom
        }
        for handler in VGMessageMenuHooks.filter.handlers {
            result = handler(result, context)
        }
        return result
    }
}
