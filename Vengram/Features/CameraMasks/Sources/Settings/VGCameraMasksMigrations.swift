import Foundation
import VGCore
import VGCameraPipeline
import VGFeaturesShared

/// One-time moves of the old app's settings of this zone. Only values the user really stored are
/// moved (a missing key keeps the new default, which is Telegram's behaviour). Files (own masks,
/// virtual camera media) are moved separately, off the launch thread, by the stores.
enum VGCameraMasksMigrations {
    static func register() {
        VGMigrations.registerGlobal(id: "cameraMasks.roundVideo.v1", VGCameraMasksMigrations.migrateRoundVideo)
        VGMigrations.registerGlobal(id: "cameraMasks.photoWatermark.v1", VGCameraMasksMigrations.migratePhotoWatermark)
        VGMigrations.registerGlobal(id: "cameraMasks.masks.v1", VGCameraMasksMigrations.migrateMasks)
        VGMigrations.registerGlobal(id: "cameraMasks.virtualCamera.v1", VGCameraMasksMigrations.migrateVirtualCamera)
        // Repairs of what builds up to 13.0 (190) carried over (MEDIA-11, MEDIA-13).
        VGMigrations.registerGlobal(id: "cameraMasks.photoWatermark.appGroup.v1", VGCameraMasksMigrations.movePhotoWatermarkToAppGroup)
        VGMigrations.registerGlobal(id: "cameraMasks.roundVideo.halfZoom.v1", VGCameraMasksMigrations.repairStartZoom)
        VGMigrations.registerGlobal(id: "cameraMasks.masks.catalogSelection.v1", VGCameraMasksMigrations.dropUnavailableCatalogMasks)
    }

    // MARK: Helpers

    private static func moveBool(_ legacy: VGLegacyDefaults, _ key: String, _ setting: VGSetting<Bool>) {
        if let value = legacy.bool(key) {
            setting.set(value)
        }
        legacy.removeLegacyKey(key)
    }

    private static func moveText(_ legacy: VGLegacyDefaults, _ key: String, _ setting: VGSetting<String>, limit: Int) {
        if let value = legacy.string(key) {
            setting.set(String(value.trimmingCharacters(in: .whitespacesAndNewlines).prefix(limit)))
        }
        legacy.removeLegacyKey(key)
    }

    private static func moveNumber(_ legacy: VGLegacyDefaults, _ key: String, _ setting: VGSetting<Double>, range: ClosedRange<Double>) {
        if let value = legacy.double(key) {
            setting.set(min(range.upperBound, max(range.lowerBound, value.rounded())))
        }
        legacy.removeLegacyKey(key)
    }

    /// An old integer code → the new string value; unknown codes keep the default.
    private static func moveCode(_ legacy: VGLegacyDefaults, _ key: String, _ setting: VGSetting<String>, _ map: [Int: String]) {
        if let code = legacy.int(key), let value = map[code] {
            setting.set(value)
        }
        legacy.removeLegacyKey(key)
    }

    private static let fontCodes: [Int: String] = [0: VGWatermarkFont.regular.rawValue, 1: VGWatermarkFont.bold.rawValue, 2: VGWatermarkFont.mono.rawValue, 3: VGWatermarkFont.italic.rawValue]
    private static let colorCodes: [Int: String] = [0: VGWatermarkColor.white.rawValue, 1: VGWatermarkColor.black.rawValue, 2: VGWatermarkColor.red.rawValue, 3: VGWatermarkColor.yellow.rawValue]

    // MARK: Round videos (`RoundVideo.*`, two `MiscSettings.*` keys)

