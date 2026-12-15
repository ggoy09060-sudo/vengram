import Foundation
import UIKit
import Display
import SwiftSignalKit
import Postbox
import TelegramCore
import AccountContext
import VGCore
import VGHooks
import VGSettingsUI

/// Entry point of the VGNetworkSpoof feature module («Приватность › Подмены»). Owner: W3-5.
public enum VGNetworkSpoofModule {
    static let phoneTab = VGMenuTabID("networkSpoof.phone")
    static let profilesTab = VGMenuTabID("networkSpoof.profiles")

    /// Declares settings, menu rows, hook handlers and migrations. Called once on the main
    /// thread from `VGFeatures.registerAll()`, before `VGHookRegistry.freeze()`.
    public static func register() {
        VGNetworkSpoofSettings.declare()

        // Own number, on this device only. Hiding the number (W2-1, order 0) wins over replacing it.
        VGPeerInfoHooks.displayedPhoneNumber.register({ request in
            guard request.isAccountPeer else {
                return nil
            }
            let account = request.context.account.id.gg
            guard VGNetworkSpoofSettings.fakePhoneEnabled.value(for: account) else {
                return nil
            }
            let number = VGNetworkSpoofSettings.fakePhone.value(for: account)
            if number.isEmpty {
                return nil
            }
            return .replaced(number)
        }, order: 100)

        // Profile substitution: the whole target peer (namespace included) is opened, so the
        // profile's chat location, shared media and actions all belong to the target.
        VGPeerInfoHooks.redirectPeer.register({ context, peerId in
            if peerId == context.account.peerId {
                return nil
            }
            let account = context.account.id.gg
            guard VGNetworkSpoofSettings.profileRedirectEnabled.value(for: account) else {
                return nil
            }
            guard let target = VGNetworkSpoofSettings.profileRedirects.value(for: account)[peerId.vgKey.stringValue] else {
                return nil
            }
            let targetId = PeerId(vgKey: target)
            return targetId == peerId ? nil : targetId
        }, order: 0)

        VGNetworkSpoofModule.registerMenu()
        VGNetworkSpoofMigrations.register()
    }

    private static func registerMenu() {
        VGMenuRegistry.register(
            tab: VGMenuTabDescriptor(
                id: VGNetworkSpoofModule.phoneTab,
                parent: .tab(.privacySpoofing),
                title: { VGStrings.NetworkSpoof.Phone.title },
                makeScreen: { context in
                    return vgSpoofMakePhoneController(context: context.context)
                },
                searchKeywords: { [VGStrings.NetworkSpoof.Phone.keywords] }
            ),
            linkIn: .main(of: .privacySpoofing),
            order: 200,
            subtitle: { VGStrings.NetworkSpoof.Phone.info },
            icon: .bundle("Chat/Context Menu/Call"),
            label: { context in
                return VGNetworkSpoofSettings.fakePhoneEnabled.value(for: context.accountID) ? VGStrings.NetworkSpoof.Menu.on : VGStrings.NetworkSpoof.Menu.off
            }
        )
        VGMenuRegistry.register(
            tab: VGMenuTabDescriptor(
                id: VGNetworkSpoofModule.profilesTab,
                parent: .tab(.privacySpoofing),
                title: { VGStrings.NetworkSpoof.Profiles.title },
                makeScreen: { context in
                    return vgSpoofMakeProfilesController(context: context.context)
                },
                searchKeywords: { [VGStrings.NetworkSpoof.Profiles.keywords] }
            ),
            linkIn: .main(of: .privacySpoofing),
            order: 300,
            subtitle: { VGStrings.NetworkSpoof.Profiles.info },
            icon: .bundle("Chat/Context Menu/User"),
            label: { context in
                return VGNetworkSpoofSettings.profileRedirectEnabled.value(for: context.accountID) ? VGStrings.NetworkSpoof.Menu.on : VGStrings.NetworkSpoof.Menu.off
            }
        )
    }
}
