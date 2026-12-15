import Foundation
import VGCore
import VGFeaturesShared

/// Keys of the old client (its Swiftgram layer) that map to VGExtras settings. Runs once.
enum VGExtrasMigrations {
    static func register() {
        VGMigrations.registerGlobal(id: "extras.v1") { legacy in
            // «В историю» in the share sheet: on by default there, our switch hides it.
            if let value = legacy.bool("showRepostToStoryV2") {
                if !value {
                    VGExtrasSettings.hideRepostToStory.set(true)
                }
                legacy.removeLegacyKey("showRepostToStoryV2")
            }
            legacy.removeLegacyKey("showRepostToStory")
            // A hidden key of the old client (no switch): the system share sheet everywhere.
            if let value = legacy.bool("forceSystemSharing") {
                if value {
                    VGExtrasSettings.systemShareSheet.set(true)
                }
                legacy.removeLegacyKey("forceSystemSharing")
            }
        }
        // «Скрыть поиск в таббаре» removed (owner, 2026-10-28): nothing in this Telegram puts the
        // search button next to the tab bar, the switch did nothing. Its stored value goes too.
        VGMigrations.registerGlobal(id: "extras.hideTabBarSearch.removed.v1") { _ in
            VGRetiredSettings.remove(keys: ["extras.hideTabBarSearch"])
        }
        // «Данные сообщения (JSON)» in the message menu removed (owner, 2026-10-29).
        VGMigrations.registerGlobal(id: "extras.messageJson.removed.v1") { legacy in
            VGRetiredSettings.remove(keys: ["extras.messageJson"])
            legacy.removeLegacyKey("contextShowJson")
        }
    }
}
