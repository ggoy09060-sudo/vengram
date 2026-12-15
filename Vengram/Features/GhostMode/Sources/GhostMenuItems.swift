import Foundation
import UIKit
import Display
import SwiftSignalKit
import Postbox
import TelegramCore
import TelegramPresentationData
import TelegramStringFormatting
import LocalizedPeerData
import AccountContext
import ContextUI
import AppBundle
import UndoUI
import VGCore
import VGHooks
import VGFeaturesShared

/// Toast at the bottom of the current screen.
func vgGhostToast(context: AccountContext, text: String) {
    let presentationData = context.sharedContext.currentPresentationData.with { $0 }
    context.sharedContext.mainWindow?.present(UndoOverlayController(presentationData: presentationData, content: .info(title: nil, text: text, timeout: nil, customUndoText: nil), elevatedLayout: false, action: { _ in
        return false
    }), on: .root)
}

private func vgGhostMenuIcon(_ name: String) -> (PresentationTheme) -> UIImage? {
    return { theme in
        return generateTintedImage(image: UIImage(bundleImageName: name), color: theme.contextMenu.primaryColor)
    }
}

/// «Прочитать» in the menus of messages, stories and media, and the ghost-mode items of a profile's
/// «…» menu («Исключения», «Подглядеть онлайн»).
enum VGGhostMenuItems {
    static func register() {
        VGMessageMenuHooks.items.register({ menuContext in
            return VGGhostMenuItems.messageItems(menuContext)
        }, order: 100)
        VGStoryHooks.menuItems.register({ menuContext in
            return VGGhostMenuItems.storyItems(menuContext)
        }, order: 100)
        VGGalleryHooks.menuItems.register({ menuContext in
            return VGGhostMenuItems.galleryItems(menuContext)
        }, order: 100)
        VGPeerInfoHooks.menuItems.register({ peerInfoContext in
            return VGGhostMenuItems.profileItems(peerInfoContext)
        }, order: 100)
    }

    // MARK: Message

    private static func messageItems(_ menuContext: VGMessageMenuContext) -> [VGMessageMenuEntry] {
        let context = menuContext.context
        let account = context.account.id.gg
        guard let message = menuContext.messages.max(by: { $0.id.id < $1.id.id }), message.flags.contains(.Incoming) else {
            return []
        }
        let peerId = message.id.peerId
        if peerId.namespace == Namespaces.Peer.SecretChat {
            if message.id.namespace != Namespaces.Message.SecretIncoming {
                return []
            }
        } else if message.id.namespace != Namespaces.Message.Cloud {
            return []
        }
        if !VGGhostPolicy.hides(.readReceipts, peerId: peerId, account: account) {
            return []
        }
        let threadId = menuContext.chatLocation.threadId
        let key = peerId.vgGhostReadKey(threadId: threadId)
        // Known to be read on the server already: nothing to send (no flag threaded through the menu's data).
        if peerId.namespace != Namespaces.Peer.SecretChat, let serverMax = VGGhostReadLedger.shared.serverReadMaxId(account: account, key: key), message.id.id <= serverMax {
            return []
        }
        let item = ContextMenuItem.action(ContextMenuActionItem(text: VGStrings.GhostMode.Action.read, icon: vgGhostMenuIcon("Chat/Context Menu/Read"), action: { _, f in
            f(.default)
            let _ = (VGGhostMenuItems.read(context: context, message: message, threadId: threadId)
            |> deliverOnMainQueue).start(next: { success in
                vgGhostToast(context: context, text: success ? VGStrings.GhostMode.Action.readDone : VGStrings.GhostMode.Action.failed)
            })
        }))
        return [VGMessageMenuEntry(position: .top, item: item)]
    }

