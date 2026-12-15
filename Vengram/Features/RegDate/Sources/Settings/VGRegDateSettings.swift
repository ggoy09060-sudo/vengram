import Foundation
import VGCore

extension VGRegDateStoredEntry: VGSettingValue {}
extension VGRegDateRemoteEntry: VGSettingValue {}

/// Settings and caches of «Дата регистрации».
enum VGRegDateSettings {
    /// The row in profiles. On by default, like Swiftgram's `showRegDate` (owner's decision 2026-11-01).
    static let show = VGSetting<Bool>("regDate.show", default: true)

    /// What this account found on the device, by user (`VGPeerKey.stringValue`): Telegram's month and
    /// the earliest trace. Account scope: it was learned through this account's data and leaves with
    /// it. A cache — not exported; bounded by `VGRegDateStore.evidenceLimit`.
    static let evidence = VGAccountSetting<[String: VGRegDateStoredEntry]>("regDate.evidence", default: [:], flags: [.noExport])

    /// Answers of a remote service by user (`VGPeerKey.stringValue`), and the old client's
    /// `regDateCache`. Global: an answer depends on the ID only. Not exported; bounded by
    /// `VGRegDateStore.remoteLimit`.
    static let remote = VGSetting<[String: VGRegDateRemoteEntry]>("regDate.remote", default: [:], flags: [.noExport])

    static func declare() {
        let _ = VGRegDateSettings.show
        let _ = VGRegDateSettings.evidence
        let _ = VGRegDateSettings.remote
    }
}
