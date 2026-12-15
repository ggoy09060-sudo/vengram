import Foundation
import UIKit
import QuickLook
import Display
import SwiftSignalKit
import Postbox
import TelegramCore
import TelegramPresentationData
import TelegramStringFormatting
import AccountContext
import VGCore
import VGHooks
import VGSettingsUI
import VGFeaturesShared

/// A story its author deleted, kept on this device until it would have expired anyway.
struct VGDeletedStory: Codable, Equatable, VGSettingValue {
    var peerId: Int64
    var storyId: Int32
    var date: Int32
    var expires: Int32
    var text: String
    var isVideo: Bool
    var fileName: String
}

/// «Удалённые истории» (after TGExtra): when the author deletes a story, the copy Telegram already
/// downloaded (seen or preloaded) is moved into a local archive and stays there until the story's
/// original expiry. Stories never downloaded cannot be kept. Off by default.
enum VGDeletedStories {
    static let enabled = VGSetting<Bool>("antiDelete.stories", default: false)
    static let entries = VGAccountSetting<[VGDeletedStory]>("antiDelete.stories.entries", default: [], flags: [.noExport])
    static let tab = VGMenuTabID("antiDelete.stories")

    private static let queue = Queue(name: "org.vengram.deletedStories")
    private static var mediaBoxes: [VGAccountID: MediaBox] = [:]
    private static let lock = NSLock()

    static func register() {
        let _ = VGDeletedStories.enabled
        let _ = VGDeletedStories.entries
        VGLifecycleHooks.rootControllersDidLoad.register({ context, _ in
            VGDeletedStories.lock.lock()
            VGDeletedStories.mediaBoxes[context.account.id.gg] = context.account.postbox.mediaBox
            VGDeletedStories.lock.unlock()
            VGDeletedStories.prune(account: context.account.id.gg)
        })
        VGStoryDeletionHooks.storyDeleted.register({ peerId, item in
            guard VGDeletedStories.enabled.value, item.expirationTimestamp > Int32(Date().timeIntervalSince1970) else {
                return
            }
            var resource: MediaResource?
            var isVideo = false
            if let image = item.media as? TelegramMediaImage {
                resource = largestImageRepresentation(image.representations)?.resource
            } else if let file = item.media as? TelegramMediaFile, file.isVideo {
                resource = file.resource
                isVideo = true
            }
            guard let resource else {
                return
            }
            let story = VGDeletedStory(peerId: peerId.toInt64(), storyId: item.id, date: item.timestamp, expires: item.expirationTimestamp, text: item.text, isVideo: isVideo, fileName: "")
            VGDeletedStories.queue.async {
                VGDeletedStories.archive(story, resource: resource)
            }
        })

        VGMenuRegistry.register(VGMenuRow(id: "antiDelete.stories", section: .main(of: .messagesAntiDelete), order: 700, title: { VGStrings.AntiDelete.Stories.toggle }, subtitle: { VGStrings.AntiDelete.Stories.toggleInfo }, kind: .toggle(.global(VGDeletedStories.enabled)), searchKeywords: { [VGStrings.AntiDelete.Stories.keywords] }))
        VGMenuRegistry.register(tab: VGMenuTabDescriptor(id: VGDeletedStories.tab, parent: .tab(.messagesAntiDelete), title: { VGStrings.AntiDelete.Stories.title }, makeScreen: { menuContext in
            return vgMakeDeletedStoriesController(context: menuContext.context)
        }))
        VGMenuRegistry.register(VGMenuRow(id: "antiDelete.storiesOpen", section: .main(of: .messagesAntiDelete), order: 710, title: { VGStrings.AntiDelete.Stories.title }, kind: .tab(VGDeletedStories.tab), isVisible: { _ in VGDeletedStories.enabled.value }, label: { context in
            let count = VGDeletedStories.entries.value(for: context.accountID).count
            return count == 0 ? "" : "\(count)"
        }))
    }

