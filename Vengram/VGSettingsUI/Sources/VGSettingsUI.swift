import Foundation
import UIKit
import Display
import TelegramPresentationData
import AccountContext
import VGCore
import VGHooks

/// Entry point of the module. `VGFeatures.registerAll()` calls `register()` first, before any
/// feature registers its rows (FOUNDATION_SPEC §2, §5.4).
public enum VGSettingsUI {
    private static var isRegistered = false

    public static func register() {
        assert(Thread.isMainThread)
        if self.isRegistered {
            return
        }
        self.isRegistered = true

        // The «Vengram» row in Telegram's Settings: a section of its own right after «My Profile»
        // (owner, 2026-10-28), the standard 30 pt tile.
        VGSettingsTabHooks.rows.register(VGSettingsTabRow(
            id: "vengram.menu",
            placement: .ownSectionAfterMyProfile,
            order: 0,
            icon: { _ in
                return vgSettingsTileIcon()
            },
            title: {
                return VGStrings.Menu.title
            },
            action: { context, navigationController in
                navigationController?.pushViewController(vgMakeSettingsController(context: context))
            }
        ), order: 0)

        vgRegisterMenuSkeleton()
        vgRegisterBuiltInRows()
        vgRegisterLicensesTab()
    }

    /// Categories and tabs without rows are hidden, so nothing dead is ever reachable. The demo
    /// registration (`Demo/`) turns this on to show the whole skeleton before the features exist.
    public static var showsEmptyScreens: Bool {
        get {
            return VGMenuStorage.shared.showsEmptyTabs
        }
        set {
            VGMenuStorage.shared.showsEmptyTabs = newValue
        }
    }
}

/// Screens that live above this module in the dependency graph. Filled at launch from TelegramUI
/// (W1-2 / orchestrator, see USAGE.md). A `nil` closure hides the row that needs it.
public final class VGSettingsUIEnvironment {
    public static let shared = VGSettingsUIEnvironment()

    /// Telegram's own language screen (`SettingsUI.LocalizationListController`), linked from
    /// «Настройки Vengram › Язык»: Vengram's language follows Telegram's by default.
    public var makeTelegramLanguageController: ((AccountContext) -> ViewController)?

    private init() {
    }
}
