import Foundation
import UIKit
import AVFoundation
import AVKit
import PhotosUI
import UniformTypeIdentifiers
import Display
import SwiftSignalKit
import Postbox
import TelegramCore
import TelegramAudio
import AccountContext
import PresentationDataUtils
import PromptUI
import VGCore
import VGSettingsUI

// MARK: - Sounds

/// «Звуки в звонке › Библиотека»: add a sound from Files or from a video in Photos, listen, rename,
/// delete. The files stay in the container; the list is the registry's metadata.
func vgMakeSoundLibraryScreen(menuContext: VGMenuContext) -> ViewController {
    let context = menuContext.context
    return vgMakeMediaListScreen(context: context, content: {
        let items = VGCallSoundLibrary.shared.items.map { item in
            return VGMediaListItem(id: item.id, title: item.title)
        }
        return VGMediaListContent(title: VGStrings.Calls.Sounds.title, actions: [
            VGMediaListAction(id: "files", title: VGStrings.Calls.Sounds.addFromFiles, action: {
                VGSoundImport.pickFromFiles(context: context)
            }),
            VGMediaListAction(id: "photos", title: VGStrings.Calls.Sounds.addFromVideo, action: {
                VGSoundImport.pickVideo(context: context)
            })
        ], emptyText: VGStrings.Calls.Sounds.empty, footer: VGStrings.Calls.Sounds.footer, items: items)
    }, select: { id in
        guard let item = VGCallsMediaSettings.soundboardItems.value.first(where: { $0.id == id }) else {
            return
        }
        vgPresentMediaActionSheet(context: context, title: item.title, actions: [
            (VGStrings.Calls.Sounds.listen, false, {
                VGSoundPreviewPlayer.shared.play(item, audioSession: context.sharedContext.mediaManager.audioSession)
            }),
            (VGStrings.Calls.Sounds.rename, false, {
                menuContext.present(promptController(context: context, text: VGStrings.Calls.Sounds.renamePrompt, value: item.title, characterLimit: 64, apply: { value in
                    if let value = value {
                        VGCallSoundLibrary.shared.rename(item, title: value)
                    }
                }))
            }),
            (VGStrings.Calls.Sounds.delete, true, {
                VGSoundPreviewPlayer.shared.stop()
                VGCallSoundLibrary.shared.delete(item)
            })
        ], present: { menuContext.present($0) })
    })
}

/// Pickers for new sounds. Each delegate lives as long as its picker.
private enum VGSoundImport {
    private static var delegateKey: UInt8 = 0

    static func pickFromFiles(context: AccountContext) {
        let types: [UTType] = [.audio, .mp3, .mpeg4Audio, .wav, .aiff, .movie, .mpeg4Movie, .quickTimeMovie]
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: types, asCopy: true)
        picker.allowsMultipleSelection = false
        let delegate = VGSoundDocumentDelegate(context: context)
        picker.delegate = delegate
        objc_setAssociatedObject(picker, &VGSoundImport.delegateKey, delegate, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        VGCallsMediaUI.presentNative(picker)
    }

    static func pickVideo(context: AccountContext) {
        var configuration = PHPickerConfiguration()
        configuration.filter = .videos
        configuration.selectionLimit = 1
        configuration.preferredAssetRepresentationMode = .current
        let picker = PHPickerViewController(configuration: configuration)
        let delegate = VGSoundVideoPickerDelegate(context: context)
        picker.delegate = delegate
        objc_setAssociatedObject(picker, &VGSoundImport.delegateKey, delegate, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        VGCallsMediaUI.presentNative(picker)
    }

    static func finish(context: AccountContext, url: URL, title: String?, removeSource: Bool) {
        VGCallSoundLibrary.shared.importFile(at: url, suggestedTitle: title, completion: { item in
            if removeSource {
                try? FileManager.default.removeItem(at: url)
            }
            VGCallsMediaUI.toast(context: context, text: item == nil ? VGStrings.Calls.Sounds.importFailed : VGStrings.Calls.Sounds.imported)
        })
    }
}

private final class VGSoundDocumentDelegate: NSObject, UIDocumentPickerDelegate {
    private let context: AccountContext

