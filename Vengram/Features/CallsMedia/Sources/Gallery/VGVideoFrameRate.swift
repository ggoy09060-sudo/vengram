import Foundation
import AVFoundation
import VGCore
import VGFeaturesShared

/// «Видео выше 30 fps — в 30 fps» (after TGExtra): a video above 30 frames per second is re-encoded to
/// 30 fps H.264/AAC when it is saved to Photos, so that it plays and edits everywhere. Videos at 24/30
/// fps are saved untouched. Off by default.
enum VGVideoFrameRate {
    static let enabled = VGSetting<Bool>("gallery.saveAt30fps", default: false)

    static func register() {
        let _ = VGVideoFrameRate.enabled
        VGMediaSaveHooks.videoForPhotos.register({ url in
            guard VGVideoFrameRate.enabled.value else {
                return nil
            }
            return VGVideoFrameRate.normalized(url)
        })
    }

    /// A new 30 fps file, or nil when the video needs no change (or the export fails, then the original
    /// is saved). Blocks the calling (background) thread up to 3 minutes.
    static func normalized(_ url: URL) -> URL? {
        // AVFoundation needs the extension; the caller's temporary copy already has «.mp4».
        let asset = AVURLAsset(url: url)
        guard let track = asset.tracks(withMediaType: .video).first, track.nominalFrameRate > 30.5 else {
            return nil
        }
        guard let export = AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetHighestQuality), export.supportedFileTypes.contains(.mp4) else {
            return nil
        }
        let outputURL = FileManager.default.temporaryDirectory.appendingPathComponent("vg-30fps-\(UUID().uuidString).mp4")
        let composition = AVMutableVideoComposition(propertiesOf: asset)
        composition.sourceTrackIDForFrameTiming = kCMPersistentTrackID_Invalid
        composition.frameDuration = CMTime(value: 1, timescale: 30)
        export.videoComposition = composition
        export.outputURL = outputURL
        export.outputFileType = .mp4
        export.shouldOptimizeForNetworkUse = true

        let done = DispatchSemaphore(value: 0)
        export.exportAsynchronously {
            done.signal()
        }
        if done.wait(timeout: .now() + 180.0) == .timedOut {
            export.cancelExport()
            try? FileManager.default.removeItem(at: outputURL)
            return nil
        }
        if export.status != .completed {
            try? FileManager.default.removeItem(at: outputURL)
            return nil
        }
        return outputURL
    }
}
