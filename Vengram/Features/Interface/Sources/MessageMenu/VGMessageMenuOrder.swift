import Foundation
import UIKit
import Display
import SwiftSignalKit
import Postbox
import TelegramCore
import TelegramPresentationData
import AccountContext
import ContextUI
import VGCore
import VGHooks
import VGSettingsUI
import VGFeaturesShared

/// «Пункты меню» of the message menu (OWN1108-B item 12): every item of the long-press menu of a message
/// — Telegram's and Vengram's — in a list ordered by its grip ≡, with show / hide for the ones that can
/// be hidden. The screen lives here because this zone owns the reorderable list; the hiding itself stays
/// VGMessages' filter (`VGMessageMenuCustomization`), this file only orders.
///
/// Items are told apart by stable ids («tg.reply», «gg.saveToCloud»…), never by stored text: a menu item
/// carries no id, so its id is found by the text it is built with, in the current language, at the moment
/// the menu is built. An item no id is known for (Telegram's rare ones, counters like «История (3)») keeps
/// its own relative order next to the ordered block.
struct VGMessageMenuCatalogItem {
    let id: String
    /// The row's title on the screen.
    let title: (PresentationStrings) -> String
    /// Every text the item can have in a menu of these messages.
    let texts: (PresentationStrings, [Message]) -> [String]
    /// The switch that hides the item (with «Своё меню сообщения» on); nil = it can only be moved.
    let visibility: VGSetting<Bool>?

    init(id: String, title: @escaping (PresentationStrings) -> String, texts: ((PresentationStrings, [Message]) -> [String])? = nil, visibility: VGSetting<Bool>? = nil) {
        self.id = id
        self.title = title
        if let texts {
            self.texts = texts
        } else {
            self.texts = { strings, _ in
                return [title(strings)]
            }
        }
        self.visibility = visibility
    }
}

enum VGMessageMenuOrder {
    /// Telegram's order, Vengram's items where they appear by default (top ones first, bottom ones last).
    static let catalog: [VGMessageMenuCatalogItem] = [
        VGMessageMenuCatalogItem(id: "gg.read", title: { _ in VGStrings.GhostMode.Action.read }),
        VGMessageMenuCatalogItem(id: "gg.markOpened", title: { _ in VGStrings.Restrictions.KeptMedia.markOpened }),
        VGMessageMenuCatalogItem(id: "tg.reply", title: { _ in VGStrings.MessageMenu.Menu.reply }, texts: { strings, _ in
            return [strings.Conversation_ContextMenuReply]
        }, visibility: VGMessagesSettings.menuShowReply),
        VGMessageMenuCatalogItem(id: "tg.copy", title: { $0.Conversation_ContextMenuCopy }),
        VGMessageMenuCatalogItem(id: "tg.translate", title: { $0.Conversation_ContextMenuTranslate }),
        VGMessageMenuCatalogItem(id: "tg.speak", title: { $0.Conversation_ContextMenuSpeak }),
        VGMessageMenuCatalogItem(id: "tg.saveMedia", title: { _ in VGStrings.MessageMenu.Menu.saveMedia }, texts: { strings, _ in
            return [strings.Gallery_SaveImage, strings.Gallery_SaveVideo]
        }, visibility: VGMessagesSettings.menuShowSaveMedia),
        VGMessageMenuCatalogItem(id: "tg.saveToFiles", title: { $0.Conversation_SaveToFiles }),
        VGMessageMenuCatalogItem(id: "tg.replies", title: { _ in VGStrings.MessageMenu.Menu.replies }, texts: { strings, messages in
            var result = [strings.Conversation_ContextViewThread]
            for message in messages {
                for attribute in message.attributes {
                    if let attribute = attribute as? ReplyThreadMessageAttribute, attribute.count > 0 {
                        result.append(strings.Conversation_ContextViewReplies(attribute.count))
                    }
                }
            }
            return result
        }, visibility: VGMessagesSettings.menuShowReplies),
        VGMessageMenuCatalogItem(id: "tg.edit", title: { $0.Conversation_MessageDialogEdit }),
        VGMessageMenuCatalogItem(id: "tg.pin", title: { _ in VGStrings.MessageMenu.Menu.pin }, texts: { strings, _ in
            return [strings.Conversation_Pin, strings.Conversation_Unpin]
        }, visibility: VGMessagesSettings.menuShowPin),
        VGMessageMenuCatalogItem(id: "tg.copyLink", title: { $0.Conversation_ContextMenuCopyLink }),
        VGMessageMenuCatalogItem(id: "tg.saveGif", title: { $0.Conversation_SaveGif }),
        VGMessageMenuCatalogItem(id: "tg.forward", title: { $0.Conversation_ContextMenuForward }),
        VGMessageMenuCatalogItem(id: "tg.report", title: { _ in VGStrings.MessageMenu.Menu.report }, texts: { strings, _ in
            return [strings.Conversation_ContextMenuReport]
        }, visibility: VGMessagesSettings.menuShowReport),
        VGMessageMenuCatalogItem(id: "tg.stats", title: { $0.Conversation_ContextViewStats }),
        VGMessageMenuCatalogItem(id: "tg.delete", title: { $0.Conversation_ContextMenuDelete }),
        VGMessageMenuCatalogItem(id: "tg.select", title: { $0.Conversation_ContextMenuSelect }, texts: { strings, messages in
            return [strings.Conversation_ContextMenuSelect, strings.Conversation_ContextMenuSelectAll(Int32(messages.count))]
        }),
        VGMessageMenuCatalogItem(id: "gg.localEdit", title: { _ in VGStrings.AntiDelete.MessageMenu.localEdit }, texts: { _, _ in
            return [VGStrings.AntiDelete.MessageMenu.localEdit, VGStrings.AntiDelete.MessageMenu.resetLocalEdit]
        }),
        VGMessageMenuCatalogItem(id: "gg.bookmark", title: { _ in VGStrings.Bookmarks.MessageMenu.add }, texts: { _, _ in
            return [VGStrings.Bookmarks.MessageMenu.add, VGStrings.Bookmarks.MessageMenu.remove]
        }),
        VGMessageMenuCatalogItem(id: "gg.deleteForMe", title: { _ in VGStrings.AntiDelete.MessageMenu.deleteForMe }),
        VGMessageMenuCatalogItem(id: "gg.saveToCloud", title: { _ in VGStrings.MessageMenu.Menu.saveToCloud }, visibility: VGMessagesSettings.menuSaveToCloud),
        VGMessageMenuCatalogItem(id: "gg.forwardWithoutAuthor", title: { _ in VGStrings.MessageMenu.Menu.forwardWithoutAuthor }, visibility: VGMessagesSettings.menuForwardWithoutAuthor),
        VGMessageMenuCatalogItem(id: "gg.restrict", title: { _ in VGStrings.MessageMenu.Menu.restrict }, visibility: VGMessagesSettings.menuShowRestrict)
    ]