    private static func migrateRoundVideo(_ legacy: VGLegacyDefaults) {
        // 400 is Telegram's own side; 720 was offered but is above what the server takes as a
        // round video, so it becomes the largest side that still is one.
        if let side = legacy.int("RoundVideo.resolution") {
            switch side {
            case 512:
                VGRoundVideoSettings.resolution.set("512")
            case 640, 720:
                VGRoundVideoSettings.resolution.set("640")
            default:
                break
            }
        }
        legacy.removeLegacyKey("RoundVideo.resolution")
        // 1000 kbit/s was the old default and is Telegram's own rate: it stays «standard».
        if let kbps = legacy.int("RoundVideo.bitrateKbps"), kbps != 1000 {
            VGRoundVideoSettings.bitrate.set(min(4000.0, max(500.0, (Double(kbps) / 500.0).rounded() * 500.0)))
        }
        legacy.removeLegacyKey("RoundVideo.bitrateKbps")
        VGCameraMasksMigrations.moveCode(legacy, "RoundVideo.fps", VGRoundVideoSettings.frameRate, [60: "60"])
        VGCameraMasksMigrations.moveCode(legacy, "RoundVideo.codec", VGRoundVideoSettings.codec, [1: VGRoundVideoCodec.hevc.rawValue])
        VGCameraMasksMigrations.moveCode(legacy, "RoundVideo.stabilization", VGRoundVideoSettings.stabilization, [0: VGRoundVideoStabilization.off.rawValue, 2: VGRoundVideoStabilization.cinematic.rawValue])
        // Code 0 (start at 0.5×) is «0,5× на задней камере» here: 0.5× exists only on the back camera.
        if legacy.int("RoundVideo.startZoom") == 0 {
            VGRoundVideoSettings.rearHalfZoom.set(true)
        }
        VGCameraMasksMigrations.moveCode(legacy, "RoundVideo.startZoom", VGRoundVideoSettings.startZoom, [2: VGRoundVideoStartZoom.two.rawValue, 3: VGRoundVideoStartZoom.last.rawValue])
        VGCameraMasksMigrations.moveBool(legacy, "RoundVideo.rememberZoom", VGRoundVideoSettings.rememberZoom)
        VGCameraMasksMigrations.moveBool(legacy, "RoundVideo.zoomSlider", VGRoundVideoSettings.zoomSlider)
        if let zoom = legacy.double("RoundVideo.lastZoomFactor") {
            VGRoundVideoSettings.lastZoom.set(min(VGRoundVideoConfig.maximumZoom, max(0.5, zoom)))
        }
        legacy.removeLegacyKey("RoundVideo.lastZoomFactor")
        VGCameraMasksMigrations.moveBool(legacy, "RoundVideo.sendAsRegularVideo", VGRoundVideoSettings.sendAsRegularVideo)
        VGCameraMasksMigrations.moveBool(legacy, "RoundVideo.countdownEnabled", VGRoundVideoSettings.countdown)
        VGCameraMasksMigrations.moveBool(legacy, "RoundVideo.viewOnceByDefault", VGRoundVideoSettings.viewOnceByDefault)
        VGCameraMasksMigrations.moveBool(legacy, "RoundVideo.saveCopyToGallery", VGRoundVideoSettings.saveCopyToGallery)
        // Code 0 («video recording») was the old default; the new default leaves the session as
        // Telegram sets it, so only the explicit «conversation» choice is carried over.
        VGCameraMasksMigrations.moveCode(legacy, "RoundVideo.micMode", VGRoundVideoSettings.microphoneMode, [1: VGRoundVideoMicrophoneMode.voiceChat.rawValue])
        VGCameraMasksMigrations.moveBool(legacy, "RoundVideo.normalizeAudio", VGRoundVideoSettings.normalizeAudio)
        VGCameraMasksMigrations.moveBool(legacy, "RoundVideo.muteAudio", VGRoundVideoSettings.muteAudio)
        VGCameraMasksMigrations.moveBool(legacy, "RoundVideo.watermarkEnabled", VGRoundVideoSettings.watermark)
        VGCameraMasksMigrations.moveText(legacy, "RoundVideo.watermarkText", VGRoundVideoSettings.watermarkText, limit: 48)
        VGCameraMasksMigrations.moveCode(legacy, "RoundVideo.watermarkPosition", VGRoundVideoSettings.watermarkPosition, [0: VGRoundWatermarkPosition.bottom.rawValue, 1: VGRoundWatermarkPosition.top.rawValue, 2: VGRoundWatermarkPosition.center.rawValue])
        VGCameraMasksMigrations.moveCode(legacy, "RoundVideo.watermarkFontStyle", VGRoundVideoSettings.watermarkFont, VGCameraMasksMigrations.fontCodes)
        VGCameraMasksMigrations.moveNumber(legacy, "RoundVideo.watermarkSize", VGRoundVideoSettings.watermarkSize, range: 2.0 ... 12.0)
        VGCameraMasksMigrations.moveNumber(legacy, "RoundVideo.watermarkOpacity", VGRoundVideoSettings.watermarkOpacity, range: 10.0 ... 100.0)
        VGCameraMasksMigrations.moveCode(legacy, "RoundVideo.watermarkColor", VGRoundVideoSettings.watermarkColor, VGCameraMasksMigrations.colorCodes)

        VGCameraMasksMigrations.moveBool(legacy, "MiscSettings.autoSendVideosAsRoundVideo", VGRoundVideoSettings.galleryVideosAsRound)
        // The one-shot «send the next video as a round video» flag is replaced by per-asset marks.
        legacy.removeLegacyKey("MiscSettings.sendNextAsRoundVideo")
        VGCameraMasksMigrations.moveBool(legacy, "MiscSettings.roundVideoFlipAnimation", VGRoundVideoSettings.flipAnimation)

        // SG-F4, round videos from the rear camera.
        VGCameraMasksMigrations.moveBool(legacy, "startTelescopeWithRearCam", VGRoundVideoSettings.startWithRearCamera)
        // SG-F5, the camera tile of the attachment gallery.
        VGCameraMasksMigrations.moveBool(legacy, "disableGalleryCamera", VGGalleryCameraSettings.hideCamera)
        VGCameraMasksMigrations.moveBool(legacy, "disableGalleryCameraPreview", VGGalleryCameraSettings.noLivePreview)
    }

