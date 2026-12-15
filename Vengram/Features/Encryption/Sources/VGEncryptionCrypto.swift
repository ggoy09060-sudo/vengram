import Foundation
import CommonCrypto
import CryptoKit
import Security

/// The envelope of an encrypted message.
///
/// Vengram's own format, `VGE1.<base64url>`:
///     salt (16) ‖ nonce (12) ‖ AES-256-GCM ciphertext ‖ tag (16)
/// The key is PBKDF2-HMAC-SHA512(password, salt, 100 000 rounds), first 32 bytes. The salt is fixed per
/// chat on the sending side, so a receiver derives one key per sender and caches it; the nonce is new for
/// every message. GCM authenticates the text: a wrong password or a changed message never decrypts to
/// garbage.
///
/// Darkgram's format (`DGE1`, hex, AES-256-CBC + PKCS#7, the same PBKDF2) is read too, so chats that used
/// Darkgram stay readable; Vengram never writes it (CBC without a MAC is not authenticated).
enum VGEncryptionCrypto {
    static let prefix = "VGE1."
    static let rounds: UInt32 = 100_000
    private static let saltLength = 16
    private static let nonceLength = 12
    private static let tagLength = 16

    enum Failure: Error {
        case notEnvelope
        case wrongPassword
        case keyDerivation
        case random
    }

    // MARK: Keys

    private static let cacheLock = NSLock()
    private static var keyCache: [String: SymmetricKey] = [:]

    static func randomSalt() throws -> Data {
        return try VGEncryptionCrypto.randomBytes(VGEncryptionCrypto.saltLength)
    }

    static func randomBytes(_ count: Int) throws -> Data {
        var data = Data(count: count)
        let status = data.withUnsafeMutableBytes { buffer -> OSStatus in
            guard let base = buffer.baseAddress else {
                return errSecAllocate
            }
            return SecRandomCopyBytes(kSecRandomDefault, count, base)
        }
        if status != errSecSuccess {
            throw Failure.random
        }
        return data
    }

