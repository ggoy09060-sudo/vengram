import Foundation
import VGCore

/// Every setting of the camera zone that the upstream camera modules read (round videos, the
/// gallery camera tile, watermarks). Declared once here, in a module that depends on VGCore only,
/// so `Camera`, `CameraNeo`, `CameraLegacy`, `MediaEditor` and the picker read the same registry the
/// menu writes. Defaults are Telegram's own behaviour: with every value at its default, all upstream
/// call sites take their original path.
///
/// Recording reads a snapshot (`VGRoundVideoConfig.recording()`) once per camera session, never
/// these values per frame.
public enum VGRoundVideoSettings {
    // MARK: Quality — 0 means «as Telegram does it»

    /// Side of the square in pixels: "standard" (Telegram's), "400", "512", "640".
    public static let resolution = VGSetting<String>("cameraMasks.roundVideo.resolution", default: "standard")
    /// Average video bitrate, kbit/s: 0 (Telegram's) or 500…4000 (a slider, step 500).
    public static let bitrate = VGSetting<Double>("cameraMasks.roundVideo.bitrate", default: 0.0)
    /// `VGRoundVideoCodec.rawValue`.
    public static let codec = VGSetting<String>("cameraMasks.roundVideo.codec", default: "h264")
    /// "30" or "60".
    public static let frameRate = VGSetting<String>("cameraMasks.roundVideo.frameRate", default: "30")
    /// `VGRoundVideoStabilization.rawValue`.
    public static let stabilization = VGSetting<String>("cameraMasks.roundVideo.stabilization", default: "standard")

    // MARK: Camera

    /// SG-F4: start round videos with the rear camera.
    public static let startWithRearCamera = VGSetting<Bool>("cameraMasks.roundVideo.rearCamera", default: false)
    /// `VGRoundVideoStartZoom.rawValue`.
    public static let startZoom = VGSetting<String>("cameraMasks.roundVideo.startZoom", default: "one")
    public static let rememberZoom = VGSetting<Bool>("cameraMasks.roundVideo.rememberZoom", default: false)
    public static let zoomSlider = VGSetting<Bool>("cameraMasks.roundVideo.zoomSlider", default: false)
    /// The back camera opens at 0.5× (the ultra-wide lens), at the start and after a flip
    /// (owner, 2026-10-28).
    public static let rearHalfZoom = VGSetting<Bool>("cameraMasks.roundVideo.rearHalfZoom", default: false)
    /// The zoom multiplier the user left the camera at (only kept while `rememberZoom` is on).
    public static let lastZoom = VGSetting<Double>("cameraMasks.roundVideo.lastZoom", default: 1.0, flags: [.noExport])
    public static let flipAnimation = VGSetting<Bool>("cameraMasks.roundVideo.flipAnimation", default: false)

    // MARK: Recording

    public static let countdown = VGSetting<Bool>("cameraMasks.roundVideo.countdown", default: false)
    public static let viewOnceByDefault = VGSetting<Bool>("cameraMasks.roundVideo.viewOnce", default: false)
    public static let sendAsRegularVideo = VGSetting<Bool>("cameraMasks.roundVideo.sendAsVideo", default: false)
    public static let saveCopyToGallery = VGSetting<Bool>("cameraMasks.roundVideo.saveToGallery", default: false)

    // MARK: Sound

    /// `VGRoundVideoMicrophoneMode.rawValue`; "default" leaves the audio session as Telegram sets it.
    public static let microphoneMode = VGSetting<String>("cameraMasks.roundVideo.microphone", default: "default")
    public static let normalizeAudio = VGSetting<Bool>("cameraMasks.roundVideo.normalize", default: false)
    public static let muteAudio = VGSetting<Bool>("cameraMasks.roundVideo.mute", default: false)

    // MARK: Watermark over the circle

    public static let watermark = VGSetting<Bool>("cameraMasks.roundVideo.watermark", default: false)
    public static let watermarkText = VGSetting<String>("cameraMasks.roundVideo.watermarkText", default: "")
    /// `VGRoundWatermarkPosition.rawValue`.
    public static let watermarkPosition = VGSetting<String>("cameraMasks.roundVideo.watermarkPosition", default: "bottom")
    /// `VGWatermarkFont.rawValue`.
    public static let watermarkFont = VGSetting<String>("cameraMasks.roundVideo.watermarkFont", default: "bold")
    /// % of the side, 2…12.
    public static let watermarkSize = VGSetting<Double>("cameraMasks.roundVideo.watermarkSize", default: 6.0)
    /// %, 10…100.
    public static let watermarkOpacity = VGSetting<Double>("cameraMasks.roundVideo.watermarkOpacity", default: 55.0)
    /// `VGWatermarkColor.rawValue`.
    public static let watermarkColor = VGSetting<String>("cameraMasks.roundVideo.watermarkColor", default: "white")

