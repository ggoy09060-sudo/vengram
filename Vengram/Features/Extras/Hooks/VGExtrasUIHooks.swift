// swift_library VGExtrasHooks: UI points of the Swiftgram-parity features (W5-SG) that need
// AccountContext. Below every module that calls them (the chat selection panel, TelegramUI): only
// VGCore, TelegramCore, AccountContext, Display. Handlers are registered by VGExtras. An empty
// point = upstream.

import Foundation
import UIKit
import Display
import TelegramCore
import AccountContext
import VGCore

/// A button VGExtras puts on the chat's selection panel.
public enum VGExtrasSelectionAction {
    /// Forward the selected messages to «Избранное» without opening it.
    case saveToCloud
    /// Pick a chat and forward the selected messages there without the author's name.
    case forwardWithoutAuthor
}

/// A long-pressed link in a chat: what VGExtras may add to its menu.
public struct VGExtrasLinkContext {
    public let context: AccountContext
    public let url: String
    /// Presents a controller over the chat (`in: .window(.root)`).
    public let present: (ViewController) -> Void

    public init(context: AccountContext, url: String, present: @escaping (ViewController) -> Void) {
        self.context = context
        self.url = url
        self.present = present
    }
}

/// One extra action of a link menu, drawn by the call site as a context menu item or an action sheet
/// button (both menus exist upstream).
public struct VGExtrasLinkAction {
    public let title: String
    /// Bundle image name of the context menu icon.
    public let iconName: String
    public let action: () -> Void

    public init(title: String, iconName: String, action: @escaping () -> Void) {
        self.title = title
        self.iconName = iconName
        self.action = action
    }
}

public enum VGExtrasUIHooks {
    /// Policy: perform a selection-panel action for these messages (main thread). `true` = handled.
    public static let selectionAction = VGHookPoint<(VGExtrasSelectionAction, AccountContext, [EngineMessage.Id]) -> Bool>("extras.selectionAction")

    /// Providers of extra actions for a long-pressed link (main thread).
    public static let linkActions = VGHookPoint<(VGExtrasLinkContext) -> [VGExtrasLinkAction]>("extras.linkActions")

    /// Policy: open an external link inside the app (SFSafariViewController) instead of Safari.
    /// `true` = handled. Main thread.
    public static let openInAppBrowser = VGHookPoint<(URL, AccountContext, NavigationController?) -> Bool>("extras.openInAppBrowser")

    /// GHOST hook target: ChatMessageSelectionInputPanelNode.
    public static func performSelectionAction(_ action: VGExtrasSelectionAction, context: AccountContext, messageIds: [EngineMessage.Id]) {
        for handler in VGExtrasUIHooks.selectionAction.handlers {
            if handler(action, context, messageIds) {
                return
            }
        }
    }

    /// GHOST hook target: ChatControllerOpenLinkContextMenu. Empty without handlers.
    public static func actions(forLink context: @autoclosure () -> VGExtrasLinkContext) -> [VGExtrasLinkAction] {
        if VGExtrasUIHooks.linkActions.isEmpty {
            return []
        }
        let value = context()
        var result: [VGExtrasLinkAction] = []
        for handler in VGExtrasUIHooks.linkActions.handlers {
            result.append(contentsOf: handler(value))
        }
        return result
    }

    /// GHOST hook target: OpenUrl, before the link leaves for an external browser.
    public static func handledInAppBrowser(_ url: URL, context: AccountContext, navigationController: NavigationController?) -> Bool {
        for handler in VGExtrasUIHooks.openInAppBrowser.handlers {
            if handler(url, context, navigationController) {
                return true
            }
        }
        return false
    }
}
