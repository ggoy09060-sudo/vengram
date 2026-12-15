// The chat list screen's chrome: its container node after layout (search field, folder panel,
// Android-style buttons) and the navigation bar component after layout (gradient, snow, folder
// tabs placement). Here, not in ChatListUI, because ChatListNavigationBar lives in
// ChatListHeaderComponent, below ChatListUI. Row-level points: `VGChatListHooks` (ChatListUI).

import Foundation
import UIKit
import AsyncDisplayKit
import Display
import AccountContext
import VGCore

public struct VGChatListContainerLayout {
    public let context: AccountContext
    /// ChatListControllerNode.
    public let node: ASDisplayNode
    public let layout: ContainerViewLayout
    public let navigationBarHeight: CGFloat
    public let transition: ContainedViewLayoutTransition
    /// Height Vengram's own bottom chrome takes above `layout.intrinsicInsets.bottom` (the
    /// «Папки внизу» strip with its gaps); 0 = none. Floating buttons go above it.
    public let bottomAccessoryHeight: CGFloat
    /// The list itself (the container of the chat list pages), a subview of `node.view`. Decorations
    /// of the list's content belong right above it — under the folder strip, search and the rest.
    public let contentView: UIView?
}

public struct VGChatListNavigationBarLayout {
    /// ChatListNavigationBar.View.
    public let view: UIView
    public let size: CGSize
    public let isAnimated: Bool
}

public enum VGChatListChromeHooks {
    /// Observer after the chat list container's layout (main thread).
    public static let containerDidLayout = VGHookPoint<(VGChatListContainerLayout) -> Void>("chatListChrome.containerDidLayout")

    /// Observer after the chat list navigation bar's layout (main thread, scroll path).
    public static let navigationBarDidLayout = VGHookPoint<(VGChatListNavigationBarLayout) -> Void>("chatListChrome.navigationBarDidLayout")

    /// Policy: `false` turns off "swipe right to record a story" on the chat list.
    public static let storyCameraSwipe = VGHookPoint<(AccountContext) -> Bool?>("chatListChrome.storyCameraSwipe")

    public static func notifyContainerDidLayout(context: AccountContext, node: ASDisplayNode, layout: ContainerViewLayout, navigationBarHeight: CGFloat, transition: ContainedViewLayoutTransition, bottomAccessoryHeight: CGFloat = 0.0, contentView: UIView? = nil) {
        if VGChatListChromeHooks.containerDidLayout.isEmpty {
            return
        }
        let value = VGChatListContainerLayout(context: context, node: node, layout: layout, navigationBarHeight: navigationBarHeight, transition: transition, bottomAccessoryHeight: bottomAccessoryHeight, contentView: contentView)
        for handler in VGChatListChromeHooks.containerDidLayout.handlers {
            handler(value)
        }
    }

    public static func notifyNavigationBarDidLayout(view: UIView, size: CGSize, isAnimated: Bool) {
        if VGChatListChromeHooks.navigationBarDidLayout.isEmpty {
            return
        }
        let value = VGChatListNavigationBarLayout(view: view, size: size, isAnimated: isAnimated)
        for handler in VGChatListChromeHooks.navigationBarDidLayout.handlers {
            handler(value)
        }
    }

    public static func allowsStoryCameraSwipe(context: AccountContext) -> Bool {
        for handler in VGChatListChromeHooks.storyCameraSwipe.handlers {
            if let value = handler(context) {
                return value
            }
        }
        return true
    }
}
