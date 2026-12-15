import Foundation
import Display
import AccountContext
import VGCore
import VGFeaturesShared

/// The zone's buttons of «Кнопки быстрого доступа» in a chat (W2-5's `VGQuickActions`): the deleted
/// and the edited messages of this chat, the same screens as the profile's «…» menu opens.
enum VGAntiDeleteQuickActions {
    static func register() {
        VGQuickActions.actions.register(VGQuickAction(
            id: VGQuickActionIds.deletedMessages,
            order: 200,
            title: { VGStrings.AntiDelete.QuickActions.deleted },
            iconName: "Chat/Context Menu/Delete",
            perform: { context in
                VGAntiDeleteQuickActions.open(.deleted, context: context)
            }
        ))
        VGQuickActions.actions.register(VGQuickAction(
            id: VGQuickActionIds.editedMessages,
            order: 300,
            title: { VGStrings.AntiDelete.QuickActions.edited },
            iconName: "Chat/Context Menu/Edit",
            perform: { context in
                VGAntiDeleteQuickActions.open(.edited, context: context)
            }
        ))
    }

    private static func open(_ kind: VGAntiDeleteLogKind, context: VGQuickActionContext) {
        guard let accountContext = context.accountContext as? AccountContext else {
            return
        }
        let screen = vgMakeAntiDeleteChatHistoryController(context: accountContext, kind: kind, peerId: context.peerId)
        if let navigationController = (context.chatController as? ViewController)?.navigationController as? NavigationController {
            navigationController.pushViewController(screen)
        } else {
            VGAntiDeleteMessageMenu.rootNavigationController(accountContext)?.pushViewController(screen)
        }
    }
}