    // MARK: Gallery

    /// Every video picked from the gallery goes out as a round video.
    public static let galleryVideosAsRound = VGSetting<Bool>("cameraMasks.roundVideo.galleryAsRound", default: false)
    /// «Send as a round video» in the attachment picker's «…» menu (for the chosen videos only).
    public static let galleryMenuItem = VGSetting<Bool>("cameraMasks.roundVideo.galleryMenuItem", default: false)

    /// Settings the «reset the round video settings» row resets (the watermark and the gallery keys
    /// have their own rows and are reset with it as well).
    public static var resettableKeys: [VGRoundVideoAnySetting] {
        return [
            VGRoundVideoAnySetting(VGRoundVideoSettings.resolution),
            VGRoundVideoAnySetting(VGRoundVideoSettings.bitrate),
            VGRoundVideoAnySetting(VGRoundVideoSettings.codec),
            VGRoundVideoAnySetting(VGRoundVideoSettings.frameRate),
            VGRoundVideoAnySetting(VGRoundVideoSettings.stabilization),
            VGRoundVideoAnySetting(VGRoundVideoSettings.startWithRearCamera),
            VGRoundVideoAnySetting(VGRoundVideoSettings.startZoom),
            VGRoundVideoAnySetting(VGRoundVideoSettings.rememberZoom),
            VGRoundVideoAnySetting(VGRoundVideoSettings.zoomSlider),
            VGRoundVideoAnySetting(VGRoundVideoSettings.rearHalfZoom),
            VGRoundVideoAnySetting(VGRoundVideoSettings.lastZoom),
            VGRoundVideoAnySetting(VGRoundVideoSettings.flipAnimation),
            VGRoundVideoAnySetting(VGRoundVideoSettings.countdown),
            VGRoundVideoAnySetting(VGRoundVideoSettings.viewOnceByDefault),
            VGRoundVideoAnySetting(VGRoundVideoSettings.sendAsRegularVideo),
            VGRoundVideoAnySetting(VGRoundVideoSettings.saveCopyToGallery),
            VGRoundVideoAnySetting(VGRoundVideoSettings.microphoneMode),
            VGRoundVideoAnySetting(VGRoundVideoSettings.normalizeAudio),
            VGRoundVideoAnySetting(VGRoundVideoSettings.muteAudio),
            VGRoundVideoAnySetting(VGRoundVideoSettings.watermark),
            VGRoundVideoAnySetting(VGRoundVideoSettings.watermarkText),
            VGRoundVideoAnySetting(VGRoundVideoSettings.watermarkPosition),
            VGRoundVideoAnySetting(VGRoundVideoSettings.watermarkFont),
            VGRoundVideoAnySetting(VGRoundVideoSettings.watermarkSize),
            VGRoundVideoAnySetting(VGRoundVideoSettings.watermarkOpacity),
            VGRoundVideoAnySetting(VGRoundVideoSettings.watermarkColor),
            VGRoundVideoAnySetting(VGRoundVideoSettings.galleryVideosAsRound),
            VGRoundVideoAnySetting(VGRoundVideoSettings.galleryMenuItem)
        ]
    }

    static func declare() {
        let _ = VGRoundVideoSettings.resettableKeys
    }
}

/// A type-erased setting for the reset row.
public struct VGRoundVideoAnySetting {
    public let key: String
    public let isDefault: () -> Bool
    public let reset: () -> Void

    init<Value>(_ setting: VGSetting<Value>) {
        self.key = setting.key
        self.isDefault = {
            return setting.isDefault
        }
        self.reset = {
            setting.reset()
        }
    }
}

/// SG-F5: the camera tile in the attachment gallery.
public enum VGGalleryCameraSettings {
    /// No camera tile at all (the picker never starts the camera).
    public static let hideCamera = VGSetting<Bool>("cameraMasks.gallery.hideCamera", default: false)
    /// The tile stays but shows no live feed until it is tapped.
    public static let noLivePreview = VGSetting<Bool>("cameraMasks.gallery.noLivePreview", default: false)

