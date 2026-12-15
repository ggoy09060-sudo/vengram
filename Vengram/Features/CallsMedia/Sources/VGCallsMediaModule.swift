import Foundation

/// Entry point of the VGCallsMedia feature module. Owner: W3-3.
public enum VGCallsMediaModule {
    /// Declares settings, menu rows, hook handlers and migrations. Called once on the main
    /// thread from `VGFeatures.registerAll()`, before `VGHookRegistry.freeze()`.
    public static func register() {
        assert(Thread.isMainThread)
        VGCallsMediaSettings.declare()
        VGCallsMediaMigrations.register()

        VGTransferTuning.register()
        VGGalleryTweaks.register()
        VGSubtitlesFeature.register()
        VGDownloadStatusViews.register()
        VGCallFeatures.register()
        VGCallsMediaMenu.register()

        // Handlers of the points that requests R1 and R2 add to VGHooks (Sources/Pending).
        VGCallsMediaPending.register()
    }
}
