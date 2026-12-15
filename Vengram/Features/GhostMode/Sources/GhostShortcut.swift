import Foundation
import SwiftSignalKit
import TelegramCore
import AccountContext
import VGCore
import VGHooks
import VGFeaturesShared

/// «Войти с призраком» on the app icon (OWN1108-B item 4): offered while ghost mode of the active
/// account is off, gone as soon as it is on. A tap turns ghost mode on exactly as the master switch of
/// the menu does (`VGGhostSettings.isEnabled`; everything that follows the setting follows it), and the
/// app opens as usual. On a cold launch the presence starts before the action reaches the account, so
/// "online" is held back from the tap until ghost mode is on.
enum VGGhostShortcut {
    static let enterType = "vengram.ghostMode.enter"

    static func register() {
        VGAppShortcutHooks.items.register({ context in
            let account = context.account.id.gg
            return combineLatest(VGGhostSettings.isEnabled.signal(for: account), VGLocalization.shared.languageCodeSignal)
            |> map { isEnabled, _ -> [VGAppShortcutItem] in
                if isEnabled {
                    return []
                }
                return [VGAppShortcutItem(type: VGGhostShortcut.enterType, title: VGStrings.GhostMode.Shortcut.enter, systemImageName: "eye.slash")]
            }
        })
        VGAppShortcutHooks.willPerform.register({ type in
            if type == VGGhostShortcut.enterType {
                VGGhostPresence.shared.holdForLaunchShortcut()
            }
        })
        VGAppShortcutHooks.perform.register({ type, context in
            if type != VGGhostShortcut.enterType {
                return false
            }
            let account = context.account.id.gg
            if !VGGhostSettings.isEnabled.value(for: account) {
                VGGhostSettings.isEnabled.set(true, for: account)
            }
            VGGhostPresence.shared.releaseLaunchShortcutHold()
            return true
        })
    }
}
