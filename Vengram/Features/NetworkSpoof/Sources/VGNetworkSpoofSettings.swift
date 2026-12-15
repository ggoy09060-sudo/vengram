import Foundation
import VGCore

// Settings of «Приватность › Подмены»: the number and the profile substitutions, both per account
// and on this device only. Toggles default to off.

public enum VGNetworkSpoofSettings {
    // MARK: Phone number (this device only)
    public static let fakePhoneEnabled = VGAccountSetting<Bool>("networkSpoof.fakePhoneEnabled", default: false)
    /// Digits only, up to 15.
    public static let fakePhone = VGAccountSetting<String>("networkSpoof.fakePhone", default: "")

    // MARK: Profile substitution (this device only)
    public static let profileRedirectEnabled = VGAccountSetting<Bool>("networkSpoof.profileRedirectEnabled", default: false)
    /// Source peer (`VGPeerKey.stringValue`) → the peer whose profile opens instead.
    public static let profileRedirects = VGAccountSetting<[String: VGPeerKey]>("networkSpoof.profileRedirects", default: [:])

    static func declare() {
        let _ = VGNetworkSpoofSettings.fakePhoneEnabled
        let _ = VGNetworkSpoofSettings.fakePhone
        let _ = VGNetworkSpoofSettings.profileRedirectEnabled
        let _ = VGNetworkSpoofSettings.profileRedirects
    }
}
