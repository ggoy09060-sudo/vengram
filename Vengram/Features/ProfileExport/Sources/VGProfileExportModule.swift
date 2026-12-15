import Foundation
import SwiftSignalKit
import VGCore

/// Entry point of the VGProfileExport feature module (W4-1): the GCONNECT nick badge, fake gifts,
/// local stars and local premium, chat export.
public enum VGProfileExportModule {
    private static var fakeGiftsDisposable: Disposable?

    /// Declares settings, menu rows, hook handlers and migrations. Called once on the main
    /// thread from `VGFeatures.registerAll()`, before `VGHookRegistry.freeze()`.
    public static func register() {
        assert(Thread.isMainThread)
        VGNickBadgeSettings.declare()
        VGFakeGiftsSettings.declare()
        VGLocalStars.declare()
        VGChatExportSettings.declare()
        VGFakeGiftsLegacy.registerMigrations()

        // Vengram: Ghostgram's nick badges come from its server (badges.gconnect.cc) and are not
        // switched on; with no provider the badge slot stays empty everywhere.

        // Fake gifts: the profile's list, the gift screen's menu, the store per account.
        VGFakeGiftsHooks.register()
        VGFakeGiftsMenu.register()
        VGProfileExportModule.fakeGiftsDisposable = (VGFakeGiftsSettings.isEnabled.signal
        |> distinctUntilChanged).start(next: { enabled in
            VGFakeGiftsStore.shared.setEnabled(enabled)
        })
        // Local stars: the Stars balance shown on this device (same tab, own section).
        VGLocalStars.register()
        // «Локальный премиум» was removed (owner 2026-11-09): its per-account settings go once.
        VGMigrations.registerAccount(id: "localPremium.removed.v1") { _, account in
            VGRetiredSettings.remove(prefixes: ["localPremium."], account: account)
        }

        // Chat export: entry points; temporary trees of old jobs are removed off the main thread.
        VGChatExportMenu.register()
        VGChatExportManager.shared.removeStaleJobs()
    }
}
