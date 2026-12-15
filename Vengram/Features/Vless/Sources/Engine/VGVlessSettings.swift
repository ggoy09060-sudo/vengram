import Foundation
import TelegramCore
import VGCore
import VGFeaturesShared

// Settings of «VPN по подписке». Global: Telegram's proxy is shared by every account of the app.
// The loopback port is in VGFeaturesShared (the extensions must recognise the loopback entry).

public struct VGVlessSavedProxy: Codable, Equatable, VGSettingValue {
    public var enabled: Bool
    public var activeServer: ProxyServerSettings?

    public init(enabled: Bool, activeServer: ProxyServerSettings?) {
        self.enabled = enabled
        self.activeServer = activeServer
    }
}

public enum VGVlessSettings {
    public static let enabled = VGSetting<Bool>("vless.enabled", default: false)
    /// Identity of the chosen server (`VGVlessServer.id`), "" = none.
    public static let selectedServer = VGSetting<String>("vless.selectedServer", default: "")
    /// Send a random installation id (`x-hwid`) with subscription requests. Off: panels that limit
    /// devices by it will refuse; the user decides.
    public static let sendHwid = VGSetting<Bool>("vless.sendHwid", default: false)
    /// The random id itself, created on first use. Never derived from the device.
    public static let hwid = VGSetting<String>("vless.hwid", default: "", flags: [.noExport])
    /// Telegram's proxy state before the VPN took it over, restored when the VPN is switched off.
    public static let previousProxy = VGSetting<VGVlessSavedProxy?>("vless.previousProxy", default: nil, flags: [.noExport])
    /// Credentials of the loopback SOCKS5 listener (the same pair is in Telegram's proxy entry).
    public static let inboundUser = VGSetting<String>("vless.inboundUser", default: "", flags: [.noExport])
    public static let inboundPassword = VGSetting<String>("vless.inboundPassword", default: "", flags: [.noExport])

    static func declare() {
        let _ = VGVlessSettings.enabled
        let _ = VGVlessSettings.selectedServer
        let _ = VGVlessSettings.sendHwid
        let _ = VGVlessSettings.hwid
        let _ = VGVlessSettings.previousProxy
        let _ = VGVlessSettings.inboundUser
        let _ = VGVlessSettings.inboundPassword
    }

    /// The installation id for `x-hwid`, created when first needed.
    static func installationId() -> String {
        let current = VGVlessSettings.hwid.value
        if !current.isEmpty {
            return current
        }
        let value = UUID().uuidString
        VGVlessSettings.hwid.set(value)
        return value
    }
}
