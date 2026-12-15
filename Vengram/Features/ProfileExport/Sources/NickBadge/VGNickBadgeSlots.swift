import Foundation
import UIKit
import ObjectiveC
import AsyncDisplayKit
import Display
import SwiftSignalKit
import Postbox
import TelegramCore
import TelegramPresentationData
import AccountContext
import ComponentFlow
import ChatListUI
import UndoUI
import LocalizedPeerData
import VGCore
import VGHooks
import VGNickBadgeSlot

// Where the badge is drawn. Every place reads the same in-memory table through one provider:
//   - chat header, contacts, peer lists — `VGNickBadgeSlot` lines in those files;
//   - chat list rows — `VGChatListHooks.rowDidLayout`;
//   - profile header — `VGPeerInfoHooks.headerDidLayout`;
//   - the author line of a bubble — `VGMessageDecorationHooks.authorBadge`.
// A tap shows the bulletin "<name> supports GCONNECT development" with "More".

enum VGNickBadgeSlots {
    /// Line heights of the places (points): a badge is a little smaller than the name's capitals.
    static let chatListHeight: CGFloat = 16.0
    static let bubbleHeight: CGFloat = 15.0
    static let bulletinHeight: CGFloat = 32.0

    static func register() {
        VGNickBadgeSlot.provider.register({ request in
            guard VGNickBadgeSettings.isEnabled.value, let badge = VGNickBadgeService.shared.badge(for: request.peerId) else {
                return nil
            }
            let context = request.context
            let peerId = request.peerId
            return VGNickBadgeContent(image: VGNickBadgeArt.image(for: badge, height: request.height), tap: { _ in
                vgPresentNickBadgeBulletin(context: context, peerId: peerId)
            })
        })

        VGChatListHooks.rowDidLayout.register({ layout in
            VGNickBadgeSlots.layoutChatListRow(layout)
        })
        // The row's title leaves room for the badge, so a long name is cut before it.
        VGChatListHooks.titleAccessoryWidth.register({ row in
            guard let peerId = VGNickBadgeSlots.chatListBadgePeerId(row.peer, context: row.context) else {
                return 0.0
            }
            return VGNickBadgeSlot.reservedWidth(peerId: peerId, context: row.context, height: VGNickBadgeSlots.chatListHeight)
        })

        VGPeerInfoHooks.headerDidLayout.register({ header in
            VGNickBadgeSlots.layoutProfileHeader(header)
        })
        // The centered name leaves room for the badge, so the name with the badge stays centered.
        VGPeerInfoHooks.titleTrailingInset.register({ request in
            guard case .user = request.peer else {
                return 0.0
            }
            return VGNickBadgeSlot.reservedWidth(peerId: request.peer.id, context: request.context, height: VGNickBadgeSlots.profileHeight(titleHeight: request.titleHeight))
        })

        VGMessageDecorationHooks.authorBadge.register({ message, context in
            guard VGNickBadgeSettings.isEnabled.value, let author = message.author, author.id.namespace == Namespaces.Peer.CloudUser else {
                return nil
            }
            guard let badge = VGNickBadgeService.shared.badge(for: author.id) else {
                return nil
            }
            let image = VGNickBadgeArt.image(for: badge, height: VGNickBadgeSlots.bubbleHeight)
            let peerId = author.id
            return VGMessageAuthorBadge(image: image, size: image.size, tap: {
                vgPresentNickBadgeBulletin(context: context, peerId: peerId)
            })
        })

        VGLifecycleHooks.applicationDidBecomeActive.register({
            VGNickBadgeService.shared.applicationDidBecomeActive()
        })
        VGLifecycleHooks.applicationWillResignActive.register({
            VGNickBadgeService.shared.applicationWillResignActive()
        })
    }

    // MARK: - Chat list

    private static var chatListBadgeKey: UInt8 = 0

    /// Whose badge a chat list row shows: the user of a private or secret chat. Not on Saved
    /// Messages: that row is titled after the chat, not after a person.
    static func chatListBadgePeerId(_ peer: EnginePeer?, context: AccountContext) -> EnginePeer.Id? {
        switch peer {
        case let .user(user)?:
            return user.id == context.account.peerId ? nil : user.id
        case let .secretChat(secretChat)?:
            return secretChat.regularPeerId
        default:
            return nil
        }
    }

