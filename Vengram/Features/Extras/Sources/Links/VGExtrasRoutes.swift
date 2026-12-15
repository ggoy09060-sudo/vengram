import Foundation
import Display
import AccountContext
import VGCore
import VGHooks

/// Shortcut links (Swiftgram's `tg://sg/…` routes, the ones a user has a use for):
/// `vengram://contacts` (also `gg://contacts`) opens the contacts, `vengram://ios_settings` the
/// app's page in the iOS Settings. Handy for Shortcuts and widgets. `vengram://settings` (the menu)
/// is VGSettingsUI's own.
enum VGExtrasRoutes {
    static func register() {
        VGLifecycleHooks.openURL.register({ url, context, _ in
            guard let scheme = url.scheme?.lowercased(), scheme == "vengram" || scheme == "gg" else {
                return false
            }
            switch url.host?.lowercased() ?? "" {
            case "contacts":
                guard let rootController = context.sharedContext.mainWindow?.viewController as? TelegramRootControllerInterface else {
                    return false
                }
                rootController.openContacts()
                return true
            case "ios_settings", "iossettings":
                context.sharedContext.applicationBindings.openSettings()
                return true
            default:
                return false
            }
        }, order: 900)
    }
}