    static func declare() {
        let _ = VGGalleryCameraSettings.hideCamera
        let _ = VGGalleryCameraSettings.noLivePreview
    }
}

/// «Водяной знак на фото». Read once per photo as a snapshot (`VGPhotoWatermarkConfig.current()`).
/// App Group settings: photos sent from other apps through the share extension get the mark too.
/// (Until 13.0 (190) they were global, under `cameraMasks.photoWatermark.*`; moved by the migration
/// `cameraMasks.photoWatermark.appGroup.v1`.)
public enum VGPhotoWatermarkSettings {
    public static let enabled = VGSetting<Bool>("cameraMasks.outgoingWatermark.enabled", default: false, scope: .appGroup, flags: [.extensions])
    public static let text = VGSetting<String>("cameraMasks.outgoingWatermark.text", default: "", scope: .appGroup, flags: [.extensions])
    /// `VGPhotoWatermarkPosition.rawValue`.
    public static let position = VGSetting<String>("cameraMasks.outgoingWatermark.position", default: "bottomRight", scope: .appGroup, flags: [.extensions])
    /// `VGWatermarkFont.rawValue`.
    public static let font = VGSetting<String>("cameraMasks.outgoingWatermark.font", default: "bold", scope: .appGroup, flags: [.extensions])
    /// % of the short side, 2…12.
    public static let size = VGSetting<Double>("cameraMasks.outgoingWatermark.size", default: 4.0, scope: .appGroup, flags: [.extensions])
    /// %, 10…100.
    public static let opacity = VGSetting<Double>("cameraMasks.outgoingWatermark.opacity", default: 55.0, scope: .appGroup, flags: [.extensions])
    /// `VGWatermarkColor.rawValue`.
    public static let color = VGSetting<String>("cameraMasks.outgoingWatermark.color", default: "white", scope: .appGroup, flags: [.extensions])
    public static let tiled = VGSetting<Bool>("cameraMasks.outgoingWatermark.tiled", default: false, scope: .appGroup, flags: [.extensions])

    /// Also from the share extension's launch: the extension reads these.
    public static func declare() {
        let _ = VGPhotoWatermarkSettings.enabled
        let _ = VGPhotoWatermarkSettings.text
        let _ = VGPhotoWatermarkSettings.position
        let _ = VGPhotoWatermarkSettings.font
        let _ = VGPhotoWatermarkSettings.size
        let _ = VGPhotoWatermarkSettings.opacity
        let _ = VGPhotoWatermarkSettings.color
        let _ = VGPhotoWatermarkSettings.tiled
    }
}

public enum VGRoundVideoCodec: String, CaseIterable {
    case h264
    case hevc
}

public enum VGRoundVideoStabilization: String, CaseIterable {
    case standard
    case off
    case cinematic
}

/// 0.5× is not a start zoom: it is «0,5× на задней камере» (`VGRoundVideoSettings.rearHalfZoom`).
public enum VGRoundVideoStartZoom: String, CaseIterable {
    case one
    case two
    case last

    /// Fixed multiplier of the camera's neutral (1×) zoom; `last` is resolved by the config.
    public var multiplier: Double? {
        switch self {
        case .one:
            return 1.0
        case .two:
            return 2.0
        case .last:
            return nil
        }
    }
}

public enum VGRoundVideoMicrophoneMode: String, CaseIterable {
    /// The audio session as Telegram configures it.
    case standard = "default"
    /// `AVAudioSession.Mode.videoRecording`: no voice processing.
    case videoRecording
    /// `AVAudioSession.Mode.voiceChat`: the system's noise and echo cancellation.
    case voiceChat
}

public enum VGWatermarkFont: String, CaseIterable {
    case regular
    case bold
    case mono
    case italic
}

public enum VGWatermarkColor: String, CaseIterable {
    case white
    case black
    case red
    case yellow
}

/// Positions inside the circle: only horizontally centred ones, corners would be cut by the mask.
public enum VGRoundWatermarkPosition: String, CaseIterable {
    case bottom
    case top
    case center
}

public enum VGPhotoWatermarkPosition: String, CaseIterable {
    case bottomRight
    case bottomLeft
    case topRight
    case topLeft
    case center
}

public enum VGCameraPipelineSettings {
    /// Touches every declaration of this module (called from `VGCameraMasksModule.register()`).
    public static func declare() {
        VGRoundVideoSettings.declare()
        VGGalleryCameraSettings.declare()
        VGPhotoWatermarkSettings.declare()
    }
}
