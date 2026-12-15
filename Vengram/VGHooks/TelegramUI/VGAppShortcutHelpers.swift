// Compiled into TelegramUI (filegroup //Vengram/VGHooks:TelegramUIHookSources): call-site helpers
// of `VGAppShortcutHooks` (home-screen quick actions, OWN1108-B item 4) in AppDelegate.

import Foundation
import UIKit
import SwiftSignalKit
import AccountContext
import VGHooks

/// iOS shows at most four quick actions on the icon.
private let vgQuickActionLimit = 4

/// GHOST hook target: AppDelegate's quick actions — the features' items of the active account go first,
/// nearest to the icon; when the total passes four, Telegram's least needed ones make room: «App Icon»
/// (Vengram ships one icon), then «New Message». Re-emits whenever a feature's list changes. Without
/// providers: Telegram's items unchanged.
func vgApplicationShortcutItems(_ items: [ApplicationShortcutItem], context: AccountContext) -> Signal<[ApplicationShortcutItem], NoError> {
    if VGAppShortcutHooks.items.isEmpty {
        return .single(items)
    }
    return VGAppShortcutHooks.itemsSignal(context: context)
    |> map { features -> [ApplicationShortcutItem] in
        if features.isEmpty {
            return items
        }
        var result: [ApplicationShortcutItem] = features.map { feature in
            return ApplicationShortcutItem(type: .vgFeature, title: feature.title, subtitle: feature.subtitle, vgFeatureItem: feature)
        }
        var rest = items
        for dropped in [ApplicationShortcutItemType.appIcon, ApplicationShortcutItemType.compose] where result.count + rest.count > vgQuickActionLimit {
            rest.removeAll(where: { $0.type == dropped })
        }
        result.append(contentsOf: rest)
        return Array(result.prefix(vgQuickActionLimit))
    }
}

/// GHOST hook target: `AppDelegate.handleShortcutItem` — a feature's quick action. Announced at once (a
/// cold launch has no account yet), performed with the first authorized context and not held behind the
/// passcode lock: the actions only take away what the app reveals (ghost mode). False = Telegram's own.
func vgHandleFeatureShortcutItem(_ shortcutItem: UIApplicationShortcutItem, authorizedContext: Signal<AuthorizedApplicationContext?, NoError>, completionHandler: @escaping (Bool) -> Void) -> Bool {
    let type = shortcutItem.type
    if !VGAppShortcutHooks.isFeatureShortcut(type) {
        return false
    }
    VGAppShortcutHooks.notifyWillPerform(type)
    let _ = (authorizedContext
    |> filter { $0 != nil }
    |> take(1)
    |> deliverOnMainQueue).start(next: { authorized in
        guard let authorized else {
            completionHandler(false)
            return
        }
        completionHandler(VGAppShortcutHooks.performFeatureShortcut(type, context: authorized.context))
    })
    return true
}
