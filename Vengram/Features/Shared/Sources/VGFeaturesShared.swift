import Foundation

/// Light aggregator linked into the app and into the extensions (notification service, share).
/// Each zone owns its `Sources/<Zone>/<Zone>Shared.swift`; nobody edits this file after wave 1.
public enum VGFeaturesShared {
    /// App process: called by `VGFeatures.registerAll()` before the feature modules register.
    public static func registerForApp() {
        VGFeaturesShared.registerZones()
    }

    /// Extension processes: called instead of `VGFeatures.registerAll()`, after `VGCore.bootstrap`
    /// and before `VGHookRegistry.freeze()`.
    public static func registerForExtension() {
        VGFeaturesShared.registerZones()
    }

    private static func registerZones() {
        VGGhostModeShared.register()
        VGAntiDeleteShared.register()
        VGMessagesShared.register()
        VGAppearanceShared.register()
        VGInterfaceShared.register()
        VGVoiceShared.register()
        VGCameraMasksShared.register()
        VGCallsMediaShared.register()
        VGSecurityShared.register()
        VGNetworkSpoofShared.register()
        VGProfileExportShared.register()
        // W5-SG: Swiftgram-parity features (settings, NSE flag, TelegramCore points).
        VGExtrasShared.register()
    }
}
