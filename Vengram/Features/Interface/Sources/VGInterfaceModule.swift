import Foundation

/// Entry point of the VGInterface feature module. Owner: W2-5.
public enum VGInterfaceModule {
    /// Declares settings, menu rows, hook handlers and migrations. Called once on the main
    /// thread from `VGFeatures.registerAll()`, before `VGHookRegistry.freeze()`.
    public static func register() {
        assert(Thread.isMainThread)
        InterfaceSettings.declare()
        InterfaceMigrations.register()
        // Hot paths read this snapshot; it follows every settings change from here on.
        InterfaceSnapshots.shared.start()

        VGChatListFeature.register()
        VGFoldersFeature.register()
        VGTabBarFeature.register()
        VGSettingsTabLayout.register()
        VGInputFeature.register()
        VGInputBarEditor.register()
        VGQuickButtonsFeature.register()
        VGCustomReactions.register()
        VGMessageMenuOrder.register()
        VGIconPackResolver.shared.register()
        VGIconPackStorage.shared.migrateLegacyPacksIfNeeded()
        VGIslandBadge.shared.register()
        // Handlers of points that request R4/R9 add to VGHooks (Sources/Pending).
        VGInterfacePending.register()

        InterfaceMenu.register()
    }
}