    /// Reads the chat on the server up to the message (and the message's "listened" mark), then on the
    /// device. The push the local read schedules finds the server ahead and sends nothing.
    static func read(context: AccountContext, message: Message, threadId: Int64?) -> Signal<Bool, NoError> {
        let account = context.account
        let peerId = message.id.peerId
        var contents: Signal<Bool, NoError> = .single(true)
        if message.attributes.contains(where: { $0 is ConsumableContentMessageAttribute }) {
            contents = VGGhostExplicitReads.readContents(account: account, peerId: peerId, messageIds: [message.id.id])
        }
        return VGGhostExplicitReads.readHistory(account: account, peerId: peerId, threadId: threadId, maxId: message.id.id, maxTimestamp: message.timestamp)
        |> mapToSignal { success -> Signal<Bool, NoError> in
            if !success {
                return .single(false)
            }
            let local: Signal<Never, NoError>
            if threadId == nil {
                local = context.engine.messages.applyMaxReadIndexInteractively(index: message.index) |> ignoreValues
            } else {
                local = .complete()
            }
            return local
            |> mapToSignal { _ -> Signal<Bool, NoError> in
            }
            |> then(contents)
        }
    }

    // MARK: Story

    private static func storyItems(_ menuContext: VGStoryMenuContext) -> [ContextMenuItem] {
        let context = menuContext.context
        let account = context.account.id.gg
        let peerId = menuContext.peer.id
        if peerId == context.account.peerId || !VGGhostPolicy.hides(.storyViews, peerId: peerId, account: account) {
            return []
        }
        let storyId = menuContext.storyItem.id
        let isExpired = menuContext.storyItem.expirationTimestamp <= Int32(Date().timeIntervalSince1970)
        return [.action(ContextMenuActionItem(text: VGStrings.GhostMode.Action.readStory, icon: vgGhostMenuIcon("Chat/Context Menu/Eye"), action: { _, f in
            f(.default)
            let _ = (VGGhostExplicitReads.readStory(account: context.account, peerId: peerId, storyId: storyId, isExpired: isExpired)
            |> deliverOnMainQueue).start(next: { success in
                vgGhostToast(context: context, text: success ? VGStrings.GhostMode.Action.readStoryDone : VGStrings.GhostMode.Action.failed)
            })
        }))]
    }

    // MARK: Gallery (self-destructing media)

    private static func galleryItems(_ menuContext: VGGalleryMenuContext) -> [ContextMenuItem] {
        let context = menuContext.context
        let account = context.account.id.gg
        guard let message = menuContext.message, message.flags.contains(.Incoming), message.vgRawContainsSecretMedia else { // raw: kept media opens in the regular gallery (VGRestrictionHooks.secretMediaDisplay)
            return []
        }
        let peerId = message.id.peerId
        // Secret chats report "opened" through their own layer, which an explicit read here can
        // not reach; ghost mode keeps that report on the device (`.messageContents`).
        if peerId.namespace == Namespaces.Peer.SecretChat || message.id.namespace != Namespaces.Message.Cloud {
            return []
        }
        if !VGGhostPolicy.hides(.readReceipts, peerId: peerId, account: account) {
            return []
        }
        let messageId = message.id
        return [.action(ContextMenuActionItem(text: VGStrings.GhostMode.Action.readMedia, icon: vgGhostMenuIcon("Chat/Context Menu/Eye"), action: { _, f in
            f(.default)
            let _ = (VGGhostExplicitReads.readContents(account: context.account, peerId: peerId, messageIds: [messageId.id])
            |> deliverOnMainQueue).start(next: { success in
                vgGhostToast(context: context, text: success ? VGStrings.GhostMode.Action.readMediaDone : VGStrings.GhostMode.Action.failed)
            })
        }))]
    }

    // MARK: Profile

