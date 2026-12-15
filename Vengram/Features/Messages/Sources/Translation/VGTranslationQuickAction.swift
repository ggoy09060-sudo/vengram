import Foundation
import VGCore
import VGFeaturesShared

/// The zone's button of «Кнопки быстрого доступа» in a chat (W2-5's `VGQuickActions`):
/// «Переводить перед отправкой» as a switch.
enum VGTranslationQuickAction {
    static func register() {
        VGQuickActions.actions.register(VGQuickAction(
            id: VGQuickActionIds.translateBeforeSend,
            order: 600,
            title: { VGStrings.Translation.Menu.beforeSending },
            iconName: "Chat/Context Menu/Translate",
            isOn: { _ in
                return VGMessagesSettings.translateBeforeSending.value
            },
            perform: { _ in
                VGMessagesSettings.translateBeforeSending.set(!VGMessagesSettings.translateBeforeSending.value)
            }
        ))
    }
}
