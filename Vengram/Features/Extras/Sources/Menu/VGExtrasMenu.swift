import Foundation
import SwiftSignalKit
import VGCore
import VGHooks
import VGSettingsUI
import VGFeaturesShared

/// Where the Swiftgram-parity features live in the Vengram menu (W5-SG): next to the similar rows
/// of each tab, in a few sections of their own. No new tab: every feature found its place.
enum VGExtrasMenu {
    // Own sections.
    static let linksSection = VGMenuSectionID("extras.links")
    static let messageToolsSection = VGMenuSectionID("extras.messageTools")
    static let groupsSection = VGMenuSectionID("extras.groups")
    static let chatListMenuSection = VGMenuSectionID("extras.chatListMenu")
    static let languageSection = VGMenuSectionID("extras.language")
    static let cacheSection = VGMenuSectionID("extras.cache")
    static let sessionsSection = VGMenuSectionID("extras.sessions")
    /// Right under «Уведомления» (no header of its own: the zone's footer speaks of chat exceptions).
    static let notificationsSection = VGMenuSectionID("extras.notifications")
    static let videoSection = VGMenuSectionID("extras.video")

    // Sections of other zones the rows join (at the end, after their own rows).
    static let sendingInputSection = VGMenuSectionID("sending.input")
    static let passcodeOptionsSection = VGMenuSectionID("security.passcode.options")
    /// W2-5's «Таббар» section of «Панели».
    static let panelsTabBarSection = VGMenuSectionID("appearance.panels.tabBar")

    static func register() {
        VGExtrasMenu.registerSections()
        VGExtrasMenu.registerMessages()
        VGExtrasMenu.registerGroups()
        VGExtrasMenu.registerAppearance()
        VGExtrasMenu.registerMedia()
        VGExtrasMenu.registerSecurity()
    }

    private static func registerSections() {
        VGMenuRegistry.register(section: VGMenuSectionDescriptor(id: VGExtrasMenu.linksSection, screen: .tab(.messagesMenuGestures), order: 400, header: { VGStrings.Extras.Menu.linksHeader }))
        VGMenuRegistry.register(section: VGMenuSectionDescriptor(id: VGExtrasMenu.messageToolsSection, screen: .tab(.messagesMenuGestures), order: 500, header: { VGStrings.Extras.Menu.messageToolsHeader }))
        VGMenuRegistry.register(section: VGMenuSectionDescriptor(id: VGExtrasMenu.groupsSection, screen: .category(.messages), order: 350, header: { VGStrings.Extras.Menu.groupsHeader }))
        VGMenuRegistry.register(section: VGMenuSectionDescriptor(id: VGExtrasMenu.chatListMenuSection, screen: .tab(.appearanceChatList), order: 700, header: { VGStrings.Extras.Menu.chatListMenuHeader }))
        VGMenuRegistry.register(section: VGMenuSectionDescriptor(id: VGExtrasMenu.languageSection, screen: .tab(.appearanceProfileSettings), order: 600, header: { VGStrings.Extras.Menu.languageHeader }, footer: { _ in VGStrings.Extras.Menu.languageFooter }))
        VGMenuRegistry.register(section: VGMenuSectionDescriptor(id: VGExtrasMenu.cacheSection, screen: .tab(.mediaDownloads), order: 700, header: { VGStrings.Extras.Menu.cacheHeader }, footer: { _ in VGStrings.Extras.Menu.cacheFooter }))
        VGMenuRegistry.register(section: VGMenuSectionDescriptor(id: VGExtrasMenu.sessionsSection, screen: .tab(.securityAccounts), order: 400, header: { VGStrings.Extras.Menu.sessionsHeader }, footer: { _ in VGStrings.Extras.Menu.sessionsFooter }))
        VGMenuRegistry.register(section: VGMenuSectionDescriptor(id: VGExtrasMenu.notificationsSection, screen: .category(.messages), order: 410))
        VGMenuRegistry.register(section: VGMenuSectionDescriptor(id: VGExtrasMenu.videoSection, screen: .tab(.mediaDownloads), order: 650, header: { VGStrings.Extras.Menu.videoHeader }))
    }

    // MARK: Сообщения

