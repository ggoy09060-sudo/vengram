import Foundation
import VGCore

/// The part of VGGhostMode that the extensions (notification service, share) also link: the
/// settings and the policy that decides what leaves the device (read receipts, story views,
/// "typing", online, send delay). Owner: W2-1.
public enum VGGhostModeShared {
    /// Called from `VGFeaturesShared.registerForApp()` and `.registerForExtension()`; check
    /// `VGCore.environment?.process` for what only one of them needs.
    public static func register() {
        VGGhostSettings.declare()
        VGGhostCoreHandlers.register()
    }
}