    static func directory(account: VGAccountID) -> URL? {
        guard let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else {
            return nil
        }
        let url = documents.appendingPathComponent("vengram-deleted-stories", isDirectory: true).appendingPathComponent(account.stringValue, isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    /// Finds the downloaded copy in whichever account's media box has it and copies it out.
    private static func archive(_ story: VGDeletedStory, resource: MediaResource) {
        VGDeletedStories.lock.lock()
        let accounts = VGDeletedStories.mediaBoxes
        VGDeletedStories.lock.unlock()
        for (account, mediaBox) in accounts {
            guard let path = mediaBox.completedResourcePath(resource), let directory = VGDeletedStories.directory(account: account) else {
                continue
            }
            var stored = story
            stored.fileName = "\(story.peerId)_\(story.storyId).\(story.isVideo ? "mp4" : "jpg")"
            let target = directory.appendingPathComponent(stored.fileName)
            try? FileManager.default.removeItem(at: target)
            guard (try? FileManager.default.copyItem(atPath: path, toPath: target.path)) != nil else {
                continue
            }
            Queue.mainQueue().async {
                var list = VGDeletedStories.entries.value(for: account).filter { !($0.peerId == stored.peerId && $0.storyId == stored.storyId) }
                list.append(stored)
                VGDeletedStories.entries.set(list, for: account)
            }
            return
        }
    }

    /// Drops the stories past their original expiry, with their files.
    static func prune(account: VGAccountID) {
        let now = Int32(Date().timeIntervalSince1970)
        let list = VGDeletedStories.entries.value(for: account)
        let kept = list.filter { $0.expires > now }
        if kept.count == list.count {
            return
        }
        if let directory = VGDeletedStories.directory(account: account) {
            for story in list where story.expires <= now {
                try? FileManager.default.removeItem(at: directory.appendingPathComponent(story.fileName))
            }
        }
        VGDeletedStories.entries.set(kept, for: account)
    }

    static func remove(_ story: VGDeletedStory, account: VGAccountID) {
        if let directory = VGDeletedStories.directory(account: account) {
            try? FileManager.default.removeItem(at: directory.appendingPathComponent(story.fileName))
        }
        VGDeletedStories.entries.set(VGDeletedStories.entries.value(for: account).filter { !($0.peerId == story.peerId && $0.storyId == story.storyId) }, for: account)
    }
}

/// Shows one archived file with QuickLook (a photo or a video).
private final class VGDeletedStoryPreviewSource: NSObject, QLPreviewControllerDataSource {
    let url: URL

    init(url: URL) {
        self.url = url
    }

    func numberOfPreviewItems(in controller: QLPreviewController) -> Int {
        return 1
    }

    func previewController(_ controller: QLPreviewController, previewItemAt index: Int) -> QLPreviewItem {
        return self.url as NSURL
    }
}

private var vgDeletedStoryPreviewSource: VGDeletedStoryPreviewSource?

func vgMakeDeletedStoriesController(context: AccountContext) -> ViewController {
    let account = context.account.id.gg
    VGDeletedStories.prune(account: account)

    let data = VGDeletedStories.entries.signal(for: account)
    |> mapToSignal { list -> Signal<([VGDeletedStory], [EnginePeer.Id: EnginePeer]), NoError> in
        let ids = Array(Set(list.map { PeerId($0.peerId) }))
        return context.engine.data.get(EngineDataMap(ids.map(TelegramEngine.EngineData.Item.Peer.Peer.init)))
        |> map { result -> ([VGDeletedStory], [EnginePeer.Id: EnginePeer]) in
            var peers: [EnginePeer.Id: EnginePeer] = [:]
            for (id, peer) in result {
                if let peer {
                    peers[id] = peer
                }
            }
            return (list, peers)
        }
    }

    let model = combineLatest(queue: .mainQueue(), context.sharedContext.presentationData, data)
    |> map { presentationData, data -> VGADScreenModel in
        let (list, peers) = data
        var model = VGADScreenModel(title: .text(VGStrings.AntiDelete.Stories.title), sections: [])
        if list.isEmpty {
            model.sections.append(VGADSection(id: "empty", rows: [VGADRow(id: "empty", kind: .footer(VGStrings.AntiDelete.Stories.empty))]))
            return model
        }
        var rows: [VGADRow] = []
        for story in list.sorted(by: { $0.date > $1.date }) {
            guard let peer = peers[PeerId(story.peerId)] else {
                continue
            }
            let rowId = "story.\(story.peerId).\(story.storyId)"
            let kind = story.isVideo ? VGStrings.AntiDelete.Stories.video : VGStrings.AntiDelete.Stories.photo
            let text = story.text.isEmpty ? kind : kind + " · " + story.text
            let date = stringForMediumDate(timestamp: story.date, strings: presentationData.strings, dateTimeFormat: presentationData.dateTimeFormat)
            rows.append(VGADRow(id: rowId, kind: .peer(peer: peer, text: text, label: date, removeTitle: presentationData.strings.Common_Delete)))
            model.tap[rowId] = {
                guard let directory = VGDeletedStories.directory(account: account) else {
                    return
                }
                let source = VGDeletedStoryPreviewSource(url: directory.appendingPathComponent(story.fileName))
                vgDeletedStoryPreviewSource = source
                let preview = QLPreviewController()
                preview.dataSource = source
                context.sharedContext.mainWindow?.presentNative(preview)
            }
            model.remove[rowId] = {
                VGDeletedStories.remove(story, account: account)
            }
        }
        rows.append(VGADRow(id: "footer", kind: .footer(VGStrings.AntiDelete.Stories.footer)))
        model.sections.append(VGADSection(id: "stories", rows: rows))
        return model
    }
    return vgMakeADListController(context: context, model: model)
}
