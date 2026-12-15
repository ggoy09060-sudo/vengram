import Foundation
import VGCore
import VGFeaturesShared

/// One sound of the call soundboard. The file lives in the soundboard directory (`VGCallSoundLibrary`);
/// only these metadata are in the settings registry.
struct VGCallSoundItem: Codable, Equatable, VGSettingValue {
    var id: String
    var title: String
    var fileName: String
    /// A sound imported by the old Vengram: the file is still in its old `Documents/ggcall/soundboard`.
    var isLegacy: Bool
    var createdAt: Double
}

/// One saved call recording of an account. The file is in that account's recordings directory.
struct VGCallRecordingItem: Codable, Equatable, VGSettingValue {
    enum Kind: String, Codable {
        case audio
        case video
    }

    var id: String
    var fileName: String
    var kind: Kind
    /// Peer of the 1:1 call (canonical key) and its name at the time of the call.
    var peer: VGPeerKey?
    var peerTitle: String
    var startDate: Double
    var duration: Double
    var size: Int64
}

enum VGDownloadBoostMode: String {
    case off
    case medium
    case maximum
}

/// Every setting of the zone. Declared once here; defaults only here.
enum VGCallsMediaSettings {
    // MARK: Calls

    /// `VGCallRecordingMode.rawValue` (one choice since 2026-10-27; replaced «аудиозвонки» / «видеозвонки»).
    static let recordCalls = VGSetting<String>("calls.record", default: VGCallRecordingMode.off.rawValue)
    static let recordOwnVoice = VGSetting<Bool>("calls.recordOwnVoice", default: false)
    static let silentMute = VGSetting<Bool>("calls.silentMute", default: false)
    static let disableRating = VGSetting<Bool>("calls.disableRating", default: false)
    static let statsOverlay = VGSetting<Bool>("calls.statsOverlay", default: false)
    /// Origin of the dragged stats panel, `[x, y]` relative to the screen; empty = default corner.
    static let statsPanelOrigin = VGSetting<[Double]>("calls.statsPanelOrigin", default: [], flags: [.noExport])
    static let soundboard = VGSetting<Bool>("calls.soundboard", default: false)
    /// 0.1…1.0.
    static let soundboardVolume = VGSetting<Double>("calls.soundboardVolume", default: 0.8)
    static let soundboardDuck = VGSetting<Bool>("calls.soundboardDuck", default: false)
    /// Files stay on this device, so the list is not exported.
    static let soundboardItems = VGSetting<[VGCallSoundItem]>("calls.soundboardItems", default: [], flags: [.noExport])
    static let forceTcp = VGSetting<Bool>("calls.forceTcp", default: false)
    /// Recordings of the account (files in the account's directory).
    static let recordings = VGAccountSetting<[VGCallRecordingItem]>("calls.recordings", default: [], flags: [.noExport])

    /// What «Записывать звонки» is set to.
    static var recordingMode: VGCallRecordingMode {
        return VGCallRecordingMode.resolved(VGCallsMediaSettings.recordCalls.value)
    }

    // MARK: Downloads and quality

    static let statusInChatList = VGSetting<Bool>("downloads.statusInChatList", default: false)
    static let statusInChat = VGSetting<Bool>("downloads.statusInChat", default: false)
    static let uploadBoost = VGSetting<Bool>("downloads.uploadBoost", default: false)
    /// `VGDownloadBoostMode` raw value.
    static let downloadBoost = VGSetting<String>("downloads.downloadBoost", default: VGDownloadBoostMode.off.rawValue)
    /// Declared in VGFeaturesShared (App Group): the share extension follows them too.
    static let photoQuality = VGOutgoingPhotoSettings.quality
    static let largePhotos = VGOutgoingPhotoSettings.largePhotos

    // MARK: Gallery

    /// On by default: Swiftgram adds both items always (W6-SGD, owner's decision 2026-10-29).
    static let copyPhotoItem = VGSetting<Bool>("gallery.copyPhoto", default: true)
    static let airPlayItem = VGSetting<Bool>("gallery.airPlay", default: true)

    // MARK: Subtitles

    static let subtitles = VGSetting<Bool>("subtitles.enabled", default: false)
    static let subtitlesTranslate = VGSetting<Bool>("subtitles.translate", default: false)
    /// Target language code; "" = the language of the app.
    static let subtitlesLanguage = VGSetting<String>("subtitles.language", default: "")

    static func declare() {
        let _ = VGCallsMediaSettings.recordCalls
        let _ = VGCallsMediaSettings.recordOwnVoice
        let _ = VGCallsMediaSettings.silentMute
        let _ = VGCallsMediaSettings.disableRating
        let _ = VGCallsMediaSettings.statsOverlay
        let _ = VGCallsMediaSettings.statsPanelOrigin
        let _ = VGCallsMediaSettings.soundboard
        let _ = VGCallsMediaSettings.soundboardVolume
        let _ = VGCallsMediaSettings.soundboardDuck
        let _ = VGCallsMediaSettings.soundboardItems
        let _ = VGCallsMediaSettings.forceTcp
        let _ = VGCallsMediaSettings.recordings

        let _ = VGCallsMediaSettings.statusInChatList
        let _ = VGCallsMediaSettings.statusInChat
        let _ = VGCallsMediaSettings.uploadBoost
        let _ = VGCallsMediaSettings.downloadBoost
        let _ = VGCallsMediaSettings.photoQuality
        let _ = VGCallsMediaSettings.largePhotos

        let _ = VGCallsMediaSettings.copyPhotoItem
        let _ = VGCallsMediaSettings.airPlayItem

        let _ = VGCallsMediaSettings.subtitles
        let _ = VGCallsMediaSettings.subtitlesTranslate
        let _ = VGCallsMediaSettings.subtitlesLanguage
    }
}
