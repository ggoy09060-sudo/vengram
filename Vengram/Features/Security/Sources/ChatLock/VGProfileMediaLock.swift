import Foundation
import UIKit
import ObjectiveC
import AsyncDisplayKit
import Display
import TelegramCore
import AccountContext
import VGCore
import VGHooks
import VGFeaturesShared

/// The shared media of a protected chat in its profile (`VGPeerInfoHooks.paneContainerDidLayout`):
/// a profile opened from the contacts, the search or a mention shows a lock over the media area
/// («Медиа», «Файлы», «Ссылки»…) until the common check passes — the same rule as the chat's own
/// cover. A profile opened from the unlocked chat is not asked again (the chat's grant covers it);
/// a grant given here lives as long as this profile screen.
enum VGProfileMediaLock {
    private static var coverKey: UInt8 = 0

    static func register() {
        VGPeerInfoHooks.paneContainerDidLayout.register({ layout in
            VGProfileMediaLock.update(layout)
        })
    }

    /// Main thread, every layout of the profile: answers from memory, touches views only on change.
    private static func update(_ layout: VGPeerInfoPaneLayout) {
        let container = layout.paneContainer
        let context = layout.context
        let account = context.account.id.gg
        let peerId = layout.peerId
        var locked = false
        if !layout.isSettings && layout.hasPanes && peerId != context.account.peerId {
            locked = VGChatLock.shared.needsUnlock(account: account, peerId: peerId, controller: layout.controller)
        }
        let existing = objc_getAssociatedObject(container, &VGProfileMediaLock.coverKey) as? VGLockCoverView
        if !locked {
            if let existing {
                existing.removeFromSuperview()
                objc_setAssociatedObject(container, &VGProfileMediaLock.coverKey, nil, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
            }
            return
        }
        let cover: VGLockCoverView
        if let existing {
            cover = existing
        } else {
            let presentationData = context.sharedContext.currentPresentationData.with { $0 }
            cover = VGLockCoverView(theme: presentationData.theme, title: VGStrings.Security.ChatLock.mediaCoverTitle, unlockTitle: VGStrings.Security.ChatLock.coverUnlock, closeTitle: nil, contentTopInset: 48.0)
            let controller = layout.controller
            cover.unlock = { [weak container, weak controller] in
                VGLocalAuthGate.shared.authenticate(context: context, reason: VGStrings.Security.Auth.reasonChat, completion: { granted in
                    guard granted, let controller else {
                        return
                    }
                    VGChatLock.shared.grant(account: account, peerId: peerId, controller: controller)
                    if let container, let cover = objc_getAssociatedObject(container, &VGProfileMediaLock.coverKey) as? VGLockCoverView {
                        cover.removeFromSuperview()
                        objc_setAssociatedObject(container, &VGProfileMediaLock.coverKey, nil, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
                    }
                    controller.requestLayout(transition: .immediate)
                })
            }
            container.view.addSubview(cover)
            objc_setAssociatedObject(container, &VGProfileMediaLock.coverKey, cover, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        }
        cover.frame = container.bounds
        // Panes are added to the container later (tab switches, loading): stay above them, for
        // touches too.
        container.view.bringSubviewToFront(cover)
    }
}