    init(context: AccountContext) {
        self.context = context
    }

    func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
        guard let url = urls.first else {
            return
        }
        VGSoundImport.finish(context: self.context, url: url, title: url.deletingPathExtension().lastPathComponent, removeSource: true)
    }
}

private final class VGSoundVideoPickerDelegate: NSObject, PHPickerViewControllerDelegate {
    private let context: AccountContext

    init(context: AccountContext) {
        self.context = context
    }

    func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
        picker.dismiss(animated: true)
        guard let result = results.first else {
            return
        }
        let context = self.context
        let title = result.itemProvider.suggestedName
        result.itemProvider.loadFileRepresentation(forTypeIdentifier: UTType.movie.identifier, completionHandler: { url, _ in
            guard let url = url else {
                Queue.mainQueue().async {
                    VGCallsMediaUI.toast(context: context, text: VGStrings.Calls.Sounds.importFailed)
                }
                return
            }
            // The provider's file is deleted when this handler returns: keep a copy until imported.
            let copy = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent(UUID().uuidString + "." + (url.pathExtension.isEmpty ? "mov" : url.pathExtension))
            do {
                try FileManager.default.copyItem(at: url, to: copy)
            } catch {
                Queue.mainQueue().async {
                    VGCallsMediaUI.toast(context: context, text: VGStrings.Calls.Sounds.importFailed)
                }
                return
            }
            Queue.mainQueue().async {
                VGSoundImport.finish(context: context, url: copy, title: title, removeSource: true)
            }
        })
    }
}

/// «Прослушать» in the library: plays a sound locally through Telegram's audio session manager.
final class VGSoundPreviewPlayer: NSObject, AVAudioPlayerDelegate {
    static let shared = VGSoundPreviewPlayer()

    private var player: AVAudioPlayer?
    private var audioSessionDisposable: Disposable?

    func play(_ item: VGCallSoundItem, audioSession: ManagedAudioSession) {
        self.stop()
        guard let url = VGCallSoundLibrary.url(for: item), let player = try? AVAudioPlayer(contentsOf: url) else {
            return
        }
        player.delegate = self
        self.player = player
        self.audioSessionDisposable = audioSession.push(audioSessionType: .play(mixWithOthers: false), activate: { [weak self] _ in
            self?.player?.play()
        }, deactivate: { [weak self] _ in
            self?.player?.stop()
            return .complete()
        })
    }

    func stop() {
        self.player?.stop()
        self.player = nil
        self.audioSessionDisposable?.dispose()
        self.audioSessionDisposable = nil
    }

    func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        if player === self.player {
            self.stop()
        }
    }
}

// MARK: - Recordings

