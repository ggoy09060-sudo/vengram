import Foundation

/// The process VGCore runs in. Extensions only read settings and never run migrations.
public enum VGProcessKind: String {
    case app
    case notificationService
    case notificationContent
    case share
    case widget
    case intents
    case broadcastUpload
    case other

    public var isApp: Bool {
        return self == .app
    }
}

public struct VGCoreEnvironment {
    /// Path of the App Group container (`group.<base bundle id>`).
    public let appGroupPath: String
    public let process: VGProcessKind
    /// App Group of the previous Vengram installation, read by migrations. `nil` means
    /// `group.<main bundle id>`: the old app had the same bundle id.
    public let legacyAppGroupIdentifier: String?

    public init(appGroupPath: String, process: VGProcessKind, legacyAppGroupIdentifier: String? = nil) {
        self.appGroupPath = appGroupPath
        self.process = process
        self.legacyAppGroupIdentifier = legacyAppGroupIdentifier
    }

    var vengramPath: String {
        return (self.appGroupPath as NSString).appendingPathComponent("vengram")
    }

    var settingsDirectoryPath: String {
        return (self.vengramPath as NSString).appendingPathComponent("settings")
    }

    var inboxDirectoryPath: String {
        return (self.vengramPath as NSString).appendingPathComponent("inbox")
    }
}

/// Entry points called once per process from the launch path (see FOUNDATION_SPEC §2).
public enum VGCore {
    private static let lock = VGUnfairLock()
    private static var currentEnvironment: VGCoreEnvironment?

    /// The environment passed to `bootstrap`, or nil before it.
    public static var environment: VGCoreEnvironment? {
        return VGCore.lock.withLock {
            return VGCore.currentEnvironment
        }
    }

    /// Loads the settings files of this process. Call first, before any feature registers.
    public static func bootstrap(_ environment: VGCoreEnvironment) {
        let isFirst = VGCore.lock.withLock { () -> Bool in
            if VGCore.currentEnvironment != nil {
                return false
            }
            VGCore.currentEnvironment = environment
            return true
        }
        if !isFirst {
            assertionFailure("VGCore.bootstrap must be called once")
            return
        }
        VGLog.bootstrap(process: environment.process)
        VGSettingsStore.shared.bootstrap(environment)
        // Registers core.language and resolves the language before the first string is read.
        let _ = VGLocalization.shared
    }

    /// Extensions: reads the settings files again (iOS reuses an extension's process for the next
    /// request while the app goes on changing them). Call at the start of every request after the
    /// first; does nothing in the app.
    public static func reloadSettings() {
        VGSettingsStore.shared.reloadFromDisk()
    }

    /// Runs the registered one-time migrations from the old Vengram. App process only, after
    /// all modules have registered (`VGFeatures.registerAll()`).
    public static func runGlobalMigrations() {
        VGMigrations.runPending()
    }
}