    // MARK: Photo watermark (`MiscSettings.photoWatermark*`)

    private static func migratePhotoWatermark(_ legacy: VGLegacyDefaults) {
        VGCameraMasksMigrations.moveBool(legacy, "MiscSettings.photoWatermarkEnabled", VGPhotoWatermarkSettings.enabled)
        VGCameraMasksMigrations.moveText(legacy, "MiscSettings.photoWatermarkText", VGPhotoWatermarkSettings.text, limit: 40)
        VGCameraMasksMigrations.moveCode(legacy, "MiscSettings.photoWatermarkPosition", VGPhotoWatermarkSettings.position, [
            0: VGPhotoWatermarkPosition.bottomRight.rawValue,
            1: VGPhotoWatermarkPosition.topLeft.rawValue,
            2: VGPhotoWatermarkPosition.topRight.rawValue,
            3: VGPhotoWatermarkPosition.center.rawValue,
            4: VGPhotoWatermarkPosition.bottomLeft.rawValue
        ])
        VGCameraMasksMigrations.moveCode(legacy, "MiscSettings.photoWatermarkFontStyle", VGPhotoWatermarkSettings.font, VGCameraMasksMigrations.fontCodes)
        VGCameraMasksMigrations.moveNumber(legacy, "MiscSettings.photoWatermarkSize", VGPhotoWatermarkSettings.size, range: 2.0 ... 12.0)
        VGCameraMasksMigrations.moveNumber(legacy, "MiscSettings.photoWatermarkOpacity", VGPhotoWatermarkSettings.opacity, range: 10.0 ... 100.0)
        VGCameraMasksMigrations.moveCode(legacy, "MiscSettings.photoWatermarkColor", VGPhotoWatermarkSettings.color, VGCameraMasksMigrations.colorCodes)
        VGCameraMasksMigrations.moveBool(legacy, "MiscSettings.photoWatermarkTiled", VGPhotoWatermarkSettings.tiled)
    }