    static func item(_ id: String) -> VGMessageMenuCatalogItem? {
        return VGMessageMenuOrder.catalog.first(where: { $0.id == id })
    }

    /// The stored order with the ids it does not know yet (new items of a later version) where the
    /// catalog has them: after the known item that precedes them there.
    static func effectiveOrder(_ stored: [String]) -> [String] {
        let known = Set(VGMessageMenuOrder.catalog.map { $0.id })
        var result: [String] = []
        for id in stored where known.contains(id) && !result.contains(id) {
            result.append(id)
        }
        var previous: String?
        for item in VGMessageMenuOrder.catalog {
            if !result.contains(item.id) {
                if let previous, let index = result.firstIndex(of: previous) {
                    result.insert(item.id, at: index + 1)
                } else {
                    result.insert(item.id, at: 0)
                }
            }
            previous = item.id
        }
        return result
    }

    static func register() {
        // After the hiding (VGMessages, order 300) and every feature's items.
        VGMessageMenuHooks.filter.register({ items, context in
            return VGMessageMenuOrder.apply(items, context: context)
        }, order: 400)

        VGMenuRegistry.register(VGMenuRow(id: "messageMenu.items", section: VGMenuSectionID.main(of: .messagesMenuGestures), order: 150, title: { VGStrings.MessageMenu.Menu.items }, subtitle: { VGStrings.MessageMenu.Menu.itemsInfo }, kind: .action({ menu in
            menu.push(VGMessageMenuOrder.makeScreen(context: menu.context))
        }), isVisible: { _ in VGMessagesSettings.customMessageMenu.value }, label: { _ in
            return VGMessageMenuOrder.isChanged ? VGStrings.Interface.Menu.changedLabel : nil
        }))
    }

    static var isChanged: Bool {
        if !VGMessagesSettings.menuOrder.isDefault {
            return true
        }
        return VGMessageMenuOrder.catalog.contains(where: { item in
            return !(item.visibility?.isDefault ?? true)
        })
    }

    // MARK: The menu