    private static func registerMessages() {
        // Under «Уведомления» (category screen).
        VGMenuRegistry.register(toggle("extras.extraMuteDurations", section: VGExtrasMenu.notificationsSection, order: 100, setting: VGExtrasSettings.extraMuteDurations, title: { VGStrings.Extras.Menu.extraMuteDurations }, subtitle: { VGStrings.Extras.Menu.extraMuteDurationsInfo }))
        VGMenuRegistry.register(toggle("extras.hideAccountInNotifications", section: VGExtrasMenu.notificationsSection, order: 200, setting: VGExtrasSettings.hideAccountInNotifications, title: { VGStrings.Extras.Menu.hideAccountInNotifications }, subtitle: { VGStrings.Extras.Menu.hideAccountInNotificationsInfo }))

        // «Чаты» (category screen).
        VGMenuRegistry.register(toggle("extras.searchPartialWords", section: .messagesChats, order: 1200, setting: VGExtrasSettings.searchPartialWords, title: { VGStrings.Extras.Menu.searchPartialWords }, subtitle: { VGStrings.Extras.Menu.searchPartialWordsInfo }))

        // «Отправка» › «Ввод».
        VGMenuRegistry.register(toggle("extras.mentionChain", section: VGExtrasMenu.sendingInputSection, order: 9000, setting: VGExtrasSettings.mentionChain, title: { VGStrings.Extras.Menu.mentionChain }, subtitle: { VGStrings.Extras.Menu.mentionChainInfo }))
        VGMenuRegistry.register(toggle("extras.noRecordTooltip", section: VGExtrasMenu.sendingInputSection, order: 9100, setting: VGExtrasSettings.noRecordTooltip, title: { VGStrings.Extras.Menu.noRecordTooltip }, subtitle: { VGStrings.Extras.Menu.noRecordTooltipInfo }))

        // «Меню и жесты» › «Ссылки и «Поделиться»».
        let links = VGExtrasMenu.linksSection
        VGMenuRegistry.register(toggle("extras.linkPreviewOpensMedia", section: links, order: 100, setting: VGExtrasSettings.linkPreviewOpensMedia, title: { VGStrings.Extras.Menu.linkPreviewOpensMedia }, subtitle: { VGStrings.Extras.Menu.linkPreviewOpensMediaInfo }))
        VGMenuRegistry.register(toggle("extras.linkMenuShare", section: links, order: 200, setting: VGExtrasSettings.linkMenuShare, title: { VGStrings.Extras.Menu.linkMenuShare }, subtitle: { VGStrings.Extras.Menu.linkMenuShareInfo }))
        VGMenuRegistry.register(toggle("extras.bioLinks", section: links, order: 300, setting: VGExtrasSettings.bioLinks, title: { VGStrings.Extras.Menu.bioLinks }, subtitle: { VGStrings.Extras.Menu.bioLinksInfo }))
        VGMenuRegistry.register(toggle("extras.moreBrowsers", section: links, order: 400, setting: VGExtrasSettings.moreBrowsers, title: { VGStrings.Extras.Menu.moreBrowsers }, subtitle: { VGStrings.Extras.Menu.moreBrowsersInfo }))
        VGMenuRegistry.register(toggle("extras.systemShareSheet", section: links, order: 500, setting: VGExtrasSettings.systemShareSheet, title: { VGStrings.Extras.Menu.systemShareSheet }, subtitle: { VGStrings.Extras.Menu.systemShareSheetInfo }))
        VGMenuRegistry.register(toggle("extras.hideRepostToStory", section: links, order: 600, setting: VGExtrasSettings.hideRepostToStory, title: { VGStrings.Extras.Menu.hideRepostToStory }, subtitle: { VGStrings.Extras.Menu.hideRepostToStoryInfo }))

        // «Меню и жесты» › «Меню и выделение».
        let tools = VGExtrasMenu.messageToolsSection
        VGMenuRegistry.register(toggle("extras.selectionPanelButtons", section: tools, order: 200, setting: VGExtrasSettings.selectionPanelButtons, title: { VGStrings.Extras.Menu.selectionPanelButtons }, subtitle: { VGStrings.Extras.Menu.selectionPanelButtonsInfo }))
    }

    // MARK: Сообщения › Группы и каналы

    private static func registerGroups() {
        let section = VGExtrasMenu.groupsSection
        VGMenuRegistry.register(toggle("extras.adminListsForAllAdmins", section: section, order: 100, setting: VGExtrasSettings.adminListsForAllAdmins, title: { VGStrings.Extras.Menu.adminListsForAllAdmins }, subtitle: { VGStrings.Extras.Menu.adminListsForAllAdminsInfo }))
        VGMenuRegistry.register(toggle("extras.recentActionsShortcut", section: section, order: 200, setting: VGExtrasSettings.recentActionsShortcut, title: { VGStrings.Extras.Menu.recentActionsShortcut }, subtitle: { VGStrings.Extras.Menu.recentActionsShortcutInfo }))
        VGMenuRegistry.register(toggle("extras.administratorsMenuItem", section: section, order: 300, setting: VGExtrasSettings.administratorsMenuItem, title: { VGStrings.Extras.Menu.administratorsMenuItem }, subtitle: { VGStrings.Extras.Menu.administratorsMenuItemInfo }))
        VGMenuRegistry.register(toggle("extras.hiddenPinnedMenuItem", section: section, order: 400, setting: VGExtrasSettings.hiddenPinnedMenuItem, title: { VGStrings.Extras.Menu.hiddenPinnedMenuItem }, subtitle: { VGStrings.Extras.Menu.hiddenPinnedMenuItemInfo }))
        VGMenuRegistry.register(toggle("extras.restrictUntilTime", section: section, order: 500, setting: VGExtrasSettings.restrictUntilTime, title: { VGStrings.Extras.Menu.restrictUntilTime }, subtitle: { VGStrings.Extras.Menu.restrictUntilTimeInfo }))
        VGMenuRegistry.register(toggle("extras.restrictionReasonCode", section: section, order: 600, setting: VGExtrasSettings.restrictionReasonCode, title: { VGStrings.Extras.Menu.restrictionReasonCode }, subtitle: { VGStrings.Extras.Menu.restrictionReasonCodeInfo }))
        VGMenuRegistry.register(toggle("extras.discussionButton", section: section, order: 700, setting: VGExtrasSettings.discussionButton, title: { VGStrings.Extras.Menu.discussionButton }, subtitle: { VGStrings.Extras.Menu.discussionButtonInfo }))
    }