    // MARK: Masks and the anonymous mode

    /// A catalog mask can be used only while the catalog can be downloaded; the old app's copies of
    /// catalog masks are not carried over (`VGMaskStore.migrateLegacyMasks` drops them).
    private static func isUsable(_ selection: VGMaskSelection) -> Bool {
        switch selection {
        case .none:
            return false
        case .catalog:
            return VGMaskCatalog.isAvailable
        case .builtIn, .user:
            return true
        }
    }

    private static func migrateMasks(_ legacy: VGLegacyDefaults) {
        // A chosen mask applied to every round video in the old app: the new switch is turned on
        // only for users who had one this build can show (a catalog mask can not be prepared while
        // the catalog is off: the switch would be on and nothing would happen).
        if let stored = legacy.string("selectedVideoMaskSelection"), let selection = VGMaskSelection.fromLegacy(stored), VGCameraMasksMigrations.isUsable(selection) {
            VGMaskSettings.selection.set(selection.storage)
            VGMaskSettings.enabled.set(true)
        }
        legacy.removeLegacyKey("selectedVideoMaskSelection")
        if let megabytes = legacy.int("maskCacheDiskLimitMB") {
            let options = [50, 100, 200, 400, 800, 1024]
            let nearest = options.min(by: { abs($0 - megabytes) < abs($1 - megabytes) }) ?? 200
            VGMaskSettings.cacheLimit.set("\(nearest)")
        }
        legacy.removeLegacyKey("maskCacheDiskLimitMB")
        // «Apply automatically» never did anything (no reader in the old app): dropped.
        legacy.removeLegacyKey("videoMaskAutoApply")
        VGCameraMasksMigrations.moveBool(legacy, "videoMaskCallsEnabled", VGMaskSettings.inCalls)

        if let id = legacy.string("anonymousModeMaskId") {
            // An unusable one keeps the default anonymous mask, so the face is always covered.
            let selection = VGMaskSelection.fromLegacyMaskId(id)
            if VGCameraMasksMigrations.isUsable(selection) {
                VGAnonymousMode.mask.set(selection.storage)
            }
        }
        legacy.removeLegacyKey("anonymousModeMaskId")
        VGCameraMasksMigrations.moveText(legacy, "anonymousModeVoicePreset", VGAnonymousMode.voice, limit: 64)
        // The old mode was one switch for every account plus a snapshot of the voice changer it
        // restored on exit. The new mode is per account and never touches the user's own preset,
        // so the old state is not carried over: the mode starts off.
        for key in ["GG.anonymous.video.active", "GG.anonymous.voice.savedPresetId", "GG.anonymous.voice.savedEnabled", "GG.anonymous.voice.didSaveState"] {
            legacy.removeLegacyKey(key)
        }
        // The old catalog cache lived in UserDefaults; the new one is a file in Caches.
        legacy.removeLegacyKey("GG.masks.catalog.json")
        legacy.removeLegacyKey("GG.masks.catalog.fetchedAt")
    }

    // MARK: Repairs

