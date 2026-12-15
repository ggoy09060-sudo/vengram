import Foundation

/// The part of VGProfileExport that the extensions (notification service, share) also link: settings with
/// `.extensions`, NSE handlers, attribute declarations. Owner: W4-1.
public enum VGProfileExportShared {
    /// Called from `VGFeaturesShared.registerForApp()` and `.registerForExtension()`; check
    /// `VGCore.environment?.process` for what only one of them needs.
    public static func register() {
    }
}
