import Foundation
import UIKit
import SwiftSignalKit
import Postbox
import Display
import TelegramCore
import TelegramPresentationData
import AccountContext
import ContextUI
import AppBundle
import ChatListUI
import VGCore
import VGHooks
import VGFeaturesShared

/// Where «Пароль на чаты» (and the chats of a locked secret folder) reach into Telegram — through the
/// points, not through eleven edits of the chat screen:
/// - opening a chat (`openChat`) asks first; a peek or a chat screen reached any other way is covered
///   (`lifecycle`) and asks when it appears; reading stops while the cover is up;
/// - the chat list row shows «Чат защищён» instead of the text, no thumbnails, no author line;
/// - the search leaves the chat's messages out (every tab);
/// - pushes, banners, the widget and Siri — `VGChatProtection` in VGFeaturesShared;
/// - the profile's «…» menu protects / unprotects one chat (unprotecting asks first).
enum VGChatLockHandlers {
    static func register() {
        let lock = VGChatLock.shared

        VGChatScreenHooks.openChat.register({ params, proceed in
            return lock.interceptOpen(params, proceed: proceed)
        }, order: -100)
        VGChatScreenHooks.lifecycle.register({ event, screen in
            lock.screenEvent(event, screen: screen)
        })

        // Lists: first, so that no other preview handler shows the text of a protected chat.
        VGChatListHooks.previewText.register({ row in
            guard VGChatLockHandlers.hidesRow(row) else {
                return nil
            }
            let fontSize = row.context.sharedContext.currentPresentationData.with { $0 }.listsFontSize.itemListBaseFontSize
            return NSAttributedString(string: VGStrings.Security.ChatLock.previewText, font: Font.regular(floor(fontSize * 15.0 / 17.0)), textColor: row.theme.chatList.messageTextColor)
        }, order: -1000)
        VGChatListHooks.hidesMediaPreview.register({ row in
            return VGChatLockHandlers.hidesRow(row)
        })
        VGChatListHooks.hidesLastMessageAuthor.register({ row in
            return VGChatLockHandlers.hidesRow(row)
        })
        VGChatListHooks.hidesSearchMessages.register({ context, message in
            return lock.hidesContentInLists(account: context.account.id.gg, peerId: message.id.peerId)
        })
        // Rows of chats whose protection or folder lock changed are laid out again (the set changes
        // rarely: a chat added to / removed from the list, the folder opened / locked).
        VGChatListHooks.accessoryPeers.register({ context in
            return VGChatLockHandlers.relayoutPeers(context: context)
        })

        VGPeerInfoHooks.menuItems.register({ info in
            return VGChatLockHandlers.profileMenuItems(info)
        })
        // A profile opened outside the chat: its shared media stay covered until the check.
        VGProfileMediaLock.register()
    }

    private static func hidesRow(_ row: VGChatListRowContext) -> Bool {
        guard let peer = row.peer else {
            return false
        }
        let lock = VGChatLock.shared
        lock.notePeer(peer)
        return lock.hidesContentInLists(account: row.context.account.id.gg, peerId: peer.id)
    }

    private static func relayoutPeers(context: AccountContext) -> Signal<Set<EnginePeer.Id>, NoError> {
        let account = context.account.id.gg
        return combineLatest(
            VGSecuritySharedSettings.chatLockEnabled.signal,
            VGSecuritySharedSettings.chatLockPeers.signal(for: account),
            VGSecuritySharedSettings.secretFolderPeers.signal(for: account),
            VGSecretFolder.shared.unlockedSignal(account: account)
        )
        |> map { enabled, peers, folderPeers, folderUnlocked -> Set<EnginePeer.Id> in
            var result = Set<EnginePeer.Id>()
            if enabled {
                for key in peers {
                    result.insert(PeerId(vgKey: key))
                }
            }
            if !folderUnlocked {
                for key in folderPeers {
                    result.insert(PeerId(vgKey: key))
                }
            }
            return result
        }
        |> distinctUntilChanged
    }

    // MARK: Profile menu

    private static func profileMenuItems(_ info: VGPeerInfoContext) -> [ContextMenuItem] {
        guard !info.isSettings, VGSecuritySharedSettings.chatLockEnabled.value, !VGSecuritySharedSettings.chatLockAllChats.value else {
            return []
        }
        let peerId = info.chatPeer?.id ?? info.peer.id
        if peerId == info.context.account.peerId || !VGChatProtection.isLockable(peerId) {
            return []
        }
        let context = info.context
        let account = context.account.id.gg
        let key = peerId.vgKey
        let isProtected = VGSecuritySharedSettings.chatLockPeers.value(for: account).contains(key)
        let title = isProtected ? VGStrings.Security.ChatLock.unprotectChat : VGStrings.Security.ChatLock.protectChat
        return [.action(ContextMenuActionItem(text: title, icon: { theme in
            return generateTintedImage(image: UIImage(bundleImageName: "Chat/Context Menu/Lock"), color: theme.contextMenu.primaryColor)
        }, action: { _, f in
            f(.default)
            let apply: () -> Void = {
                var peers = VGSecuritySharedSettings.chatLockPeers.value(for: account)
                if isProtected {
                    peers.remove(key)
                } else {
                    peers.insert(key)
                }
                VGSecuritySharedSettings.chatLockPeers.set(peers, for: account)
            }
            if isProtected {
                // Taking a chat out of the protection is what an intruder would do: ask first.
                VGLocalAuthGate.shared.authenticate(context: context, reason: VGStrings.Security.Auth.reasonSettings, completion: { granted in
                    if granted {
                        apply()
                    }
                })
            } else {
                apply()
            }
        }))]
    }
}
