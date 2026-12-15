import Foundation
import SwiftSignalKit

/// Where a non-account setting is stored.
/// - `global`: `<appGroup>/vengram/settings/global.json`, read by the app only.
/// - `appGroup`: `<appGroup>/vengram/settings/shared.json`, small, read by the app and the
///   extensions (declare such settings in VGFeaturesShared with `.extensions`).
/// Account-scoped settings are `VGAccountSetting`.
public enum VGSettingScope: Equatable {
    case global
    case appGroup
}

public struct VGSettingFlags: OptionSet {
    public let rawValue: Int

    public init(rawValue: Int) {
        self.rawValue = rawValue
    }

    /// Secrets, hashes, tokens and internal state: never exported, imported or reset by
    /// "Reset all". The owning feature manages them.
    public static let noExport = VGSettingFlags(rawValue: 1 << 0)
    /// Read by the notification service / share extensions. Requires `.appGroup` scope or an
    /// account setting, and a declaration in VGFeaturesShared (linked into the extensions).
    public static let extensions = VGSettingFlags(rawValue: 1 << 1)
    /// The menu shows the localized "Restart required" footer after a change.
    public static let requiresRestart = VGSettingFlags(rawValue: 1 << 2)
}

/// What the store needs from any setting, without knowing its value type.
protocol VGAnySettingDescriptor: AnyObject {
    var key: String { get }
    var storageKind: VGSettingStorageKind { get }
    var flags: VGSettingFlags { get }

    /// Applies a stored JSON fragment (`nil`: absent, read the default). True when the value changed.
    func applyStored(_ fragment: Data?, account: VGAccountID?) -> Bool
    /// The value to write, or nil when it equals the default (the key is then dropped from the file).
    func storageFragment(account: VGAccountID?) -> Data?
    /// The current value, always encoded (export, diff display).
    func currentFragment(account: VGAccountID?) -> Data?
    /// Decodes an imported fragment; nil when it does not fit the type.
    func importCandidate(_ fragment: Data, account: VGAccountID?) -> VGSettingImportCandidate?
    /// Writes through the normal path (signals, persistence).
    func applyImported(_ fragment: Data, account: VGAccountID?)
    func resetValue(account: VGAccountID?)
    func dropAccount(_ account: VGAccountID)
    #if DEBUG
    var debugWasRead: Bool { get }
    #endif
}

enum VGSettingStorageKind: Equatable {
    case global
    case appGroup
    case account
}

struct VGSettingImportCandidate {
    let isChange: Bool
    let oldText: String
    let newText: String
    let canonicalFragment: Data
}

/// A global or App Group setting.
///
/// Declare it once, as a `static let` in the feature's enum, and touch every declaration from the
/// module's `register()` so the registry knows it before export, search and migrations:
///
///     enum GhostModeSettings {
///         static let hideReadReceipts = VGSetting<Bool>("ghostMode.hideReadReceipts", default: false)
///     }
///
/// `value` is the hot path: an uncontended lock and a copy of the value.
public final class VGSetting<Value: VGSettingValue> {
    public let key: String
    public let defaultValue: Value
    public let scope: VGSettingScope
    public let flags: VGSettingFlags

    let cell: VGValueCell<Value>

    public init(_ key: String, default defaultValue: Value, scope: VGSettingScope = .global, flags: VGSettingFlags = []) {
        self.key = key
        self.defaultValue = defaultValue
        self.scope = scope
        self.flags = flags
        self.cell = VGValueCell(defaultValue)

        assert(VGSettingsStore.isValidKey(key), "Setting key must be <feature>.<key> in camelCase: \(key)")
        assert(!flags.contains(.extensions) || scope == .appGroup, "\(key): .extensions needs scope .appGroup")
        VGSettingsStore.shared.register(self)
    }

    /// Current value. Safe on any thread; the hot path.
    public var value: Value {
        #if DEBUG
        if VGSettingsStore.debugIsExtensionProcess && !self.flags.contains(.extensions) {
            VGSettingsStore.shared.debugNoteExtensionRead(key: self.key)
        }
        return self.cell.currentMarkingRead
        #else
        return self.cell.current
        #endif
    }

    public func set(_ value: Value) {
        guard VGSettingsStore.shared.canWrite(key: self.key) else {
            return
        }
        if self.cell.update(value) {
            VGSettingsStore.shared.didChange(self, account: nil)
        }
    }

    public func reset() {
        self.set(self.defaultValue)
    }

    public var isDefault: Bool {
        return self.cell.current == self.defaultValue
    }

    /// The current value first, then every distinct change. Delivered on the writer's thread.
    public var signal: Signal<Value, NoError> {
        return self.cell.signal()
    }
}

extension VGSetting: VGAnySettingDescriptor {
    var storageKind: VGSettingStorageKind {
        switch self.scope {
        case .global:
            return .global
        case .appGroup:
            return .appGroup
        }
    }

    func applyStored(_ fragment: Data?, account: VGAccountID?) -> Bool {
        return self.cell.update(VGSettingDecoding.value(fragment, default: self.defaultValue, key: self.key))
    }

    func storageFragment(account: VGAccountID?) -> Data? {
        let current = self.cell.current
        if current == self.defaultValue {
            return nil
        }
        return VGSettingCodec.encode(current)
    }

    func currentFragment(account: VGAccountID?) -> Data? {
        return VGSettingCodec.encode(self.cell.current)
    }

