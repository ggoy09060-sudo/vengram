import Foundation
import SwiftSignalKit
import Postbox
import TelegramCore
import AccountContext
import VGCore
import VGHooks
import VGSettingsUI
import VGFeaturesShared
import ChatListUI

/// Entry point of the VGAntiDelete feature module. Owner: W2-2.
/// The capture itself (Postbox attributes, the index, the notification service) is registered by
/// `VGAntiDeleteShared` (VGFeaturesShared); this module adds the menu, the chat UI and the
/// background maintenance of the app.
public enum VGAntiDeleteModule {
    /// Declares settings, menu rows, hook handlers and migrations. Called once on the main
    /// thread from `VGFeatures.registerAll()`, before `VGHookRegistry.freeze()`.
    public static func register() {
        VGAntiDeleteMenu.register()
        VGAntiDeleteMigrations.register()
        VGAntiDeleteQuickActions.register()
        // TGExtra: «Удалённые истории».
        VGDeletedStories.register()

        // Bubbles of every type: transparency, status marks, the local edit, previous versions.
        VGMessageDecorationHooks.decorations.register({ decoration, context in
            VGAntiDeleteDecorations.decorate(&decoration, context)
        }, order: 100)

        // Message menu.
        VGMessageMenuHooks.items.register({ context in
            return VGAntiDeleteMessageMenu.items(context)
        })
        VGMessageMenuHooks.filter.register({ items, context in
            return VGAntiDeleteMessageMenu.filter(items, context)
        }, order: 100)

        // Profile «…».
        VGPeerInfoHooks.menuItems.register({ context in
            return VGAntiDeletePeerMenu.items(context)
        })

        // Chat list preview with the local edit; late, so a locked chat's hidden preview wins.
        VGChatListHooks.previewText.register({ row in
            return VGAntiDeleteChatList.previewText(row)
        }, order: 1000)

        // Reply to a deleted message → a quote, before the other outgoing transformers.
        VGOutgoingHooks.messages.register({ messages, context in
            VGAntiDeleteReplyQuote.transform(&messages, context: context)
        }, order: -100)
        VGChatScreenHooks.replySubject.register({ subject, request in
            VGAntiDeleteReplyQuote.warmUp(request)
            return subject
        })

        // A chat opens: archived media of its kept messages go back into the cache if it lost them.
        VGChatScreenHooks.lifecycle.register({ event, screen in
            guard case .willAppear = event, !screen.isPreview, let peerId = screen.chatLocation.peerId else {
                return
            }
            let context = screen.context
            if VGAntiDeleteAccounts.shared.count(account: context.account.id, kind: .deleted, peerId: peerId) == 0 {
                return
            }
            guard let basePath = VGAntiDeleteAccounts.shared.basePath(for: context.account.id) else {
                return
            }
            VGAntiDeleteMediaArchive.restore(postbox: context.account.postbox, basePath: basePath, peerId: peerId, completion: { restored in
                if !restored.isEmpty {
                    Queue.mainQueue().async {
                        VGMessageDecorationHooks.redraw(messageIds: restored)
                    }
                }
            })
        })

        // Excluded folders follow folder changes of every running account.
        VGLifecycleHooks.rootControllersDidLoad.register({ context, _ in
            VGAntiDeleteFolderSync.start(sharedContext: context.sharedContext)
            VGAntiDeleteModule.sharedContext = context.sharedContext
        })

        // Background work only on return to the app, throttled (VGCore scheduler).
        VGForegroundTaskScheduler.shared.register(id: "antiDelete.inbox", minimumInterval: 60.0, delay: 1.0, task: { done in
            VGAntiDeleteIndexQueue.shared.drainInbox(completion: {
                Queue.mainQueue().async {
                    done()
                }
            })
            return EmptyDisposable
        })
        VGForegroundTaskScheduler.shared.register(id: "antiDelete.autoClear", minimumInterval: 6.0 * 60.0 * 60.0, delay: 8.0, task: { done in
            return (VGAntiDeleteOperations.pruneAllAccounts()
            |> deliverOnMainQueue).start(completed: {
                done()
            })
        })
        VGForegroundTaskScheduler.shared.register(id: "antiDelete.folders", minimumInterval: 15.0 * 60.0, delay: 5.0, task: { done in
            guard let sharedContext = VGAntiDeleteModule.sharedContext else {
                done()
                return EmptyDisposable
            }
            return (VGAntiDeleteFolderSync.refreshAll(sharedContext: sharedContext)
            |> deliverOnMainQueue).start(completed: {
                done()
            })
        })
    }

    /// Set when the first account's UI is up (main thread); used by the foreground refresh.
    fileprivate static weak var sharedContext: SharedAccountContext?
}