    private static func profileItems(_ peerInfoContext: VGPeerInfoContext) -> [ContextMenuItem] {
        if peerInfoContext.isSettings {
            return []
        }
        let context = peerInfoContext.context
        let account = context.account.id.gg
        let peer = peerInfoContext.peer
        if peer.id == context.account.peerId {
            return []
        }
        VGGhostPeerTraits.shared.learn(peer, account: account)
        var items: [ContextMenuItem] = []

        let explicit = VGGhostPolicy.explicitException(for: peer.id, account: account)
        let source = VGGhostPolicy.exceptionSource(for: peer.id, account: account)
        if VGGhostPolicy.isEnabled(account) || explicit != nil {
            let key = peer.id.vgGhostKey
            let navigationController = peerInfoContext.controller?.navigationController as? NavigationController
            switch source {
            case .explicit:
                items.append(.action(ContextMenuActionItem(text: VGStrings.GhostMode.Profile.editException, icon: vgGhostMenuIcon("Chat/Context Menu/Settings"), action: { _, f in
                    f(.default)
                    navigationController?.pushViewController(vgGhostExceptionController(context: context, peerId: peer.id))
                })))
                items.append(.action(ContextMenuActionItem(text: VGStrings.GhostMode.Profile.removeException, textColor: .destructive, icon: { theme in
                    return generateTintedImage(image: UIImage(bundleImageName: "Chat/Context Menu/Delete"), color: theme.contextMenu.destructiveColor)
                }, action: { _, f in
                    f(.default)
                    vgGhostUpdateExceptions(account: account) { exceptions in
                        exceptions.removeValue(forKey: key)
                    }
                    vgGhostToast(context: context, text: VGStrings.GhostMode.Profile.removed)
                })))
            case .type, .folder:
                // Excepted through its type or a folder: «Убрать» pulls this one chat back into ghost mode.
                items.append(.action(ContextMenuActionItem(text: VGStrings.GhostMode.Profile.removeException, icon: vgGhostMenuIcon("Chat/Context Menu/EyeLocked"), action: { _, f in
                    f(.default)
                    vgGhostUpdateExceptions(account: account) { exceptions in
                        exceptions[key] = .forcedGhost
                    }
                    vgGhostToast(context: context, text: VGStrings.GhostMode.Profile.forced)
                })))
            case .forced:
                items.append(.action(ContextMenuActionItem(text: VGStrings.GhostMode.Profile.restoreException, icon: vgGhostMenuIcon("Chat/Context Menu/Eye"), action: { _, f in
                    f(.default)
                    vgGhostUpdateExceptions(account: account) { exceptions in
                        exceptions.removeValue(forKey: key)
                    }
                    vgGhostToast(context: context, text: VGStrings.GhostMode.Profile.added)
                })))
            case .none:
                items.append(.action(ContextMenuActionItem(text: VGStrings.GhostMode.Profile.addException, icon: vgGhostMenuIcon("Chat/Context Menu/Eye"), action: { _, f in
                    f(.default)
                    vgGhostUpdateExceptions(account: account) { exceptions in
                        exceptions[key] = VGGhostException()
                    }
                    vgGhostToast(context: context, text: VGStrings.GhostMode.Profile.added)
                })))
            }
        }

        if case let .user(user) = peer, user.botInfo == nil, !user.flags.contains(.isSupport), !user.isDeleted {
            items.append(.action(ContextMenuActionItem(text: VGStrings.GhostMode.Profile.peek, icon: vgGhostMenuIcon("Chat/Context Menu/Eye"), action: { _, f in
                f(.default)
                let _ = (VGGhostPeekOnline.peek(context: context, peerId: user.id)
                |> deliverOnMainQueue).start(next: { result in
                    let presentationData = context.sharedContext.currentPresentationData.with { $0 }
                    let name = EnginePeer.user(user).compactDisplayTitle
                    switch result {
                    case let .presence(presence):
                        if let presence = presence {
                            let (status, _) = stringAndActivityForUserPresence(strings: presentationData.strings, dateTimeFormat: presentationData.dateTimeFormat, presence: presence, relativeTo: Int32(Date().timeIntervalSince1970))
                            vgGhostToast(context: context, text: VGStrings.GhostMode.Profile.peekResult(name: name, status: status))
                        } else {
                            vgGhostToast(context: context, text: VGStrings.GhostMode.Profile.peekHidden(name: name))
                        }
                    case .failed:
                        vgGhostToast(context: context, text: VGStrings.GhostMode.Action.failed)
                    }
                })
            })))
        }
        return items
    }
}
