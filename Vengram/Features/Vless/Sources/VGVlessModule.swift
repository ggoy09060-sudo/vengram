import Foundation
import Display
import SwiftSignalKit
import AccountContext
import VGCore
import VGHooks
import VGSettingsUI
import VGFeaturesShared

/// Entry point of the VGVless feature module («Ещё › VPN по подписке»). Owner: W3-5.
public enum VGVlessModule {
    static let serversTab = VGMenuTabID("vless.servers")
    static let mainSection = VGMenuSectionID("vless.main")
    static let optionsSection = VGMenuSectionID("vless.options")

    /// Declares settings, menu rows, hook handlers and migrations. Called once on the main
    /// thread from `VGFeatures.registerAll()`, before `VGHookRegistry.freeze()`.
    public static func register() {
        VGVlessSettings.declare()
        let _ = VGVlessLegacy.loopbackPort

        VGVlessModule.registerMenu()

        // «О приложении › Сторонние компоненты» (requests/W3-5.md R5): the core is Xray-core
        // (MPL-2.0) with its Go dependencies (BSD / MIT / Apache-2.0); listed only in builds that
        // carry the core.
        VGMenuRegistry.register(license: VGMenuLicense(
            id: "vless.xrayCore",
            name: "Xray-core",
            license: "MPL-2.0",
            url: "https://github.com/XTLS/Xray-core",
            note: { VGStrings.Vless.License.note },
            order: 100,
            isVisible: {
                return VGXrayCore.isBundled
            }
        ))

        VGLifecycleHooks.rootControllersDidLoad.register({ context, _ in
            VGVlessController.shared.attach(context: context)
        }, order: 0)

        VGVlessLegacy.registerMigration()

        // Starts the core in the background if the VPN was on (nothing is loaded otherwise).
        VGVlessController.shared.setup()
    }

    private static func registerMenu() {
        VGMenuRegistry.register(section: VGMenuSectionDescriptor(
            id: VGVlessModule.mainSection,
            screen: .tab(.moreVpn),
            order: 300,
            footer: { _ in
                return VGXrayCore.isBundled ? nil : VGStrings.Vless.Status.notBundled
            }
        ))
        VGMenuRegistry.register(section: VGMenuSectionDescriptor(
            id: VGVlessModule.optionsSection,
            screen: .tab(.moreVpn),
            order: 400,
            footer: { _ in VGStrings.Vless.Menu.footer }
        ))

        VGMenuRegistry.register(VGMenuRow(
            id: "vless.enabled",
            section: VGVlessModule.mainSection,
            order: 100,
            title: { VGStrings.Vless.Menu.enable },
            subtitle: { VGStrings.Vless.Menu.enableInfo },
            kind: .toggle(.global(VGVlessSettings.enabled)),
            searchKeywords: { [VGStrings.Vless.Menu.keywords] },
            isEnabled: { _ in
                // Switching on needs the core in this build and a chosen server; switching off is
                // always possible.
                if VGVlessSettings.enabled.value {
                    return true
                }
                return VGXrayCore.isBundled && !VGVlessSettings.selectedServer.value.isEmpty
            }
        ))

        VGMenuRegistry.register(
            tab: VGMenuTabDescriptor(
                id: VGVlessModule.serversTab,
                parent: .tab(.moreVpn),
                title: { VGStrings.Vless.Menu.servers },
                makeScreen: { context in
                    return vgVlessMakeServersController(context: context.context)
                },
                searchKeywords: { [VGStrings.Vless.Menu.keywords] }
            ),
            linkIn: VGVlessModule.mainSection,
            order: 200,
            subtitle: { VGStrings.Vless.Menu.serversInfo },
            icon: .bundle("Chat/Context Menu/Globe"),
            label: { _ in
                let id = VGVlessSettings.selectedServer.value
                if id.isEmpty {
                    return VGStrings.Vless.Menu.noServer
                }
                return VGVlessStore.shared.server(id: id)?.1.name
            }
        )

        VGMenuRegistry.register(VGMenuRow(
            id: "vless.proxyBypassOnVpn",
            section: VGVlessModule.optionsSection,
            order: 100,
            title: { VGStrings.Vless.Menu.bypass },
            subtitle: { VGStrings.Vless.Menu.bypassInfo },
            kind: .toggle(.global(VGNetworkSpoofSharedSettings.proxyBypassOnVpn))
        ))
        VGMenuRegistry.register(VGMenuRow(
            id: "vless.sendHwid",
            section: VGVlessModule.optionsSection,
            order: 200,
            title: { VGStrings.Vless.Menu.hwid },
            subtitle: { VGStrings.Vless.Menu.hwidInfo },
            kind: .toggle(.global(VGVlessSettings.sendHwid))
        ))
    }
}
