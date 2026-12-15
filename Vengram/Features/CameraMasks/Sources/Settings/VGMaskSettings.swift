import Foundation
import VGCore

/// Settings of the masks themselves (round videos, calls, the catalog, the virtual camera). The
/// camera-pipeline settings (round video quality, watermarks, gallery camera) live in
/// VGCameraPipeline, the anonymous mode in VGFeaturesShared.
enum VGMaskSettings {
    /// Masks in round videos: the button and panel on the camera screen, and processing.
    static let enabled = VGSetting<Bool>("cameraMasks.masks.enabled", default: false)
    /// `VGMaskSelection.storage`.
    static let selection = VGSetting<String>("cameraMasks.masks.selection", default: "")
    /// The same mask in calls (front camera).
    static let inCalls = VGSetting<Bool>("cameraMasks.masks.calls", default: false)
    /// Disk limit of downloaded catalog masks, MB: "50", "100", "200", "400", "800", "1024".
    static let cacheLimit = VGSetting<String>("cameraMasks.masks.cacheLimit", default: "200")
    /// Service state of the catalog: never exported.
    static let catalogETag = VGSetting<String>("cameraMasks.masks.catalogETag", default: "", flags: [.noExport])
    static let catalogFetchedAt = VGSetting<Double>("cameraMasks.masks.catalogFetchedAt", default: 0.0, flags: [.noExport])

    static func declare() {
        let _ = VGMaskSettings.enabled
        let _ = VGMaskSettings.selection
        let _ = VGMaskSettings.inCalls
        let _ = VGMaskSettings.cacheLimit
        let _ = VGMaskSettings.catalogETag
        let _ = VGMaskSettings.catalogFetchedAt
    }
}

/// One item of the virtual camera library: metadata here, the file in the app container.
struct VGVirtualCameraItem: Codable, Equatable, VGSettingValue {
    enum Kind: String, Codable {
        case image
        case gif
        case video
    }

    var id: String
    var title: String
    /// File name only (the container path changes between installs).
    var fileName: String
    var kind: Kind
    var createdAt: Double
}

enum VGVirtualCameraSettings {
    /// Calls send a picture, GIF or video instead of the camera.
    static let enabled = VGSetting<Bool>("cameraMasks.virtualCamera.enabled", default: false)
    /// Id of the chosen item; "" = none (the real camera).
    static let selected = VGSetting<String>("cameraMasks.virtualCamera.selected", default: "")
    /// A video starts over at the end (otherwise its last frame stays).
    static let loop = VGSetting<Bool>("cameraMasks.virtualCamera.loop", default: false)
    /// The library (files stay on this device: not exported).
    static let items = VGSetting<[VGVirtualCameraItem]>("cameraMasks.virtualCamera.items", default: [], flags: [.noExport])

    static func declare() {
        let _ = VGVirtualCameraSettings.enabled
        let _ = VGVirtualCameraSettings.selected
        let _ = VGVirtualCameraSettings.loop
        let _ = VGVirtualCameraSettings.items
    }

    static var selectedItem: VGVirtualCameraItem? {
        guard VGVirtualCameraSettings.enabled.value else {
            return nil
        }
        let id = VGVirtualCameraSettings.selected.value
        if id.isEmpty {
            return nil
        }
        return VGVirtualCameraSettings.items.value.first(where: { $0.id == id })
    }
}
