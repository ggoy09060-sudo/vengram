import Foundation
import Security
import VGCore

/// Settings of «Шифрование». The passwords themselves are never here: they live in the Keychain
/// (`VGEncryptionKeychain`), so export, import and «Reset all» never see them.
public enum VGEncryptionSettings {
    /// Encrypted messages are decrypted in chats and chat lists, and the chat menus offer the feature.
    public static let enabled = VGSetting<Bool>("encryption.enabled", default: false)
    /// Chats (`PeerId.toInt64()` as a string) whose outgoing text messages are encrypted automatically.
    public static let autoEncryptPeers = VGAccountSetting<[String: Bool]>("encryption.autoEncryptPeers", default: [:])
    /// Darkgram's default password (0000) is tried for DGE1 messages of chats without a password.
    public static let darkgramDefault = VGSetting<Bool>("encryption.darkgramDefault", default: true)

    static func declare() {
        let _ = VGEncryptionSettings.enabled
        let _ = VGEncryptionSettings.autoEncryptPeers
        let _ = VGEncryptionSettings.darkgramDefault
    }

    static func autoEncrypts(account: VGAccountID, peerKey: Int64) -> Bool {
        return VGEncryptionSettings.autoEncryptPeers.value(for: account)[String(peerKey)] ?? false
    }

    static func setAutoEncrypts(_ value: Bool, account: VGAccountID, peerKey: Int64) {
        var peers = VGEncryptionSettings.autoEncryptPeers.value(for: account)
        if value {
            peers[String(peerKey)] = true
        } else {
            peers.removeValue(forKey: String(peerKey))
        }
        VGEncryptionSettings.autoEncryptPeers.set(peers, for: account)
    }
}

/// A chat's password and the salt this device writes with. Kept in the Keychain, this device only.
struct VGEncryptionSecret: Codable, Equatable {
    let password: String
    let salt: Data
}

/// Per-chat secrets in the Keychain (`kSecClassGenericPassword`, service `org.vengram.encryption`,
/// account `<accountId>.<peerId>`), cached in memory: the message layout asks for them on every pass.
final class VGEncryptionKeychain {
    static let shared = VGEncryptionKeychain()

    private let service = "org.vengram.encryption"
    private let lock = NSLock()
    private var cache: [String: VGEncryptionSecret?] = [:]

    private func itemAccount(_ account: VGAccountID, _ peerKey: Int64) -> String {
        return "\(account.rawValue).\(peerKey)"
    }

    func secret(account: VGAccountID, peerKey: Int64) -> VGEncryptionSecret? {
        let item = self.itemAccount(account, peerKey)
        self.lock.lock()
        if let cached = self.cache[item] {
            self.lock.unlock()
            return cached
        }
        self.lock.unlock()

        var result: AnyObject?
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: self.service,
            kSecAttrAccount as String: item,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        var secret: VGEncryptionSecret?
        if status == errSecSuccess, let data = result as? Data {
            secret = try? JSONDecoder().decode(VGEncryptionSecret.self, from: data)
        } else if status != errSecItemNotFound {
            VGLog.warning("encryption", "keychain read failed: \(status)")
        }
        self.lock.lock()
        self.cache[item] = .some(secret)
        self.lock.unlock()
        return secret
    }

    /// Sets the chat's password (a new salt is made for this device), or removes it with nil / empty.
    @discardableResult
    func setPassword(_ password: String?, account: VGAccountID, peerKey: Int64) -> Bool {
        let item = self.itemAccount(account, peerKey)
        let base: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: self.service,
            kSecAttrAccount as String: item
        ]
        SecItemDelete(base as CFDictionary)
        var stored: VGEncryptionSecret?
        if let password, !password.isEmpty {
            guard let salt = try? VGEncryptionCrypto.randomSalt(), let data = try? JSONEncoder().encode(VGEncryptionSecret(password: password, salt: salt)) else {
                return false
            }
            var add = base
            add[kSecValueData as String] = data
            add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
            let status = SecItemAdd(add as CFDictionary, nil)
            if status != errSecSuccess {
                VGLog.warning("encryption", "keychain add failed: \(status)")
                return false
            }
            stored = VGEncryptionSecret(password: password, salt: salt)
        }
        self.lock.lock()
        self.cache[item] = .some(stored)
        self.lock.unlock()
        VGEncryptionDisplayCache.shared.removeAll()
        return true
    }
}

/// Decrypted texts by message text, so a bubble laid out again does not run PBKDF2 / GCM again.
final class VGEncryptionDisplayCache {
    static let shared = VGEncryptionDisplayCache()

    private let lock = NSLock()
    private var values: [String: String?] = [:]

    func value(for key: String) -> String?? {
        self.lock.lock()
        defer {
            self.lock.unlock()
        }
        return self.values[key]
    }

    func set(_ value: String?, for key: String) {
        self.lock.lock()
        if self.values.count > 2000 {
            self.values.removeAll()
        }
        self.values[key] = .some(value)
        self.lock.unlock()
    }

    func removeAll() {
        self.lock.lock()
        self.values.removeAll()
        self.lock.unlock()
    }
}
