import Foundation
import VGCore
import VGFeaturesShared

/// Entry point of VGExtras: the Swiftgram user features Vengram did not have yet (W5-SG), written
/// as Vengram features. Settings and the TelegramCore points are in VGFeaturesShared
/// (`Sources/Extras/`, registered before this module); here — the menu and the app's handlers.
public enum VGExtrasModule {
    /// Declares menu rows and hook handlers. Called once on the main thread from
    /// `VGFeatures.registerAll()`, before `VGHookRegistry.freeze()`.
    public static func register() {
        VGExtrasMenu.register()
        VGExtrasProfileMenu.register()
        VGExtrasSelection.register()
        VGExtrasLinks.register()
        VGExtrasAutolock.register()
        VGExtrasRoutes.register()
        VGExtrasMigrations.register()
    }
}
