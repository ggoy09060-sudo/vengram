import Foundation
import TelegramCore
import VGCore

/// The part of VGExtras (Swiftgram-parity features, W5-SG) that the extensions also link: the
/// settings (the notification service reads `hideAccountInNotifications`) and the handlers of the
/// points compiled into TelegramCore.
public enum VGExtrasShared {
    /// Called from `VGFeaturesShared.registerForApp()` and `.registerForExtension()`.
    public static func register() {
        VGExtrasSettings.declare()

        VGExtrasCoreHooks.restrictionText.register({ text, reason, platform in
            if !VGExtrasSettings.restrictionReasonCode.value || reason.isEmpty {
                return text
            }
            return text + "\n" + reason + "-" + platform
        })

        if VGCore.environment?.process.isApp ?? false {
            VGExtrasCoreHooks.searchesPartialWords.register({
                return VGExtrasSettings.searchPartialWords.value
            })
        }
    }
}
