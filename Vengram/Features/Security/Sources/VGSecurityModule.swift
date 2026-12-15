import Foundation
import SwiftSignalKit
import TelegramCore
import TelegramPresentationData
import AccountContext
import ChatListUI
import VGCore
import VGHooks
import VGFeaturesShared

/// Entry point of the VGSecurity feature module. Owner: W3-4.
///
/// Settings, migrations and what the extensions need are in VGFeaturesShared
/// (`Sources/Security/`, registered before this module); here — the app: the common check
/// (`VGLocalAuthGate`), the chat lock, the secret folder, the account switch check and the account
/// button, screenshots, the passcode extras and the «Безопасность» menu.
public enum VGSecurityModule {
    private static var listRefreshDisposable: Disposable?

    /// Declares settings, menu rows, hook handlers and migrations. Called once on the main
    /// thread from `VGFeatures.registerAll()`, before `VGHookRegistry.freeze()`.
    public static func register() {
        VGSecurityMenu.register()
        VGChatLockHandlers.register()
        VGScreenshotPrivacy.register()
        VGPasscodeExtras.register()
        VGAccountSwitchGuard.shared.register()
        VGAccountHeaderButton.register()

        // The common check for the features that sit below this module (account backup, from Wraithgram).
        VGLocalAuthHooks.requestCheck.register({ context, reason, passcodeOnly, completion in
            if passcodeOnly && !VGAuthEnvironment.shared.state.hasTelegramPasscode {
                completion(true)
                return
            }
            VGLocalAuthGate.shared.authenticate(context: context, reason: reason, completion: completion)
        })

        VGChatListHooks.folders.register({ signal, context in
            return VGSecretFolder.shared.folders(signal, context: context)
        })

        VGLifecycleHooks.rootControllersDidLoad.register({ context, _ in
            VGAuthEnvironment.shared.start(sharedContext: context.sharedContext)
            VGAccountSwitchGuard.shared.start(context: context)
            VGAccountsList.shared.start(context: context)
            VGSecretFolder.shared.startMembership(context: context)
            VGSecurityModule.observeListPolicies()
        })
        VGLifecycleHooks.applicationDidEnterBackground.register({
            // The folder first: the chat lock covers the folder's open chats by its state.
            VGSecretFolder.shared.lockAll()
            VGChatLock.shared.applicationDidEnterBackground()
        })
        VGLifecycleHooks.applicationDidBecomeActive.register({
            VGAuthEnvironment.shared.refreshDevice()
            VGChatLock.shared.applicationDidBecomeActive()
        })
    }

    /// «Пароль на чаты» and «Защищать все чаты» change what every chat list row shows; the rows of
    /// single chats are laid out again by `VGChatListHooks.accessoryPeers`, the whole lists — by one
    /// re-emission of the PresentationData (only on these two switches, never on a timer).
    private static func observeListPolicies() {
        if VGSecurityModule.listRefreshDisposable != nil {
            return
        }
        var isFirst = true
        VGSecurityModule.listRefreshDisposable = (combineLatest(VGSecuritySharedSettings.chatLockEnabled.signal, VGSecuritySharedSettings.chatLockAllChats.signal)
        |> deliverOnMainQueue).start(next: { _, _ in
            if isFirst {
                isFirst = false
                return
            }
            VGThemeHooks.invalidate()
        })
    }
}
