import Foundation

/// Entry point of VGRegDate, «Дата регистрации» (owner's decision 2026-11-01): when an account was
/// created, in the profile of every user and bot. Swiftgram's layers in Vengram's architecture:
///
/// | Swiftgram | here |
/// |---|---|
/// | `SGRegDateScheme` | `Model/VGRegDateModel.swift` (contract), `Store/VGRegDateStore.swift` |
/// | `SGAPI` regdate | `Remote/VGRegDateAPI.swift` (no address: off), `Remote/VGRegDateRemoteResponse.swift` |
/// | `SGAPIToken`, `SGDeviceToken` | none: no web-app token, no DeviceCheck / App Attest |
/// | `SGRegDate` (cache + request) | `Provider/VGRegDate.swift`, `Evidence/VGRegDateEvidenceCollector.swift` |
/// | the estimate (server side in Swiftgram) | `Estimate/VGRegDateResolver.swift` (by ID, on the device) |
/// | `SGPeerInfoRows` | `Profile/VGRegDateProfileRow.swift` |
public enum VGRegDateModule {
    /// Declares the settings, the menu row, the profile row and the migration. Called once on the main
    /// thread from `VGFeatures.registerAll()`, before `VGHookRegistry.freeze()`.
    public static func register() {
        VGRegDateSettings.declare()
        VGRegDateMenu.register()
        VGRegDateProfileRow.register()
        VGRegDateMigration.register()
    }
}
