import Foundation
import VGCore

public enum VGAntiScamSettings {
    public static let enabled = VGSetting<Bool>("antiScam.enabled", default: true)
    public static let messages = VGSetting<Bool>("antiScam.messages", default: true)
    public static let links = VGSetting<Bool>("antiScam.links", default: true)
    public static let shorteners = VGSetting<Bool>("antiScam.shorteners", default: true)
    public static let files = VGSetting<Bool>("antiScam.files", default: true)
    public static let offers = VGSetting<Bool>("antiScam.offers", default: true)

    static func declare() {
        let _ = VGAntiScamSettings.enabled
        let _ = VGAntiScamSettings.messages
        let _ = VGAntiScamSettings.links
        let _ = VGAntiScamSettings.shorteners
        let _ = VGAntiScamSettings.files
        let _ = VGAntiScamSettings.offers
    }
}

/// Why a message looks dangerous. Each reason has its own text in every language.
enum VGAntiScamReason: Hashable {
    case accountThreat
    case codeRequest
    case seedPhrase
    case fakeSupport
    case fakePrize
    case urgency
    case domainMasking
    case punycode
    case rawIP
    case brandImitation
    case riskyZone(String)
    case plainHTTP
    case shortener(String)
    case miniAppBait
    case offer
    case escrow

    var text: String {
        switch self {
        case .accountThreat:
            return VGStrings.AntiScam.Reason.accountThreat
        case .codeRequest:
            return VGStrings.AntiScam.Reason.codeRequest
        case .seedPhrase:
            return VGStrings.AntiScam.Reason.seedPhrase
        case .fakeSupport:
            return VGStrings.AntiScam.Reason.fakeSupport
        case .fakePrize:
            return VGStrings.AntiScam.Reason.fakePrize
        case .urgency:
            return VGStrings.AntiScam.Reason.urgency
        case .domainMasking:
            return VGStrings.AntiScam.Reason.domainMasking
        case .punycode:
            return VGStrings.AntiScam.Reason.punycode
        case .rawIP:
            return VGStrings.AntiScam.Reason.rawIp
        case .brandImitation:
            return VGStrings.AntiScam.Reason.brandImitation
        case let .riskyZone(zone):
            return VGStrings.AntiScam.Reason.riskyZone(zone: zone)
        case .plainHTTP:
            return VGStrings.AntiScam.Reason.plainHttp
        case let .shortener(host):
            return VGStrings.AntiScam.Reason.shortener(host: host)
        case .miniAppBait:
            return VGStrings.AntiScam.Reason.miniAppBait
        case .offer:
            return VGStrings.AntiScam.Reason.offer
        case .escrow:
            return VGStrings.AntiScam.Reason.escrow
        }
    }
}

struct VGAntiScamVerdict {
    let isHigh: Bool
    let reasons: [VGAntiScamReason]
}