    // MARK: Оформление

    private static func registerAppearance() {
        let chatList = VGExtrasMenu.chatListMenuSection
        VGMenuRegistry.register(toggle("extras.archiveInChatMenu", section: chatList, order: 100, setting: VGExtrasSettings.archiveInChatMenu, title: { VGStrings.Extras.Menu.archiveInChatMenu }, subtitle: { VGStrings.Extras.Menu.archiveInChatMenuInfo }))
        VGMenuRegistry.register(toggle("extras.hidePremiumOffers", section: chatList, order: 200, setting: VGExtrasSettings.hidePremiumOffers, title: { VGStrings.Extras.Menu.hidePremiumOffers }, subtitle: { VGStrings.Extras.Menu.hidePremiumOffersInfo }))

        // «Панели» › tab bar (W2-5's section).

        VGMenuRegistry.register(toggle("extras.extraLanguages", section: VGExtrasMenu.languageSection, order: 100, setting: VGExtrasSettings.extraLanguages, title: { VGStrings.Extras.Menu.extraLanguages }, subtitle: { VGStrings.Extras.Menu.extraLanguagesInfo }))
    }

    // MARK: Медиа › Загрузки и качество

    private static func registerMedia() {
        VGMenuRegistry.register(toggle("extras.youTubePictureInPicture", section: VGExtrasMenu.videoSection, order: 100, setting: VGExtrasSettings.youTubePictureInPicture, title: { VGStrings.Extras.Menu.youTubePictureInPicture }, subtitle: { VGStrings.Extras.Menu.youTubePictureInPictureInfo }))
        VGMenuRegistry.register(toggle("extras.extraCacheOptions", section: VGExtrasMenu.cacheSection, order: 100, setting: VGExtrasSettings.extraCacheOptions, title: { VGStrings.Extras.Menu.extraCacheOptions }, subtitle: { VGStrings.Extras.Menu.extraCacheOptionsInfo }))
    }

    // MARK: Безопасность

    private static func registerSecurity() {
        VGMenuRegistry.register(toggle("extras.autolockFiveSeconds", section: VGExtrasMenu.passcodeOptionsSection, order: 9000, setting: VGExtrasSettings.autolockFiveSeconds, title: { VGStrings.Extras.Menu.autolockFiveSeconds }, subtitle: { VGStrings.Extras.Menu.autolockFiveSecondsInfo }))
        let sessions = VGExtrasMenu.sessionsSection
        VGMenuRegistry.register(toggle("extras.sessionDetails", section: sessions, order: 100, setting: VGExtrasSettings.sessionDetails, title: { VGStrings.Extras.Menu.sessionDetails }, subtitle: { VGStrings.Extras.Menu.sessionDetailsInfo }))
        VGMenuRegistry.register(toggle("extras.qrLoginAlways", section: sessions, order: 200, setting: VGExtrasSettings.qrLoginAlways, title: { VGStrings.Extras.Menu.qrLoginAlways }, subtitle: { VGStrings.Extras.Menu.qrLoginAlwaysInfo }))
        VGMenuRegistry.register(toggle("extras.logoutReason", section: sessions, order: 300, setting: VGExtrasSettings.logoutReason, title: { VGStrings.Extras.Menu.logoutReason }, subtitle: { VGStrings.Extras.Menu.logoutReasonInfo }))
        // «Аккаунты» (W3-4's tab), after its own rows.
        VGMenuRegistry.register(toggle("extras.addAccountRow", section: VGMenuSectionID.main(of: VGMenuTabID.securityAccounts), order: 9000, setting: VGExtrasSettings.addAccountRow, title: { VGStrings.Extras.Menu.addAccountRow }, subtitle: { VGStrings.Extras.Menu.addAccountRowInfo }))
        // The row is built with the Settings tab, which Telegram rebuilds only when its own data
        // changes: the switch rebuilds it at once.
        VGExtrasMenu.addAccountRowDisposable = (VGExtrasSettings.addAccountRow.signal
        |> deliverOnMainQueue).start(next: { _ in
            VGSettingsTabHooks.invalidate()
        })
    }

    private static var addAccountRowDisposable: Disposable?

    private static func toggle(_ id: String, section: VGMenuSectionID, order: Int, setting: VGSetting<Bool>, title: @escaping () -> String, subtitle: (() -> String)? = nil) -> VGMenuRow {
        return VGMenuRow(id: id, section: section, order: order, title: title, subtitle: subtitle, kind: .toggle(.global(setting)))
    }
}
