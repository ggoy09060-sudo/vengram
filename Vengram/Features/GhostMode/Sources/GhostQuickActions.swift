import Foundation
import VGCore
import VGFeaturesShared

/// The zone's buttons of «Кнопки быстрого доступа» in a chat (W2-5's `VGQuickActions`): ghost mode
/// and delayed sending of the account, as switches. The buttons themselves are drawn by VGInterface.
enum VGGhostQuickActions {
    static func register() {
        VGQuickActions.actions.register(VGQuickAction(
            id: VGQuickActionIds.ghostMode,
            order: 100,
            title: { VGStrings.GhostMode.Menu.group },
            iconName: "Chat/Context Menu/EyeLocked",
            isOn: { context in
                return VGGhostSettings.isEnabled.value(for: context.accountID)
            },
            perform: { context in
                let account = context.accountID
                VGGhostSettings.isEnabled.set(!VGGhostSettings.isEnabled.value(for: account), for: account)
            }
        ))
        VGQuickActions.actions.register(VGQuickAction(
            id: VGQuickActionIds.sendDelay,
            order: 400,
            title: { VGStrings.Menu.Tab.Privacy.sendDelay },
            iconName: "Chat/Context Menu/Schedule",
            isOn: { context in
                return VGGhostSettings.sendDelayEnabled.value(for: context.accountID)
            },
            perform: { context in
                let account = context.accountID
                VGGhostSettings.sendDelayEnabled.set(!VGGhostSettings.sendDelayEnabled.value(for: account), for: account)
            }
        ))
    }
}
