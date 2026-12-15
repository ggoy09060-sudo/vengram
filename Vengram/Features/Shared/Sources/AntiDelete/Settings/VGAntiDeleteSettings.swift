import Foundation
import VGCore

/// Every setting of anti-delete, edit history, local edits and bookmarks, declared once.
/// What the notification service reads (capture) is `.appGroup` + `.extensions`, or an account
/// setting with `.extensions`; the rest is app-only.
public enum VGAntiDeleteSettings {
    // MARK: Capture (read by the notification service too)

    /// Keep messages other people (or the server) deleted.
    public static let enabled = VGSetting<Bool>("antiDelete.enabled", default: false, scope: .appGroup, flags: [.extensions])
    /// Keep one's own outgoing messages deleted «for everyone» (here or on another device).
    public static let keepOwn = VGSetting<Bool>("antiDelete.keepOwn", default: false, scope: .appGroup, flags: [.extensions])
    /// Keep incoming self-destructing messages (timers, view-once) when the timer fires.
    public static let keepSelfDestructing = VGSetting<Bool>("antiDelete.keepSelfDestructing", default: false, scope: .appGroup, flags: [.extensions])
    /// Apply all of the above to secret chats as well.
    public static let secretChats = VGSetting<Bool>("antiDelete.secretChats", default: false, scope: .appGroup, flags: [.extensions])
    /// Keep previous versions of edited messages.
    public static let editHistory = VGSetting<Bool>("antiDelete.editHistory", default: false, scope: .appGroup, flags: [.extensions])
    public static let excludeGroups = VGSetting<Bool>("antiDelete.excludeGroups", default: false, scope: .appGroup, flags: [.extensions])
    public static let excludeBots = VGSetting<Bool>("antiDelete.excludeBots", default: false, scope: .appGroup, flags: [.extensions])
    public static let excludeChannels = VGSetting<Bool>("antiDelete.excludeChannels", default: false, scope: .appGroup, flags: [.extensions])
    /// Excluded chats still keep previous versions of edited messages.
    public static let editsInExclusions = VGSetting<Bool>("antiDelete.editsInExclusions", default: false, scope: .appGroup, flags: [.extensions])

    /// Chats excluded by hand (the whole PeerId; a secret chat follows its user).
    public static let excludedPeers = VGAccountSetting<Set<VGPeerKey>>("antiDelete.excludedPeers", default: [], flags: [.extensions])
    /// Folders whose chats are excluded (folder ids of this account).
    public static let excludedFolders = VGAccountSetting<Set<Int32>>("antiDelete.excludedFolders", default: [])
    /// The chats of `excludedFolders`, kept up to date by the app while the account runs
    /// (folders change, chats move). Derived data: not exported, recomputed after a reset.
    public static let excludedFolderPeers = VGAccountSetting<Set<VGPeerKey>>("antiDelete.excludedFolderPeers", default: [], flags: [.extensions, .noExport])

    // MARK: App only

    /// Keep a copy of the media of deleted messages (not for secret chats).
    public static let keepMedia = VGSetting<Bool>("antiDelete.keepMedia", default: false)
    /// Transparency of deleted messages, percent 0…80.
    public static let transparency = VGSetting<Double>("antiDelete.transparency", default: 45.0)
    /// Previous versions are shown under the text (otherwise only in «История правок»).
    public static let editHistoryInline = VGSetting<Bool>("antiDelete.editHistoryInline", default: false)
    /// Transparency of the previous versions shown under the text, percent 0…80.
    public static let versionsTransparency = VGSetting<Double>("antiDelete.versionsTransparency", default: 45.0)
    /// «Изменить локально» in the message menu.
    public static let localEdit = VGSetting<Bool>("antiDelete.localEdit", default: false)
    /// `VGAntiDeleteRetention` raw value.
    public static let autoClear = VGSetting<String>("antiDelete.autoClear", default: VGAntiDeleteRetention.never.rawValue)

    /// The old client's archive was imported into this account.
    public static let legacyImportDone = VGAccountSetting<Bool>("antiDelete.legacyImportDone", default: false, flags: [.noExport])

    public static let transparencyRange: ClosedRange<Double> = 0.0 ... 80.0

    static func declare() {
        let _ = VGAntiDeleteSettings.enabled
        let _ = VGAntiDeleteSettings.keepOwn
        let _ = VGAntiDeleteSettings.keepSelfDestructing
        let _ = VGAntiDeleteSettings.secretChats
        let _ = VGAntiDeleteSettings.editHistory
        let _ = VGAntiDeleteSettings.excludeGroups
        let _ = VGAntiDeleteSettings.excludeBots
        let _ = VGAntiDeleteSettings.excludeChannels
        let _ = VGAntiDeleteSettings.editsInExclusions
        let _ = VGAntiDeleteSettings.excludedPeers
        let _ = VGAntiDeleteSettings.excludedFolders
        let _ = VGAntiDeleteSettings.excludedFolderPeers
        let _ = VGAntiDeleteSettings.keepMedia
        let _ = VGAntiDeleteSettings.transparency
        let _ = VGAntiDeleteSettings.editHistoryInline
        let _ = VGAntiDeleteSettings.versionsTransparency
        let _ = VGAntiDeleteSettings.localEdit
        let _ = VGAntiDeleteSettings.autoClear
        let _ = VGAntiDeleteSettings.legacyImportDone
        let _ = VGBookmarkSettings.enabled
    }

    /// Alpha of a deleted message from the transparency percent (clamped like the slider).
    public static func alpha(forTransparency value: Double) -> CGFloat {
        let clamped = min(VGAntiDeleteSettings.transparencyRange.upperBound, max(VGAntiDeleteSettings.transparencyRange.lowerBound, value))
        return CGFloat(1.0 - clamped / 100.0)
    }
}

public enum VGBookmarkSettings {
    /// «Закладка» in the message menu, the marker on the bubble and the row under the chat search.
    public static let enabled = VGSetting<Bool>("bookmarks.enabled", default: false)
}