    /// PBKDF2-HMAC-SHA512, 64 bytes (the same derivation as MtProtoKit's MTPBKDF2).
    static func pbkdf2(password: String, salt: Data, rounds: UInt32) -> Data? {
        let passwordData = Array(password.utf8)
        if passwordData.isEmpty || salt.isEmpty {
            return nil
        }
        var derived = Data(count: 64)
        let status = derived.withUnsafeMutableBytes { derivedBuffer -> Int32 in
            return salt.withUnsafeBytes { saltBuffer -> Int32 in
                guard let derivedBase = derivedBuffer.bindMemory(to: UInt8.self).baseAddress, let saltBase = saltBuffer.bindMemory(to: UInt8.self).baseAddress else {
                    return Int32(kCCParamError)
                }
                return passwordData.withUnsafeBufferPointer { passwordBuffer -> Int32 in
                    return passwordBuffer.baseAddress!.withMemoryRebound(to: Int8.self, capacity: passwordData.count) { passwordBase in
                        return CCKeyDerivationPBKDF(CCPBKDFAlgorithm(kCCPBKDF2), passwordBase, passwordData.count, saltBase, salt.count, CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA512), rounds, derivedBase, 64)
                    }
                }
            }
        }
        if status != Int32(kCCSuccess) {
            return nil
        }
        return derived
    }

    private static func key(password: String, salt: Data) throws -> SymmetricKey {
        let cacheKey = salt.base64EncodedString() + "\u{0}" + password
        VGEncryptionCrypto.cacheLock.lock()
        let cached = VGEncryptionCrypto.keyCache[cacheKey]
        VGEncryptionCrypto.cacheLock.unlock()
        if let cached {
            return cached
        }
        guard let derived = VGEncryptionCrypto.pbkdf2(password: password, salt: salt, rounds: VGEncryptionCrypto.rounds) else {
            throw Failure.keyDerivation
        }
        let key = SymmetricKey(data: derived.prefix(32))
        VGEncryptionCrypto.cacheLock.lock()
        if VGEncryptionCrypto.keyCache.count > 256 {
            VGEncryptionCrypto.keyCache.removeAll()
        }
        VGEncryptionCrypto.keyCache[cacheKey] = key
        VGEncryptionCrypto.cacheLock.unlock()
        return key
    }

    // MARK: Vengram format

    static func encrypt(_ text: String, password: String, salt: Data) throws -> String {
        let key = try VGEncryptionCrypto.key(password: password, salt: salt)
        let sealed = try AES.GCM.seal(Data(text.utf8), using: key)
        var envelope = Data()
        envelope.append(salt)
        envelope.append(contentsOf: sealed.nonce)
        envelope.append(sealed.ciphertext)
        envelope.append(sealed.tag)
        return VGEncryptionCrypto.prefix + VGEncryptionCrypto.base64URL(envelope)
    }

    /// True when `text` is an envelope of either format (it may still need the right password).
    static func isEnvelope(_ text: String) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.hasPrefix(VGEncryptionCrypto.prefix) || VGEncryptionCrypto.looksLikeDarkgram(trimmed)
    }

    static func decrypt(_ text: String, password: String) throws -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasPrefix(VGEncryptionCrypto.prefix) {
            guard let envelope = VGEncryptionCrypto.dataFromBase64URL(String(trimmed.dropFirst(VGEncryptionCrypto.prefix.count))) else {
                throw Failure.notEnvelope
            }
            let minimum = VGEncryptionCrypto.saltLength + VGEncryptionCrypto.nonceLength + VGEncryptionCrypto.tagLength
            guard envelope.count >= minimum else {
                throw Failure.notEnvelope
            }
            let bytes = [UInt8](envelope)
            let salt = Data(bytes[0 ..< VGEncryptionCrypto.saltLength])
            let nonceEnd = VGEncryptionCrypto.saltLength + VGEncryptionCrypto.nonceLength
            let nonceData = Data(bytes[VGEncryptionCrypto.saltLength ..< nonceEnd])
            let tagStart = bytes.count - VGEncryptionCrypto.tagLength
            let ciphertext = Data(bytes[nonceEnd ..< tagStart])
            let tag = Data(bytes[tagStart ..< bytes.count])
            let key = try VGEncryptionCrypto.key(password: password, salt: salt)
            do {
                let box = try AES.GCM.SealedBox(nonce: AES.GCM.Nonce(data: nonceData), ciphertext: ciphertext, tag: tag)
                let plain = try AES.GCM.open(box, using: key)
                guard let string = String(data: plain, encoding: .utf8) else {
                    throw Failure.wrongPassword
                }
                return string
            } catch {
                throw Failure.wrongPassword
            }
        }
        if VGEncryptionCrypto.looksLikeDarkgram(trimmed) {
            return try VGEncryptionCrypto.decryptDarkgram(trimmed, password: password)
        }
        throw Failure.notEnvelope
    }

    // MARK: Darkgram format (read only)

    private static let darkgramOuterMagic: [UInt8] = [0x44, 0x47, 0x45, 0x31]
    private static let darkgramInnerMagic: [UInt8] = [0x44, 0x47, 0x50, 0x31]
    /// Darkgram's default when no password was set.
    static let darkgramDefaultPassword = "0000"

    private struct DarkgramContent: Decodable {
        let text: String
    }

    private static func looksLikeDarkgram(_ text: String) -> Bool {
        guard text.count >= 96, text.count % 2 == 0, text.lowercased().hasPrefix("44474531") else {
            return false
        }
        return text.unicodeScalars.allSatisfy { scalar in
            switch scalar.value {
            case 48 ... 57, 65 ... 70, 97 ... 102:
                return true
            default:
                return false
            }
        }
    }

    private static func decryptDarkgram(_ text: String, password: String) throws -> String {
        guard let envelope = VGEncryptionCrypto.dataFromHex(text) else {
            throw Failure.notEnvelope
        }
        let bytes = [UInt8](envelope)
        let saltStart = VGEncryptionCrypto.darkgramOuterMagic.count + 1
        let ivStart = saltStart + 16
        let dataStart = ivStart + 16
        guard bytes.count >= dataStart + 16, Array(bytes[0 ..< 4]) == VGEncryptionCrypto.darkgramOuterMagic, bytes[4] == 1 else {
            throw Failure.notEnvelope
        }
        let salt = Data(bytes[saltStart ..< ivStart])
        let iv = Data(bytes[ivStart ..< dataStart])
        let ciphertext = Data(bytes[dataStart ..< bytes.count])
        guard let derived = VGEncryptionCrypto.pbkdf2(password: password, salt: salt, rounds: 100_000) else {
            throw Failure.keyDerivation
        }
        guard let padded = VGEncryptionCrypto.aesCBCDecrypt(key: derived.prefix(32), iv: iv, data: ciphertext), let padding = padded.last, padding > 0, padding <= 16, padded.count >= Int(padding) + 8 else {
            throw Failure.wrongPassword
        }
        let plain = [UInt8](padded.dropLast(Int(padding)))
        guard Array(plain[0 ..< 4]) == VGEncryptionCrypto.darkgramInnerMagic else {
            throw Failure.wrongPassword
        }
        let length = Int(UInt32(plain[4]) << 24 | UInt32(plain[5]) << 16 | UInt32(plain[6]) << 8 | UInt32(plain[7]))
        guard plain.count >= 8 + length else {
            throw Failure.wrongPassword
        }
        guard let content = try? JSONDecoder().decode(DarkgramContent.self, from: Data(plain[8 ..< 8 + length])) else {
            throw Failure.wrongPassword
        }
        return content.text
    }

    private static func aesCBCDecrypt(key: Data, iv: Data, data: Data) -> Data? {
        var output = Data(count: data.count)
        var produced = 0
        let status = output.withUnsafeMutableBytes { outBuffer -> Int32 in
            return data.withUnsafeBytes { inBuffer -> Int32 in
                return key.withUnsafeBytes { keyBuffer -> Int32 in
                    return iv.withUnsafeBytes { ivBuffer -> Int32 in
                        return CCCrypt(CCOperation(kCCDecrypt), CCAlgorithm(kCCAlgorithmAES), 0, keyBuffer.baseAddress, key.count, ivBuffer.baseAddress, inBuffer.baseAddress, data.count, outBuffer.baseAddress, data.count, &produced)
                    }
                }
            }
        }
        if status != Int32(kCCSuccess) || produced != data.count {
            return nil
        }
        return output
    }

    // MARK: Encoding

    static func base64URL(_ data: Data) -> String {
        return data.base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
    }

    static func dataFromBase64URL(_ string: String) -> Data? {
        var base64 = string.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        while base64.count % 4 != 0 {
            base64.append("=")
        }
        return Data(base64Encoded: base64)
    }

    private static func dataFromHex(_ string: String) -> Data? {
        var data = Data(capacity: string.count / 2)
        var index = string.startIndex
        while index < string.endIndex {
            let next = string.index(index, offsetBy: 2)
            guard let value = UInt8(string[index ..< next], radix: 16) else {
                return nil
            }
            data.append(value)
            index = next
        }
        return data
    }
}