/// FullGram's anti-scam heuristics (links, phrases, offers, files), with the texts localized. Everything
/// runs on the device; nothing is looked up online.
enum VGAntiScamDetector {
    private static let detectorLock = NSLock()
    private static let linkDetector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue)

    private static let officialDomains: Set<String> = [
        "t.me", "telegram.me", "telegram.org", "telegram.dog", "telegra.ph", "telesco.pe", "fragment.com",
        "ton.org", "contest.com"
    ]
    private static let shortenerDomains: Set<String> = [
        "bit.ly", "clck.ru", "tinyurl.com", "cutt.ly", "t.co", "goo.su", "is.gd", "v.gd", "rb.gy", "shorturl.at",
        "vk.cc", "cli.co", "qps.ru"
    ]
    private static let typosquatFragments: [String] = [
        "telegarm", "teiegram", "telegran", "telegam", "telegrm", "tellegram", "telergam", "tg-verify",
        "tg-support", "telegram-gift", "telegram-premium", "telegram-support", "telegram-verify", "fragment-gift",
        "fragment-claim", "ton-airdrop", "ton-claim", "tonkeeper-claim", "notcoin-claim", "wallet-verify"
    ]
    private static let phishingWords: [String] = [
        "verify", "login", "signin", "auth", "claim", "airdrop", "seed", "mnemonic", "wallet", "connect", "bonus",
        "gift", "premium", "support", "security", "restore", "unlock"
    ]
    private static let riskyZones: Set<String> = [
        "zip", "mov", "tk", "ml", "ga", "cf", "gq", "top", "click", "xyz", "rest", "cfd", "sbs", "icu", "buzz"
    ]
    private static let dangerousExtensions: Set<String> = [
        "apk", "exe", "scr", "bat", "cmd", "vbs", "vbe", "js", "jse", "msi", "msp", "hta", "ps1", "lnk", "pif",
        "com", "reg", "jar", "ipa", "mobileconfig"
    ]
    private static let phrases: [(String, VGAntiScamReason, Int)] = [
        ("подтвердите аккаунт", .accountThreat, 2), ("аккаунт будет заблокирован", .accountThreat, 3),
        ("ваш аккаунт заблокирован", .accountThreat, 3), ("account will be blocked", .accountThreat, 3),
        ("account has been suspended", .accountThreat, 3), ("verify your account", .accountThreat, 2),
        ("telegram security", .fakeSupport, 2), ("support telegram", .fakeSupport, 2), ("служба безопасности telegram", .fakeSupport, 3),
        ("код подтверждения", .codeRequest, 2), ("введите код", .codeRequest, 2), ("send me the code", .codeRequest, 3),
        ("скиньте код", .codeRequest, 3), ("seed phrase", .seedPhrase, 3), ("сид-фраз", .seedPhrase, 3), ("сид фраз", .seedPhrase, 3),
        ("connect wallet", .seedPhrase, 2), ("подключите кошелек", .seedPhrase, 2),
        ("бесплатный telegram premium", .fakePrize, 2), ("free telegram premium", .fakePrize, 2), ("вы выиграли", .fakePrize, 2),
        ("you have won", .fakePrize, 2), ("заберите подарок", .fakePrize, 1), ("claim your gift", .fakePrize, 2),
        ("раздача ton", .fakePrize, 2), ("airdrop", .fakePrize, 1),
        ("срочно перейдите", .urgency, 2), ("только сегодня", .urgency, 1), ("act now", .urgency, 1)
    ]
    private static let offerRegexes: [NSRegularExpression] = [
        "(?:куплю|продам|скупаю|выкуплю|обменяю)\\s+(?:срочно\\s+)?(?:твой|ваш|любой|редк\\w+|нфт|nft|подар|канал|акк|звезд|ton|usdt)",
        "(?:без\\s+предоплат|скинь\\s+первым|кидай\\s+первым|send\\s+first)",
        "(?:подтверди\\s+(?:сделку|в\\s+боте|кошелек)|подключи\\s+кошелек)",
        "(?:want\\s+to\\s+(?:buy|sell|trade)\\s+your|claim\\s+your\\s+(?:gift|reward|bonus))"
    ].compactMap { try? NSRegularExpression(pattern: $0, options: [.caseInsensitive]) }
    private static let escrowRegexes: [NSRegularExpression] = [
        "\\botc\\b", "\\bescrow\\b", "через гаранта", "гарант-бот", "гарант бот", "безопасная сделка"
    ].compactMap { try? NSRegularExpression(pattern: $0, options: [.caseInsensitive]) }

    private static func normalize(_ text: String) -> String {
        return text.lowercased().replacingOccurrences(of: "ё", with: "е")
    }

    private static func isIPv4(_ host: String) -> Bool {
        let parts = host.split(separator: ".")
        return parts.count == 4 && parts.allSatisfy { part in
            if let value = Int(part) {
                return value >= 0 && value <= 255
            }
            return false
        }
    }

    static func links(in text: String) -> [String] {
        guard text.contains(".") || text.contains("://"), let detector = VGAntiScamDetector.linkDetector else {
            return []
        }
        let range = NSRange(location: 0, length: (text as NSString).length)
        VGAntiScamDetector.detectorLock.lock()
        let matches = detector.matches(in: text, range: range)
        VGAntiScamDetector.detectorLock.unlock()
        return matches.compactMap { $0.url?.absoluteString }
    }

    static func inspectURL(_ raw: String) -> VGAntiScamVerdict? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: trimmed), let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https", let host = url.host?.lowercased(), !host.isEmpty else {
            return nil
        }
        let lower = trimmed.lowercased()
        if host == "t.me" || host == "telegram.me" {
            if let query = url.query?.lowercased(), lower.contains("start"), ["drain", "seed", "mnemonic", "airdrop", "claim", "verify"].contains(where: { query.contains($0) }) {
                return VGAntiScamVerdict(isHigh: false, reasons: [.miniAppBait])
            }
            return nil
        }
        if VGAntiScamDetector.officialDomains.contains(where: { host == $0 || host.hasSuffix("." + $0) }) {
            return nil
        }
        var reasons: [VGAntiScamReason] = []
        var high = false
        if url.user != nil {
            reasons.append(.domainMasking)
            high = true
        }
        if host.contains("xn--") {
            reasons.append(.punycode)
            high = true
        }
        if VGAntiScamDetector.isIPv4(host) {
            reasons.append(.rawIP)
            high = true
        }
        if VGAntiScamDetector.typosquatFragments.contains(where: { host.contains($0) }) || host.contains("telegram") || host.contains("fragment") || host.hasPrefix("t-me") {
            reasons.append(.brandImitation)
            high = true
        }
        let zone = host.split(separator: ".").last.map(String.init) ?? ""
        let phishing = VGAntiScamDetector.phishingWords.contains(where: { lower.contains($0) })
        if VGAntiScamDetector.riskyZones.contains(zone) && phishing {
            reasons.append(.riskyZone(zone))
            high = true
        }
        if scheme == "http" && phishing {
            reasons.append(.plainHTTP)
        }
        if VGAntiScamSettings.shorteners.value && VGAntiScamDetector.shortenerDomains.contains(where: { host == $0 || host.hasSuffix("." + $0) }) {
            reasons.append(.shortener(host))
        }
        return reasons.isEmpty ? nil : VGAntiScamVerdict(isHigh: high, reasons: reasons)
    }

    /// The verdict on an incoming text, or nil when nothing looks wrong.
    static func inspectMessage(_ text: String) -> VGAntiScamVerdict? {
        guard VGAntiScamSettings.enabled.value else {
            return nil
        }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 12 else {
            return nil
        }
        let normalized = VGAntiScamDetector.normalize(trimmed)
        var score = 0
        var reasons: [VGAntiScamReason] = []
        if VGAntiScamSettings.messages.value {
            for (phrase, reason, weight) in VGAntiScamDetector.phrases where normalized.contains(phrase) {
                score += weight
                if !reasons.contains(reason) {
                    reasons.append(reason)
                }
            }
        }
        if VGAntiScamSettings.links.value {
            for link in VGAntiScamDetector.links(in: trimmed) {
                if let verdict = VGAntiScamDetector.inspectURL(link) {
                    score += verdict.isHigh ? 3 : 2
                    for reason in verdict.reasons where !reasons.contains(reason) {
                        reasons.append(reason)
                    }
                } else if score >= 1 {
                    score += 1
                }
            }
        }
        if VGAntiScamSettings.offers.value {
            let range = NSRange(location: 0, length: (normalized as NSString).length)
            if VGAntiScamDetector.offerRegexes.contains(where: { $0.firstMatch(in: normalized, range: range) != nil }) {
                score += 2
                reasons.append(.offer)
            }
            if VGAntiScamDetector.escrowRegexes.contains(where: { $0.firstMatch(in: normalized, range: range) != nil }) {
                score += 2
                reasons.append(.escrow)
            }
        }
        guard score >= 3 else {
            return nil
        }
        return VGAntiScamVerdict(isHigh: score >= 4, reasons: reasons)
    }

    /// A warning for a file that runs code when opened (or hides such a type behind a double extension).
    static func isDangerousFile(_ fileName: String) -> Bool {
        let parts = fileName.lowercased().split(separator: ".").map(String.init)
        guard parts.count >= 2, let ext = parts.last else {
            return false
        }
        return VGAntiScamDetector.dangerousExtensions.contains(ext)
    }
}
