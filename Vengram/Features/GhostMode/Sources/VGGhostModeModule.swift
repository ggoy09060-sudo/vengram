import Foundation
import SwiftSignalKit
import TelegramCore
import VGCore
import VGFeaturesShared

/// Entry point of the VGGhostMode feature module. Owner: W2-1.
///
/// The decisions about what leaves the device live in `VGFeaturesShared` (`VGGhostModeShared`,
/// registered by the aggregator for the app and the extensions alike). This module is the app's
/// side: the menu, the chat-screen tracking, the explicit reads and the menu items.
public enum VGGhostModeModule {
    /// Declares settings, menu rows, hook handlers and migrations. Called once on the main
    /// thread from `VGFeatures.registerAll()`, before `VGHookRegistry.freeze()`.
    public static func register() {
        VGGhostMigrations.register()
        VGGhostMenu.register()
        VGGhostMenuItems.register()
        VGGhostChatTracking.register()
        VGGhostBlockedPeers.register()
        VGGhostTraces.register()
        VGGhostQuickActions.register()
        VGGhostShortcut.register()
        VGGhostLastSeenBadge.register()
        // AstraGram: ghost mode on a schedule, alerts when chosen people come online.
        VGGhostExtrasSettings.declare()
        VGGhostSchedule.register()
        VGGhostSchedule.registerMenu()
        VGOnlineAlerts.register()

        VGAccountHooks.accountWillBeRemoved.register({ id in
            let account = id.gg
            Queue.mainQueue().async {
                VGGhostAccounts.shared.accountWillBeRemoved(account)
                VGGhostBlockedPeers.shared.clear(account: account)
            }
        }, order: 100)

        // Throttled work on return to the app (never on every activation, never in the background):
        // the blocked lists of the accounts that hide them, and «Прочитать локально» re-applied
        // after a server reset of the read state.
        VGForegroundTaskScheduler.shared.register(id: "ghostMode.refresh", minimumInterval: 30.0 * 60.0, delay: 4.0, task: { done in
            let contexts = VGGhostAccounts.shared.contexts
            var signals: [Signal<Never, NoError>] = []
            for context in contexts {
                let account = context.account.id.gg
                if VGGhostSettings.hideBlockedMessages.value(for: account) {
                    // The current list stays in use until the new one is complete.
                    VGGhostBlockedPeers.shared.reload(context: context)
                }
                signals.append(VGGhostAccounts.reapplyLocalReads(context: context))
            }
            if signals.isEmpty {
                done()
                return EmptyDisposable
            }
            return combineLatest(signals).start(completed: {
                done()
            })
        })
    }
}
