import Foundation
import VGCore

/// The part of VGSecurity that the extensions (notification service, share) also link: settings with
/// `.extensions`, NSE handlers, attribute declarations. Owner: W3-4.
public enum VGSecurityShared {
    /// Called from `VGFeaturesShared.registerForApp()` and `.registerForExtension()`; check
    /// `VGCore.environment?.process` for what only one of them needs.
    public static func register() {
        // Account limit (W3-4b): 100 with and without Premium, app process only.
        VGAccountLimit.register()

        // W3-4: every setting of the zone, then what the extensions need — which chats are protected
        // (push text, Siri, banners, widget). Migrations only in the app, before the feature modules.
        VGSecuritySharedSettings.declare()
        VGSecuritySettings.declare()
        VGChatProtection.register()
        if VGCore.environment?.process.isApp ?? false {
            VGSecurityMigrations.register()
        }
    }
}