/// «Записи звонков» of the menu's account: play, share, send to Saved Messages, delete. Nothing
/// leaves the device unless one of these buttons is pressed.
func vgMakeCallRecordingsScreen(menuContext: VGMenuContext) -> ViewController {
    let context = menuContext.context
    let accountId = menuContext.accountID
    let basePath = context.account.basePath
    return vgMakeMediaListScreen(context: context, content: {
        let presentationData = context.sharedContext.currentPresentationData.with { $0 }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: presentationData.strings.baseLanguageCode)
        formatter.dateStyle = .short
        formatter.timeStyle = .short
        let items = VGCallsMediaSettings.recordings.value(for: accountId).map { item -> VGMediaListItem in
            let title = item.peerTitle.isEmpty ? VGStrings.Calls.Recordings.unknownPeer : item.peerTitle
            let kind = item.kind == .video ? VGStrings.Calls.Recordings.video : VGStrings.Calls.Recordings.audio
            let label = VGStrings.Calls.Recordings.itemLabel(kind: kind, date: formatter.string(from: Date(timeIntervalSince1970: item.startDate)), duration: VGCallsMediaUI.durationText(item.duration), size: VGCallsMediaUI.sizeText(item.size))
            return VGMediaListItem(id: item.id, title: title, label: label)
        }
        return VGMediaListContent(title: VGStrings.Calls.Recordings.title, actions: [], emptyText: VGStrings.Calls.Recordings.empty, footer: VGStrings.Calls.Recordings.footer, items: items)
    }, select: { id in
        guard let item = VGCallsMediaSettings.recordings.value(for: accountId).first(where: { $0.id == id }) else {
            return
        }
        let url = VGCallRecordingStorage.url(basePath: basePath, item: item)
        vgPresentMediaActionSheet(context: context, title: nil, actions: [
            (VGStrings.Calls.Recordings.play, false, {
                VGCallsMediaUI.presentNative(VGSystemPlayerController(url: url, audioSession: context.sharedContext.mediaManager.audioSession))
            }),
            (VGStrings.Calls.Recordings.share, false, {
                VGCallsMediaUI.presentNative(UIActivityViewController(activityItems: [url], applicationActivities: nil))
            }),
            (VGStrings.Calls.Recordings.sendToSaved, false, {
                VGCallRecordingsActions.sendToSavedMessages(context: context, item: item, url: url)
            }),
            (VGStrings.Calls.Recordings.delete, true, {
                VGCallRecordingsActions.delete(item, accountId: accountId, url: url)
            })
        ], present: { menuContext.present($0) })
    })
}

enum VGCallRecordingsActions {
    /// Explicit user action only: the file goes to the account's own Saved Messages.
    static func sendToSavedMessages(context: AccountContext, item: VGCallRecordingItem, url: URL) {
        guard FileManager.default.fileExists(atPath: url.path) else {
            VGCallsMediaUI.toast(context: context, text: VGStrings.Calls.Recordings.missing)
            return
        }
        let id = Int64.random(in: Int64.min ... Int64.max)
        let title = item.peerTitle.isEmpty ? VGStrings.Calls.Recordings.unknownPeer : item.peerTitle
        var attributes: [TelegramMediaFileAttribute] = [.FileName(fileName: url.lastPathComponent)]
        let mimeType: String
        switch item.kind {
        case .audio:
            mimeType = "audio/mp4"
            attributes.append(.Audio(isVoice: false, duration: Int(item.duration.rounded()), title: title, performer: nil, waveform: nil))
        case .video:
            mimeType = "video/mp4"
            attributes.append(.Video(duration: item.duration, size: PixelDimensions(width: Int32(VGCallRecorder.videoSize.width), height: Int32(VGCallRecorder.videoSize.height)), flags: [.supportsStreaming], preloadSize: nil, coverTime: nil, videoCodec: nil))
        }
        let file = TelegramMediaFile(fileId: EngineMedia.Id(namespace: Namespaces.Media.LocalFile, id: id), partialReference: nil, resource: LocalFileReferenceMediaResource(localFilePath: url.path, randomId: id, isUniquelyReferencedTemporaryFile: false, size: item.size), previewRepresentations: [], videoThumbnails: [], immediateThumbnailData: nil, mimeType: mimeType, size: item.size, attributes: attributes, alternativeRepresentations: [])
        let message: EnqueueMessage = .message(text: "", attributes: [], inlineStickers: [:], mediaReference: .standalone(media: file), threadId: nil, replyToMessageId: nil, replyToStoryId: nil, localGroupingKey: nil, correlationId: nil, bubbleUpEmojiOrStickersets: [])
        let _ = enqueueMessages(account: context.account, peerId: context.account.peerId, messages: [message]).start()
        VGCallsMediaUI.toast(context: context, text: VGStrings.Calls.Recordings.sent)
    }

    static func delete(_ item: VGCallRecordingItem, accountId: VGAccountID, url: URL) {
        var items = VGCallsMediaSettings.recordings.value(for: accountId)
        items.removeAll(where: { $0.id == item.id })
        VGCallsMediaSettings.recordings.set(items, for: accountId)
        Queue.concurrentDefaultQueue().async {
            try? FileManager.default.removeItem(at: url)
        }
    }
}