    /// After the title and the icons that follow it (emoji status, verification, muted, hidden), in
    /// the title's own container. The row reserves room for it (`titleAccessoryWidth`); a badge that
    /// arrives after the row was laid out and does not fit before the date hides instead of
    /// covering it, until the row is laid out again.
    private static func layoutChatListRow(_ layout: VGChatListRowLayout) {
        guard let node = layout.node as? ChatListItemNode else {
            return
        }
        var badgeView = objc_getAssociatedObject(node, &VGNickBadgeSlots.chatListBadgeKey) as? VGNickBadgeView
        let titleNode = node.titleNode
        let peerId = VGNickBadgeSlots.chatListBadgePeerId(layout.peer, context: layout.context)
        guard let container = titleNode.supernode?.view, peerId != nil || badgeView != nil else {
            return
        }
        let titleFrame = titleNode.frame
        var originX = titleFrame.maxX
        var limitX = container.bounds.width
        for sublayer in container.layer.sublayers ?? [] {
            if sublayer === titleNode.layer || sublayer === badgeView?.layer || sublayer.isHidden || sublayer.opacity <= 0.0 {
                continue
            }
            let frame = sublayer.frame
            if frame.minX < titleFrame.maxX - 1.0 || frame.midY < titleFrame.minY || frame.midY > titleFrame.maxY {
                continue
            }
            if sublayer.asyncdisplaykit_node is TextNode {
                // The date (or a label) on the same line: the badge must end before it.
                limitX = min(limitX, frame.minX)
                continue
            }
            let isTitleIcon = sublayer.delegate is ComponentHostView<Empty> || sublayer.asyncdisplaykit_node is ASImageNode || sublayer.delegate is UIImageView
            if isTitleIcon && frame.minX <= titleFrame.maxX + 96.0 && frame.height <= titleFrame.height + 12.0 {
                originX = max(originX, frame.maxX)
            }
        }
        // The limit stays with the view: a badge drawn later (the table read after this layout,
        // `refreshVisibleSlots`) hides instead of covering the date too.
        VGNickBadgeSlot.update(&badgeView, peerId: peerId, context: layout.context, container: container, originX: originX, centerY: titleFrame.midY, height: VGNickBadgeSlots.chatListHeight, maxX: limitX - 4.0)
        objc_setAssociatedObject(node, &VGNickBadgeSlots.chatListBadgeKey, badgeView, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
    }

    // MARK: - Profile header

    private static var headerBadgeKey: UInt8 = 0

    /// Badge height in the profile header for a name line of `titleHeight`.
    static func profileHeight(titleHeight: CGFloat) -> CGFloat {
        return max(14.0, floor(titleHeight * 0.72))
    }

    /// The header draws the name twice (the regular and the expanded state, `titleStateViews`); each
    /// state's view carries the name's icons (emoji status, premium / verification). The badge goes
    /// after them in both, so it scales and fades with the name; the header keeps the regular name
    /// centered with the badge (`titleTrailingInset`).
    private static func layoutProfileHeader(_ header: VGPeerInfoHeader) {
        var peerId: EnginePeer.Id?
        if let peer = header.peer, case .user = peer {
            peerId = peer.id
        }
        for titleView in header.titleStateViews {
            var badgeView = objc_getAssociatedObject(titleView, &VGNickBadgeSlots.headerBadgeKey) as? VGNickBadgeView
            if peerId == nil && badgeView == nil {
                continue
            }
            var originX = titleView.bounds.width
            for subview in titleView.subviews where subview is ComponentHostView<Empty> {
                if subview.isHidden || subview.alpha <= 0.0 || subview.frame.width <= 0.0 || subview.frame.maxX <= 0.0 {
                    continue
                }
                originX = max(originX, subview.frame.maxX)
            }
            let height = VGNickBadgeSlots.profileHeight(titleHeight: titleView.bounds.height)
            VGNickBadgeSlot.update(&badgeView, peerId: peerId, context: header.context, container: titleView, originX: originX, centerY: titleView.bounds.midY, height: height)
            objc_setAssociatedObject(titleView, &VGNickBadgeSlots.headerBadgeKey, badgeView, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        }
    }
}

// MARK: - Bulletin

/// What a tap on a badge says. The owner's own line wins; `{name}` in it is the wearer's name.
func vgNickBadgeCaption(badge: VGNickBadge, name: String) -> String {
    let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
    let resolvedName = trimmed.isEmpty ? VGStrings.NickBadge.Bulletin.someone : trimmed
    if let text = badge.text {
        return text.replacingOccurrences(of: "{name}", with: resolvedName)
    }
    switch badge.kind {
    case .team:
        return VGStrings.NickBadge.Bulletin.team(name: resolvedName)
    case .supporter, .custom:
        return VGStrings.NickBadge.Bulletin.supporter(name: resolvedName)
    }
}

/// The bulletin parses markdown; names and the owner's line are user text and must stay plain. A
/// word joiner between markup characters keeps them from forming `**`, `__` or `](`.
func vgNickBadgePlainMarkdown(_ text: String) -> String {
    let markup: Set<Character> = ["*", "_", "[", "]", "(", ")", "`", "~", "|"]
    var result = ""
    result.reserveCapacity(text.count)
    var previousWasMarkup = false
    for character in text {
        let isMarkup = markup.contains(character)
        if isMarkup && previousWasMarkup {
            result.append("\u{2060}")
        }
        result.append(character)
        previousWasMarkup = isMarkup
    }
    return result
}

func vgPresentNickBadgeBulletin(context: AccountContext, peerId: EnginePeer.Id) {
    guard let badge = VGNickBadgeService.shared.badge(for: peerId) else {
        return
    }
    let _ = (context.engine.data.get(TelegramEngine.EngineData.Item.Peer.Peer(id: peerId))
    |> deliverOnMainQueue).start(next: { peer in
        guard let (_, topController) = vgProfileExportTopController(context: context) else {
            return
        }
        let presentationData = context.sharedContext.currentPresentationData.with { $0 }
        let name = peer?.displayTitle(strings: presentationData.strings, displayOrder: presentationData.nameDisplayOrder) ?? ""
        let text = vgNickBadgePlainMarkdown(vgNickBadgeCaption(badge: badge, name: name))
        let image = VGNickBadgeArt.image(for: badge, height: VGNickBadgeSlots.bulletinHeight)
        topController.present(UndoOverlayController(
            presentationData: presentationData,
            content: .image(image: image, title: nil, text: text, round: false, undoText: nil),
            elevatedLayout: false,
            action: { _ in
                return true
            }
        ), in: .current)
    })
}
