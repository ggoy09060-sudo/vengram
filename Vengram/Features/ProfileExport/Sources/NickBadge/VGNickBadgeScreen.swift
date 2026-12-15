import Foundation
import UIKit
import Display
import SwiftSignalKit
import TelegramCore
import AccountContext
import ItemListUI
import VGCore
import VGSettingsUI

// The nick badge screen: the account's own badge, what a badge costs (from the server, only while
// this screen is open), and the way to the bot. Opened from the menu and from a bulletin's "More".

func vgMakeNickBadgeScreen(context: AccountContext) -> ViewController {
    let accountPeerId = context.account.peerId
    weak var controllerRef: ItemListController?

    let configSignal: Signal<VGNickBadgeServerConfig?, NoError> = VGNickBadgeSettings.isEnabled.signal
    |> distinctUntilChanged
    |> mapToSignal { _ -> Signal<VGNickBadgeServerConfig?, NoError> in
        return VGNickBadgeService.shared.serverConfig()
    }
    let changes: Signal<Void, NoError> = .single(Void()) |> then(VGNickBadgeService.shared.changes)

    let model = combineLatest(queue: .mainQueue(), VGNickBadgeSettings.isEnabled.signal, configSignal, changes, VGLocalization.shared.languageCodeSignal)
    |> map { isEnabled, config, _, _ -> VGPEScreenModel in
        var model = VGPEScreenModel(title: VGStrings.NickBadge.Screen.title)

        let badge = isEnabled ? VGNickBadgeService.shared.badge(for: accountPeerId) : nil
        let status: String
        if !isEnabled {
            status = VGStrings.NickBadge.Status.off
        } else if let badge = badge {
            status = badge.kind == .team ? VGStrings.NickBadge.Status.team : VGStrings.NickBadge.Status.active
        } else {
            status = VGStrings.NickBadge.Status.none
        }
        let icon = badge.flatMap { VGNickBadgeArt.image(for: $0, height: 28.0) } ?? VGNickBadgeArt.sampleImage(height: 28.0)
        var statusSection: [VGPERow] = [
            VGPERow(id: "statusHeader", kind: .header(VGStrings.NickBadge.Screen.statusHeader)),
            VGPERow(id: "status", kind: .disclosure(title: VGStrings.NickBadge.Screen.status, label: status, icon: VGPEImage(image: icon), enabled: true))
        ]
        if !isEnabled {
            statusSection.append(VGPERow(id: "statusFooter", kind: .footer(VGStrings.NickBadge.Screen.offFooter)))
        }
        model.tap["status"] = {
            if badge != nil {
                vgPresentNickBadgeBulletin(context: context, peerId: accountPeerId)
            }
        }
        model.sections.append(statusSection)

        var getSection: [VGPERow] = [VGPERow(id: "getHeader", kind: .header(VGStrings.NickBadge.Screen.getHeader))]
        if let config = config {
            if let price = config.standard {
                getSection.append(VGPERow(id: "planStandard", kind: .disclosure(title: VGStrings.NickBadge.Screen.planStandard, label: vgNickBadgePriceLabel(price), icon: nil, enabled: true)))
            }
            if let price = config.custom {
                getSection.append(VGPERow(id: "planCustom", kind: .disclosure(title: VGStrings.NickBadge.Screen.planCustom, label: vgNickBadgePriceLabel(price), icon: nil, enabled: true)))
            }
        } else {
            getSection.append(VGPERow(id: "pricesLoading", kind: .disclosure(title: VGStrings.NickBadge.Screen.pricesLoading, label: "", icon: nil, enabled: false)))
        }
        getSection.append(VGPERow(id: "openBot", kind: .action(title: VGStrings.NickBadge.Screen.openBot, destructive: false, enabled: true)))
        let bot = config?.bot ?? VGNickBadgeService.shared.botUsername
        getSection.append(VGPERow(id: "info", kind: .footer(VGStrings.NickBadge.Screen.info(bot: bot))))
        let openBot = {
            guard let navigationController = controllerRef?.navigationController as? NavigationController else {
                return
            }
            VGNickBadgeService.shared.noteWentToBot()
            vgProfileExportOpenTelegramLink(context: context, url: "https://t.me/" + bot, navigationController: navigationController)
        }
        model.tap["planStandard"] = openBot
        model.tap["planCustom"] = openBot
        model.tap["openBot"] = openBot
        model.sections.append(getSection)
        return model
    }

    let controller = vgPEMakeListController(context: context, model: model)
    controllerRef = controller
    return controller
}

/// «590 ₽ · 250 ⭐️», «$5 · 250 ⭐️» — whatever the server knows.
func vgNickBadgePriceLabel(_ price: VGNickBadgeServerConfig.Price) -> String {
    var parts: [String] = []
    if let local = price.local {
        parts.append(local)
    } else if let usd = price.usd {
        parts.append(VGStrings.NickBadge.Screen.priceUsd(amount: usd))
    }
    if let stars = price.stars {
        parts.append(VGStrings.NickBadge.Screen.priceStars(amount: "\(stars)"))
    }
    return parts.joined(separator: " · ")
}

// MARK: - Menu (Настройки Vengram)

enum VGNickBadgeMenu {
    static func register() {
        // Вкладки «Значок у ника» больше нет: экран с ценами и кнопкой бота в меню не показывается.
        VGMenuRegistry.register(VGMenuRow(
            id: "nickBadge.isEnabled",
            section: .vengramSettingsData,
            order: 900,
            title: { VGStrings.NickBadge.Menu.show },
            subtitle: { VGStrings.NickBadge.Menu.showInfo },
            kind: .toggle(.global(VGNickBadgeSettings.isEnabled)),
            searchKeywords: { [VGStrings.NickBadge.Menu.keywords] }
        ))
    }
}
