import Foundation
import UIKit
import AsyncDisplayKit
import Display
import TelegramCore
import AccountContext
import UIKitRuntimeUtils
import VGCore
import VGHooks
import VGFeaturesShared

/// «Скрывать чат на скриншотах»: one setting (`security.screenshotPrivacy`), one point that applies
/// it (`VGChatScreenHooks.hidesChromeFromCapture` → header, input panel, the panels over it,
/// navigation buttons, quick buttons come out empty on screenshots and screen recordings; the
/// messages stay; no send animation). The menu row and the chat's quick button write the same
/// setting — the button no longer flips any master switch. «И список чатов» does the same for the
/// whole chat list screen (rows, header, folder tabs).
enum VGScreenshotPrivacy {
    private static var chatListKey: UInt8 = 0

    static func register() {
        VGChatScreenHooks.hidesChromeFromCapture.register({ _, _ in
            return VGSecuritySettings.screenshotPrivacy.value
        })
        VGQuickActions.actions.register(VGQuickAction(
            id: VGQuickActionIds.screenshotPrivacy,
            order: 700,
            title: { VGStrings.Security.Screenshot.quickAction },
            iconName: "Chat/Context Menu/Lock",
            isOn: { _ in
                return VGSecuritySettings.screenshotPrivacy.value
            },
            perform: { context in
                VGSecuritySettings.screenshotPrivacy.set(!VGSecuritySettings.screenshotPrivacy.value)
                // The chat applies it on its next layout: ask for one now.
                (context.chatController as? ViewController)?.requestLayout(transition: .immediate)
            }
        ))
        VGChatListChromeHooks.containerDidLayout.register({ layout in
            let hides = VGSecuritySettings.screenshotPrivacy.value && VGSecuritySettings.screenshotPrivacyChatList.value
            let node = layout.node
            let applied = (objc_getAssociatedObject(node, &VGScreenshotPrivacy.chatListKey) as? NSNumber)?.boolValue ?? false
            if hides == applied {
                return
            }
            objc_setAssociatedObject(node, &VGScreenshotPrivacy.chatListKey, NSNumber(value: hides), .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
            setLayerDisableScreenshots(node.layer, hides)
        })
    }
}