    func importCandidate(_ fragment: Data, account: VGAccountID?) -> VGSettingImportCandidate? {
        return VGSettingDecoding.importCandidate(fragment, current: self.cell.current)
    }

    func applyImported(_ fragment: Data, account: VGAccountID?) {
        guard let value = VGSettingCodec.decode(Value.self, from: fragment) else {
            return
        }
        self.set(value)
    }

    func resetValue(account: VGAccountID?) {
        self.reset()
    }

    func dropAccount(_ account: VGAccountID) {
    }

    #if DEBUG
    var debugWasRead: Bool {
        return self.cell.debugWasRead
    }
    #endif
}

/// A setting with one value per Telegram account, stored in the account's own directory
/// (`<account.basePath>/vengram/settings.json`), so it leaves together with the account.
/// Exceptions, archives, bookmarks and per-account substitutions belong here.
public final class VGAccountSetting<Value: VGSettingValue> {
    public let key: String
    public let defaultValue: Value
    public let flags: VGSettingFlags

    let cell: VGAccountValueCell<Value>

    public init(_ key: String, default defaultValue: Value, flags: VGSettingFlags = []) {
        self.key = key
        self.defaultValue = defaultValue
        self.flags = flags
        self.cell = VGAccountValueCell(defaultValue: defaultValue)

        assert(VGSettingsStore.isValidKey(key), "Setting key must be <feature>.<key> in camelCase: \(key)")
        VGSettingsStore.shared.register(self)
    }

    /// Value for an account; the default for accounts that are not registered. The hot path.
    public func value(for account: VGAccountID) -> Value {
        #if DEBUG
        if VGSettingsStore.debugIsExtensionProcess && !self.flags.contains(.extensions) {
            VGSettingsStore.shared.debugNoteExtensionRead(key: self.key)
        }
        return self.cell.currentMarkingRead(for: account)
        #else
        return self.cell.current(for: account)
        #endif
    }

    public func set(_ value: Value, for account: VGAccountID) {
        guard VGSettingsStore.shared.canWrite(key: self.key) else {
            return
        }
        guard VGSettingsStore.shared.isAccountRegistered(account) else {
            VGLog.warning("settings", "\(self.key): write for an account that is not registered")
            return
        }
        if self.cell.update(value, for: account) {
            VGSettingsStore.shared.didChange(self, account: account)
        }
    }

    public func reset(for account: VGAccountID) {
        self.set(self.defaultValue, for: account)
    }

    public func isDefault(for account: VGAccountID) -> Bool {
        return self.cell.current(for: account) == self.defaultValue
    }

    /// The account's current value first, then every distinct change.
    public func signal(for account: VGAccountID) -> Signal<Value, NoError> {
        return self.cell.signal(for: account)
    }
}

extension VGAccountSetting: VGAnySettingDescriptor {
    var storageKind: VGSettingStorageKind {
        return .account
    }

    func applyStored(_ fragment: Data?, account: VGAccountID?) -> Bool {
        guard let account = account else {
            return false
        }
        let value = VGSettingDecoding.value(fragment, default: self.defaultValue, key: self.key)
        return self.cell.update(value, for: account)
    }

    func storageFragment(account: VGAccountID?) -> Data? {
        guard let account = account else {
            return nil
        }
        let current = self.cell.current(for: account)
        if current == self.defaultValue {
            return nil
        }
        return VGSettingCodec.encode(current)
    }

    func currentFragment(account: VGAccountID?) -> Data? {
        guard let account = account else {
            return nil
        }
        return VGSettingCodec.encode(self.cell.current(for: account))
    }

    func importCandidate(_ fragment: Data, account: VGAccountID?) -> VGSettingImportCandidate? {
        guard let account = account else {
            return nil
        }
        return VGSettingDecoding.importCandidate(fragment, current: self.cell.current(for: account))
    }

    func applyImported(_ fragment: Data, account: VGAccountID?) {
        guard let account = account, let value = VGSettingCodec.decode(Value.self, from: fragment) else {
            return
        }
        self.set(value, for: account)
    }

    func resetValue(account: VGAccountID?) {
        guard let account = account else {
            return
        }
        self.reset(for: account)
    }

    func dropAccount(_ account: VGAccountID) {
        self.cell.update(nil, for: account)
    }

    #if DEBUG
    var debugWasRead: Bool {
        return self.cell.debugWasRead
    }
    #endif
}

enum VGSettingDecoding {
    static func value<Value: VGSettingValue>(_ fragment: Data?, default defaultValue: Value, key: String) -> Value {
        guard let fragment = fragment else {
            return defaultValue
        }
        if let value = VGSettingCodec.decode(Value.self, from: fragment) {
            return value
        }
        // A stored value of another type (the declaration changed): read the default. The stored
        // fragment stays in the file until the setting is written again.
        VGLog.warning("settings", "\(key): stored value does not match the declared type")
        return defaultValue
    }

    static func importCandidate<Value: VGSettingValue>(_ fragment: Data, current: Value) -> VGSettingImportCandidate? {
        guard let newValue = VGSettingCodec.decode(Value.self, from: fragment) else {
            return nil
        }
        guard let canonical = VGSettingCodec.encode(newValue) else {
            return nil
        }
        return VGSettingImportCandidate(
            isChange: newValue != current,
            oldText: VGSettingCodec.text(VGSettingCodec.encode(current)),
            newText: VGSettingCodec.text(canonical),
            canonicalFragment: canonical
        )
    }
}