    /// The photo watermark moved from global.json to the App Group file the share extension reads
    /// (MEDIA-12), under new keys: the values stored under the old ones are carried over.
    private static func movePhotoWatermarkToAppGroup(_ legacy: VGLegacyDefaults) {
        let prefix = "cameraMasks.photoWatermark."
        if let value = VGRetiredSettings.value(prefix + "enabled", as: Bool.self) {
            VGPhotoWatermarkSettings.enabled.set(value)
        }
        if let value = VGRetiredSettings.value(prefix + "text", as: String.self) {
            VGPhotoWatermarkSettings.text.set(value)
        }
        if let value = VGRetiredSettings.value(prefix + "position", as: String.self) {
            VGPhotoWatermarkSettings.position.set(value)
        }
        if let value = VGRetiredSettings.value(prefix + "font", as: String.self) {
            VGPhotoWatermarkSettings.font.set(value)
        }
        if let value = VGRetiredSettings.value(prefix + "size", as: Double.self) {
            VGPhotoWatermarkSettings.size.set(value)
        }
        if let value = VGRetiredSettings.value(prefix + "opacity", as: Double.self) {
            VGPhotoWatermarkSettings.opacity.set(value)
        }
        if let value = VGRetiredSettings.value(prefix + "color", as: String.self) {
            VGPhotoWatermarkSettings.color.set(value)
        }
        if let value = VGRetiredSettings.value(prefix + "tiled", as: Bool.self) {
            VGPhotoWatermarkSettings.tiled.set(value)
        }
        VGRetiredSettings.remove(prefixes: [prefix])
    }

    /// Builds up to 190 carried the old 0.5× start over as a start zoom no menu row offers; it is
    /// «0,5× на задней камере» now. A remembered zoom above the slider's end is cut to it.
    private static func repairStartZoom(_ legacy: VGLegacyDefaults) {
        if VGRoundVideoSettings.startZoom.value == "half" {
            VGRoundVideoSettings.startZoom.reset()
            VGRoundVideoSettings.rearHalfZoom.set(true)
        }
        if VGRoundVideoSettings.lastZoom.value > VGRoundVideoConfig.maximumZoom {
            VGRoundVideoSettings.lastZoom.set(VGRoundVideoConfig.maximumZoom)
        }
    }

    /// Builds up to 190 carried a catalog mask over and switched masks on, although the catalog is
    /// off and the old copies are gone: the choice is dropped (and masks switched off with it), the
    /// anonymous mask goes back to its default.
    private static func dropUnavailableCatalogMasks(_ legacy: VGLegacyDefaults) {
        if VGMaskCatalog.isAvailable {
            return
        }
        if case .catalog = VGMaskSelection(storage: VGMaskSettings.selection.value) {
            VGMaskSettings.selection.reset()
            VGMaskSettings.enabled.set(false)
        }
        if case .catalog = VGMaskSelection(storage: VGAnonymousMode.mask.value) {
            VGAnonymousMode.mask.reset()
        }
    }

    // MARK: Virtual camera (`vgCallVirtualCamera*`)

    private struct LegacyCallMediaItem: Decodable {
        let id: String
        let title: String
        let fileName: String
        let kind: String
        let createdAt: Double
    }

    private static func migrateVirtualCamera(_ legacy: VGLegacyDefaults) {
        if let raw = legacy.string("vgCallVirtualCameraItems"), let data = raw.data(using: .utf8), let items = try? JSONDecoder().decode([LegacyCallMediaItem].self, from: data) {
            // Audio items belong to the soundboard (calls zone), not to the camera.
            let converted: [VGVirtualCameraItem] = items.compactMap { item in
                guard let kind = VGVirtualCameraItem.Kind(rawValue: item.kind) else {
                    return nil
                }
                return VGVirtualCameraItem(id: item.id, title: item.title, fileName: item.fileName, kind: kind, createdAt: item.createdAt)
            }
            if !converted.isEmpty {
                VGVirtualCameraSettings.items.set(converted)
            }
        }
        legacy.removeLegacyKey("vgCallVirtualCameraItems")
        VGCameraMasksMigrations.moveBool(legacy, "vgCallVirtualCameraEnabled", VGVirtualCameraSettings.enabled)
        if let selected = legacy.string("vgCallVirtualCameraSelectedId"), VGVirtualCameraSettings.items.value.contains(where: { $0.id == selected }) {
            VGVirtualCameraSettings.selected.set(selected)
        }
        legacy.removeLegacyKey("vgCallVirtualCameraSelectedId")
        VGCameraMasksMigrations.moveBool(legacy, "vgCallVirtualCameraLoop", VGVirtualCameraSettings.loop)
    }
}
