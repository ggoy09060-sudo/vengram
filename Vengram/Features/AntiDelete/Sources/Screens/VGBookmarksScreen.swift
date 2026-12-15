import Foundation
import UIKit
import Display
import SwiftSignalKit
import Postbox
import TelegramCore
import TelegramPresentationData
import TelegramStringFormatting
import AccountContext
import LocalizedPeerData
import VGCore
import VGFeaturesShared

/// «Все закладки» (or the bookmarks of one chat): newest first, a tap opens the message, a swipe
/// removes the bookmark. Bookmarks belong to the account (its own Postbox).
func vgMakeBookmarksController(context: AccountContext, peerId: PeerId?) -> ViewController {
    let postbox = context.account.postbox
    weak var weakController: ViewController?

    let _ = VGAntiDeleteOperations.reconcileBookmarks(postbox: postbox, accountId: context.account.id).start()

    let data = VGAntiDeleteIndexStore.bookmarksSignal(postbox: postbox)
    |> mapToSignal { list -> Signal<([VGBookmarkEntry], [EnginePeer.Id: EnginePeer]), NoError> in
        var entries = list.entries
        if let peerId {
            entries = entries.filter { $0.message.peer == peerId.vgKey }
        }
        let ids = Array(Set(entries.map { PeerId(vgKey: $0.message.peer) }))
        return context.engine.data.get(EngineDataMap(ids.map(TelegramEngine.EngineData.Item.Peer.Peer.init)))
        |> map { result -> ([VGBookmarkEntry], [EnginePeer.Id: EnginePeer]) in
            var peers: [EnginePeer.Id: EnginePeer] = [:]
            for (id, peer) in result {
                if let peer {
                    peers[id] = peer
                }
            }
            return (entries, peers)
        }
    }

    let model = combineLatest(queue: .mainQueue(), context.sharedContext.presentationData, data)
    |> map { presentationData, data -> VGADScreenModel in
        let (entries, peers) = data
        var title = VGStrings.Bookmarks.All.title
        if let peerId, let peer = peers[peerId] {
            title = peer.displayTitle(strings: presentationData.strings, displayOrder: presentationData.nameDisplayOrder)
        }
        var model = VGADScreenModel(title: .text(title), sections: [])
        if entries.isEmpty {
            model.sections.append(VGADSection(id: "empty", rows: [VGADRow(id: "empty", kind: .footer(VGStrings.Bookmarks.All.empty))]))
            return model
        }
        var rows: [VGADRow] = []
        for entry in entries {
            let messageId = MessageId(vgKey: entry.message)
            guard let peer = peers[messageId.peerId] else {
                continue
            }
            let rowId = "bookmark.\(entry.message.stringValue)"
            let date = stringForMediumDate(timestamp: entry.messageDate, strings: presentationData.strings, dateTimeFormat: presentationData.dateTimeFormat)
            rows.append(VGADRow(id: rowId, kind: .peer(peer: peer, text: entry.title, label: date, removeTitle: VGStrings.Bookmarks.All.remove)))
            let threadId = entry.threadId
            model.tap[rowId] = {
                if let navigationController = weakController?.navigationController as? NavigationController {
                    vgOpenMessage(context: context, navigationController: navigationController, messageId: messageId, threadId: threadId)
                }
            }
            model.remove[rowId] = {
                VGAntiDeleteMessageMenu.setBookmark(context: context, messageId: messageId, title: nil)
            }
        }
        rows.append(VGADRow(id: "footer", kind: .footer(VGStrings.Bookmarks.All.footer)))
        model.sections.append(VGADSection(id: "bookmarks", rows: rows))
        return model
    }

    let controller = vgMakeADListController(context: context, model: model)
    weakController = controller
    return controller
}