    /// The menu with its known items in the user's order, as one block where the first of them stood:
    /// what comes before it (Telegram's read-receipt header, an item no id is known for) stays before it,
    /// unknown items after it follow the block in their own order, past one separator. No stored order or
    /// the custom menu off = the menu as it is.
    static func apply(_ items: [ContextMenuItem], context: VGMessageMenuContext) -> [ContextMenuItem] {
        guard VGMessagesSettings.customMessageMenu.value else {
            return items
        }
        let stored = VGMessagesSettings.menuOrder.value
        if stored.isEmpty {
            return items
        }
        var rank: [String: Int] = [:]
        for (index, id) in VGMessageMenuOrder.effectiveOrder(stored).enumerated() {
            rank[id] = index
        }
        let strings = context.presentationData.strings
        var idByText: [String: String] = [:]
        for item in VGMessageMenuOrder.catalog {
            for text in item.texts(strings, context.messages) where idByText[text] == nil {
                idByText[text] = item.id
            }
        }
        var ids: [String?] = []
        for item in items {
            guard case let .action(action) = item else {
                ids.append(nil)
                continue
            }
            // Vengram's own items carry their id; Telegram's are known by their text.
            if let ownId = action.id?.base as? String, rank[ownId] != nil {
                ids.append(ownId)
            } else {
                ids.append(idByText[action.text])
            }
        }
        let slots = ids.indices.filter { ids[$0] != nil }
        guard slots.count >= 2, let firstSlot = slots.first else {
            return items
        }
        let ordered = slots.sorted(by: { lhs, rhs in
            let lhsRank = rank[ids[lhs] ?? ""] ?? Int.max
            let rhsRank = rank[ids[rhs] ?? ""] ?? Int.max
            if lhsRank != rhsRank {
                return lhsRank < rhsRank
            }
            return lhs < rhs
        })
        var assembled: [ContextMenuItem] = Array(items[..<firstSlot])
        assembled.append(contentsOf: ordered.map { items[$0] })
        assembled.append(.separator)
        for index in items.indices where index > firstSlot && ids[index] == nil {
            assembled.append(items[index])
        }
        var result: [ContextMenuItem] = []
        for item in assembled {
            if case .separator = item {
                if result.isEmpty {
                    continue
                }
                if case .separator? = result.last {
                    continue
                }
            }
            result.append(item)
        }
        while case .separator? = result.last {
            result.removeLast()
        }
        return result
    }

    // MARK: The screen

    static func makeScreen(context: AccountContext) -> ViewController {
        weak var controllerRef: ViewController?
        let actions = VGListActions(select: { id in
            if id == "reset" {
                vgConfirmDestructive(context: context, from: controllerRef, title: VGStrings.Interface.Common.resetTitle, text: VGStrings.MessageMenu.Items.resetText, confirm: VGStrings.Interface.Common.reset, action: {
                    VGMessagesSettings.menuOrder.reset()
                    for item in VGMessageMenuOrder.catalog {
                        item.visibility?.reset()
                    }
                })
                return
            }
            guard let item = VGMessageMenuOrder.item(id), let visibility = item.visibility else {
                return
            }
            let strings = context.sharedContext.currentPresentationData.with { $0 }.strings
            let isShown = visibility.value
            var buttons: [(title: String, isDestructive: Bool, action: () -> Void)] = []
            buttons.append((isShown ? VGStrings.Interface.Common.hide : VGStrings.Interface.Common.show, isShown, {
                visibility.set(!isShown)
            }))
            vgPresentActionSheet(context: context, from: controllerRef, title: item.title(strings), buttons: buttons)
        }, reorder: { ids in
            VGMessagesSettings.menuOrder.set(ids)
        })
        let controller = vgMakeInterfaceList(context: context, title: { VGStrings.MessageMenu.Menu.items }, sections: { presentationData in
            var rows: [VGListRow] = [.header(VGStrings.MessageMenu.Items.header)]
            for id in VGMessageMenuOrder.effectiveOrder(VGMessagesSettings.menuOrder.value) {
                guard let item = VGMessageMenuOrder.item(id) else {
                    continue
                }
                let isHidden = item.visibility.map { !$0.value } ?? false
                rows.append(.reorderable(id: id, title: item.title(presentationData.strings), label: isHidden ? VGStrings.Interface.Common.hiddenLabel : ""))
            }
            rows.append(.footer(VGStrings.MessageMenu.Items.footer))
            var sections = [VGListSection(rows)]
            if VGMessageMenuOrder.isChanged {
                sections.append(VGListSection([.action(id: "reset", title: VGStrings.Interface.Common.reset, isDestructive: true)]))
            }
            return sections
        }, actions: actions)
        controllerRef = controller
        return controller
    }
}
