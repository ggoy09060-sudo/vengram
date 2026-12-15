import Foundation
import UIKit
import Display
import SwiftSignalKit
import Postbox
import TelegramCore
import TelegramPresentationData
import AccountContext
import ContextUI
import UndoUI
import AppBundle
import VGCore
import VGHooks
import VGSettingsUI

/// «Отправить звук как голосовое» (after TGExtra's video → voice): the audio track of a video, a round
/// video or a music file is sent to the same chat as a voice message, encoded the way Telegram's own
/// recorder encodes voice (Ogg Opus 48 kHz mono, with a waveform). Up to 10 minutes.
enum VGVideoToVoice {
    static let enabled = VGSetting<Bool>("voice.videoToVoice", default: true)
    private static let maxSeconds: Double = 600.0

    static func register() {
        let _ = VGVideoToVoice.enabled
        VGMessageMenuHooks.items.register({ menu in
            guard VGVideoToVoice.enabled.value, menu.messages.count == 1, let message = menu.messages.first, let file = VGVideoToVoice.sourceFile(in: message), let peerId = menu.chatLocation.peerId else {
                return []
            }
            let context = menu.context
            let threadId = menu.chatLocation.threadId
            return [VGMessageMenuEntry(position: .bottom, item: .action(ContextMenuActionItem(text: VGStrings.Voice.VideoToVoice.action, icon: { theme in
                return generateTintedImage(image: UIImage(bundleImageName: "Chat/Input/Text/IconMicrophone"), color: theme.contextMenu.primaryColor)
            }, action: { _, f in
                f(.default)
                VGVideoToVoice.send(context: context, message: message, file: file, peerId: peerId, threadId: threadId)
            })))]
        })
        VGMenuRegistry.register(VGMenuRow(id: "voice.videoToVoice", section: VGVoiceMenu.morphSection, order: 950, title: { VGStrings.Voice.VideoToVoice.toggle }, subtitle: { VGStrings.Voice.VideoToVoice.toggleInfo }, kind: .toggle(.global(VGVideoToVoice.enabled)), searchKeywords: { [VGStrings.Voice.VideoToVoice.keywords] }))
    }

    /// A video (also a round one) or a music file; never a voice message, a sticker or a GIF.
    private static func sourceFile(in message: Message) -> TelegramMediaFile? {
        for media in message.media {
            guard let file = media as? TelegramMediaFile else {
                continue
            }
            if file.isVoice || file.isSticker || file.isAnimated || file.isAnimatedSticker {
                return nil
            }
            if file.isVideo || file.isInstantVideo || file.isMusic {
                return file
            }
        }
        return nil
    }

    private static func toast(context: AccountContext, text: String) {
        let presentationData = context.sharedContext.currentPresentationData.with { $0 }
        context.sharedContext.mainWindow?.present(UndoOverlayController(presentationData: presentationData, content: .info(title: nil, text: text, timeout: nil, customUndoText: nil), elevatedLayout: false, action: { _ in return false }), on: .root)
    }

    private static func send(context: AccountContext, message: Message, file: TelegramMediaFile, peerId: EnginePeer.Id, threadId: Int64?) {
        VGVideoToVoice.toast(context: context, text: VGStrings.Voice.VideoToVoice.preparing)
        let mediaBox = context.account.postbox.mediaBox
        let reference = FileMediaReference.message(message: MessageReference(message), media: file).resourceReference(file.resource)
        let contentType: MediaResourceUserContentType = file.isInstantVideo ? .audioVideoMessage : (file.isVideo ? .video : .audio)
        let fetch = fetchedMediaResource(mediaBox: mediaBox, userLocation: .peer(message.id.peerId), userContentType: contentType, reference: reference)
        let path = Signal<String?, NoError> { subscriber in
            let fetchDisposable = fetch.start(error: { _ in
                subscriber.putNext(nil)
                subscriber.putCompletion()
            })
            let dataDisposable = (mediaBox.resourceData(file.resource, option: .complete(waitUntilFetchStatus: false))
            |> filter { $0.complete }
            |> take(1)).start(next: { data in
                subscriber.putNext(data.path)
                subscriber.putCompletion()
            })
            return ActionDisposable {
                fetchDisposable.dispose()
                dataDisposable.dispose()
            }
        }
        |> take(1)

        let isVideo = file.isVideo || file.isInstantVideo
        let _ = (path
        |> deliverOn(Queue.concurrentDefaultQueue())
        |> map { path -> (data: Data, duration: Double, waveform: Data?)? in
            guard let path else {
                return nil
            }
            // AVFoundation picks the container by the extension; the media box keeps none.
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("vg-voice-\(UInt64.random(in: 1 ... UInt64.max)).\(isVideo ? "mp4" : VGVideoToVoice.audioExtension(file))")
            defer {
                try? FileManager.default.removeItem(at: url)
            }
            guard (try? FileManager.default.linkItem(atPath: path, toPath: url.path)) != nil || (try? FileManager.default.copyItem(atPath: path, toPath: url.path)) != nil else {
                return nil
            }
            guard let samples = VGOpusCodec.extractAudio(url: url, maxSeconds: VGVideoToVoice.maxSeconds), let encoded = VGOpusCodec.encode(samples) else {
                return nil
            }
            return (encoded.data, encoded.duration, VGOpusCodec.waveform(samples))
        }
        |> deliverOnMainQueue).start(next: { result in
            guard let result else {
                VGVideoToVoice.toast(context: context, text: VGStrings.Voice.VideoToVoice.failed)
                return
            }
            let randomId = Int64.random(in: Int64.min ... Int64.max)
            let resource = LocalFileMediaResource(fileId: randomId)
            context.engine.resources.storeResourceData(id: EngineMediaResource.Id(resource.id), data: result.data)
            let voice = TelegramMediaFile(fileId: EngineMedia.Id(namespace: Namespaces.Media.LocalFile, id: randomId), partialReference: nil, resource: resource, previewRepresentations: [], videoThumbnails: [], immediateThumbnailData: nil, mimeType: "audio/ogg", size: Int64(result.data.count), attributes: [.Audio(isVoice: true, duration: Int(result.duration.rounded()), title: nil, performer: nil, waveform: result.waveform)], alternativeRepresentations: [])
            let enqueue: EnqueueMessage = .message(text: "", attributes: [], inlineStickers: [:], mediaReference: .standalone(media: voice), threadId: threadId, replyToMessageId: nil, replyToStoryId: nil, localGroupingKey: nil, correlationId: nil, bubbleUpEmojiOrStickersets: [])
            let _ = enqueueMessages(account: context.account, peerId: peerId, messages: [enqueue]).start()
        })
    }

    private static func audioExtension(_ file: TelegramMediaFile) -> String {
        if let name = file.fileName, let ext = name.split(separator: ".").last, ext.count <= 5, name.contains(".") {
            return String(ext).lowercased()
        }
        switch file.mimeType {
        case "audio/mpeg", "audio/mp3":
            return "mp3"
        case "audio/ogg":
            return "ogg"
        case "audio/flac", "audio/x-flac":
            return "flac"
        case "audio/wav", "audio/x-wav":
            return "wav"
        default:
            return "m4a"
        }
    }
}
