import Foundation
import VGAppearanceSettings

/// Entry point of the VGAppearance feature module (owner W2-4): appearance of messages, theme and
/// backgrounds, the profile's info rows and header.
///
/// One snapshot (`VGAppearanceSnapshot`) carries everything that changes the theme or the layout of
/// messages; it rebuilds the theme once per change (VGThemeHooks.invalidate). Decorations that need
/// no relayout (animated backgrounds, snowfall, screen-edge bands) follow their own settings' signals.
public enum VGAppearanceModule {
    /// Declares settings, menu rows, hook handlers and migrations. Called once on the main
    /// thread from `VGFeatures.registerAll()`, before `VGHookRegistry.freeze()`.
    public static func register() {
        assert(Thread.isMainThread)
        VGAppearanceSettings.declare()
        VGAppearanceMigration.register()

        VGFonts.register()
        VGCustomFonts.registerProvider()
        VGAppearanceTheme.register()
        VGAmoledKeyboard.register()
        VGChatMessages.register()
        VGChatDecor.register()
        VGChatListDecor.register()
        VGProfileDecor.register()
        VGAppearancePendingPoints.register()

        VGAppearanceMenu.register()
    }
}
