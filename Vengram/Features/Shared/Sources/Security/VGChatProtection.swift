import Foundation
import Postbox
import TelegramCore
import VGCore

/// Which chats are protected — configuration only (the app's unlock state is VGSecurity's). One
/// answer for every place that must not show a protected chat's content: the chat list preview and
/// the search (app), the push text (notification service), in-app banners, the widget and Siri.
public enum VGChatProtection {
    /// The chat is protected by «Пароль на чаты» or belongs to the locked-away secret folder.
    /// Snapshot reads only: layout paths, signal maps, the extensions.
    public static func isProtected(account: VGAccountID, peerId: PeerId) -> Bool {
        let key = peerId.vgKey
        if VGSecuritySharedSettings.chatLockEnabled.value {
            if VGSecuritySharedSettings.chatLockAllChats.value {
                return VGChatProtection.isLockable(peerId)
            }
            if VGSecuritySharedSettings.chatLockPeers.value(for: account).contains(key) {
                return true
            }
        }
        return VGSecuritySharedSettings.secretFolderPeers.value(for: account).contains(key)
    }

    /// «Все чаты» means every chat except Telegram's service notifications (777000): login codes must
    /// stay readable in their pushes.
    public static func isLockable(_ peerId: PeerId) -> Bool {
        if peerId.namespace == Namespaces.Peer.CloudUser && peerId.id._internalGetInt64Value() == 777000 {
            return false
        }
        return true
    }

    /// Notification service, Siri, in-app banners, widget (VGContentPrivacyHooks.hidesContent) and the
    /// push text (VGNotificationServiceHooks.content).
    static func register() {
        VGContentPrivacyHooks.hidesContent.register({ accountId, peerId in
            return VGChatProtection.isProtected(account: accountId.gg, peerId: peerId)
        })
        VGNotificationServiceHooks.content.register({ content, context in
            guard let accountId = context.accountId, let peerId = context.peerId, !content.isHidden else {
                return
            }
            if !VGChatProtection.isProtected(account: accountId.gg, peerId: peerId) {
                return
            }
            VGChatProtection.adoptAppLanguage()
            content.body = VGStrings.Security.Notifications.hiddenText
            content.hidesAttachments = true
        }, order: 10000)
    }

    /// The extension does not learn Telegram's language from a PresentationData; the app leaves it in
    /// `extensionLanguage` (the user's manual Vengram language still wins inside VGLocalization).
    private static func adoptAppLanguage() {
        if VGCore.environment?.process.isApp ?? true {
            return
        }
        let code = VGSecuritySharedSettings.extensionLanguage.value
        if !code.isEmpty {
            VGLocalization.shared.setTelegramLanguageCode(code)
        }
    }
}
