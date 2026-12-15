// Home-screen quick actions of the app icon (OWN1108-B, item 4): features add their own items to
// Telegram's (Search, New Message, Saved Messages, Switch Account / App Icon) and handle their taps.
// Call sites: `AppDelegate` (the `quickActionsDisposable` signal and `handleShortcutItem`).

import Foundation
import SwiftSignalKit
import AccountContext
import VGCore

/// One quick action of a feature. `type` is the `UIApplicationShortcutItem.type` it comes back with:
/// "vengram.<feature>.<action>", never one of Telegram's raw values.
public struct VGAppShortcutItem: Equatable {
    public let type: String
    public let title: String
    public let subtitle: String?
    /// SF Symbol of the icon.
    public let systemImageName: String

    public init(type: String, title: String, subtitle: String? = nil, systemImageName: String) {
        self.type = type
        self.title = title
        self.subtitle = subtitle
        self.systemImageName = systemImageName
    }
}

public enum VGAppShortcutHooks {
    /// Providers: the feature's quick actions for the active account. The signal re-emits whenever they
    /// change (the list of the icon is rebuilt each time). Items come first on the icon's menu.
    public static let items = VGHookPoint<(AccountContext) -> Signal<[VGAppShortcutItem], NoError>>("appShortcuts.items")

    /// Observers: a quick action of type `type` was tapped. Called at once, before any account context
    /// exists on a cold launch (main thread) — the place to hold back what must not happen before
    /// `perform` (e.g. going online before ghost mode is on).
    public static let willPerform = VGHookPoint<(String) -> Void>("appShortcuts.willPerform")

    /// Policy: perform a feature's quick action for the active account; `true` = handled. Main thread,
    /// once the authorized context exists; not delayed by the passcode lock.
    public static let perform = VGHookPoint<(String, AccountContext) -> Bool>("appShortcuts.perform")

    /// The features' items of an account; `[]` without providers.
    public static func itemsSignal(context: AccountContext) -> Signal<[VGAppShortcutItem], NoError> {
        if VGAppShortcutHooks.items.isEmpty {
            return .single([])
        }
        return combineLatest(VGAppShortcutHooks.items.handlers.map { $0(context) })
        |> map { lists -> [VGAppShortcutItem] in
            return lists.flatMap { $0 }
        }
    }

    /// True when `type` is a feature's quick action (not one of Telegram's).
    public static func isFeatureShortcut(_ type: String) -> Bool {
        return type.hasPrefix("vengram.")
    }

    public static func notifyWillPerform(_ type: String) {
        for handler in VGAppShortcutHooks.willPerform.handlers {
            handler(type)
        }
    }

    public static func performFeatureShortcut(_ type: String, context: AccountContext) -> Bool {
        for handler in VGAppShortcutHooks.perform.handlers {
            if handler(type, context) {
                return true
            }
        }
        return false
    }
}
