import Foundation
import VGCore

// The fixed part of the menu (PLAN §2, FOUNDATION_SPEC §5.1): six categories, every tab with its
// «кнопка с подписью», and the sections features register their rows into. Each tab gets two
// sections: `<tab>.preview` (order 100) and `<tab>.main` (order 200); features add more as needed.

extension VGMenuCategory {
    public var title: String {
        switch self {
        case .privacy:
            return VGStrings.Menu.Category.privacy
        case .messages:
            return VGStrings.Menu.Category.messages
        case .media:
            return VGStrings.Menu.Category.media
        case .appearance:
            return VGStrings.Menu.Category.appearance
        case .security:
            return VGStrings.Menu.Category.security
        case .more:
            return VGStrings.Menu.Category.more
        }
    }

    public var subtitle: String {
        switch self {
        case .privacy:
            return VGStrings.Menu.Category.privacyInfo
        case .messages:
            return VGStrings.Menu.Category.messagesInfo
        case .media:
            return VGStrings.Menu.Category.mediaInfo
        case .appearance:
            return VGStrings.Menu.Category.appearanceInfo
        case .security:
            return VGStrings.Menu.Category.securityInfo
        case .more:
            return VGStrings.Menu.Category.moreInfo
        }
    }

    public var icon: VGMenuIcon {
        switch self {
        case .privacy:
            return .ghost
        case .messages:
            return .bundle("Chat/Context Menu/Message")
        case .media:
            return .bundle("Chat/Context Menu/Image")
        case .appearance:
            return .bundle("Chat/Context Menu/Customize")
        case .security:
            return .bundle("Chat/Context Menu/Lock")
        case .more:
            return .bundle("Chat/Context Menu/More")
        }
    }
}

extension VGMenuTabID {
    // Privacy
    public static let privacyGhostExceptions = VGMenuTabID("privacy.ghostExceptions")
    public static let privacySendDelay = VGMenuTabID("privacy.sendDelay")
    public static let privacySpoofing = VGMenuTabID("privacy.spoofing")
    public static let privacyAnonymousMode = VGMenuTabID("privacy.anonymousMode")
    // Messages
    public static let messagesAntiDelete = VGMenuTabID("messages.antiDelete")
    public static let messagesRestrictions = VGMenuTabID("messages.restrictions")
    public static let messagesSending = VGMenuTabID("messages.sending")
    public static let messagesTranslation = VGMenuTabID("messages.translation")
    public static let messagesMenuGestures = VGMenuTabID("messages.menuGestures")
    public static let messagesExport = VGMenuTabID("messages.export")
    public static let messagesEncryption = VGMenuTabID("messages.encryption")
    // Media and calls
    public static let mediaVoice = VGMenuTabID("media.voice")
    public static let mediaCameraVideoMessages = VGMenuTabID("media.cameraVideoMessages")
    public static let mediaCalls = VGMenuTabID("media.calls")
    public static let mediaDownloads = VGMenuTabID("media.downloads")
    // Appearance
    public static let appearanceMessages = VGMenuTabID("appearance.messages")
    public static let appearanceChatList = VGMenuTabID("appearance.chatList")
    public static let appearancePanels = VGMenuTabID("appearance.panels")
    public static let appearanceThemeBackground = VGMenuTabID("appearance.themeBackground")
    public static let appearanceIcons = VGMenuTabID("appearance.icons")
    public static let appearanceProfileSettings = VGMenuTabID("appearance.profileSettings")
    // Security
    public static let securityChatProtection = VGMenuTabID("security.chatProtection")
    public static let securityPasscode = VGMenuTabID("security.passcode")
    public static let securityAccounts = VGMenuTabID("security.accounts")
    public static let securityAntiScam = VGMenuTabID("security.antiScam")
    // More
    public static let moreVpn = VGMenuTabID("more.vpn")
    public static let moreAI = VGMenuTabID("more.ai")
    public static let morePlugins = VGMenuTabID("more.plugins")
    public static let moreFakeGifts = VGMenuTabID("more.fakeGifts")
    public static let moreVengramSettings = VGMenuTabID("more.vengramSettings")
    public static let moreAbout = VGMenuTabID("more.about")
}

extension VGMenuSectionID {
    // Category screens
    public static let privacyPreview = VGMenuSectionID("privacy.preview")
    public static let privacyGhostMode = VGMenuSectionID("privacy.ghostMode")
    public static let privacyTabs = VGMenuSectionID("privacy.tabs")
    public static let privacyTraces = VGMenuSectionID("privacy.traces")
    public static let messagesPreview = VGMenuSectionID("messages.preview")
    public static let messagesTabs = VGMenuSectionID("messages.tabs")
    public static let messagesChats = VGMenuSectionID("messages.chats")
    public static let mediaTabs = VGMenuSectionID("media.tabs")
    public static let appearanceTabs = VGMenuSectionID("appearance.tabs")
    public static let securityTabs = VGMenuSectionID("security.tabs")
    public static let moreTabs = VGMenuSectionID("more.tabs")
    // «Настройки Vengram» and «О приложении»
    public static let vengramSettingsLanguage = VGMenuSectionID("more.vengramSettings.language")
    public static let vengramSettingsData = VGMenuSectionID("more.vengramSettings.data")
    public static let aboutInfo = VGMenuSectionID("more.about.info")
    public static let aboutLinks = VGMenuSectionID("more.about.links")
    public static let aboutLicense = VGMenuSectionID("more.about.license")

    /// `<tab>.preview`, order 100 on the tab screen.
    public static func preview(of tab: VGMenuTabID) -> VGMenuSectionID {
        return VGMenuSectionID(tab.rawValue + ".preview")
    }

    /// `<tab>.main`, order 200 on the tab screen.
    public static func main(of tab: VGMenuTabID) -> VGMenuSectionID {
        return VGMenuSectionID(tab.rawValue + ".main")
    }
}

private struct VGSkeletonTab {
    let id: VGMenuTabID
    let section: VGMenuSectionID
    let order: Int
    let title: () -> String
    let info: () -> String
    let icon: VGMenuIcon
    let emoji: String
}

private func vgSkeletonTabs() -> [VGSkeletonTab] {
    return [
        VGSkeletonTab(id: .privacyGhostExceptions, section: .privacyTabs, order: 100, title: { VGStrings.Menu.Tab.Privacy.ghostExceptions }, info: { VGStrings.Menu.Tab.Privacy.ghostExceptionsInfo }, icon: .bundle("Chat/Context Menu/Eye"), emoji: "👥"),
        VGSkeletonTab(id: .privacySendDelay, section: .privacyTabs, order: 200, title: { VGStrings.Menu.Tab.Privacy.sendDelay }, info: { VGStrings.Menu.Tab.Privacy.sendDelayInfo }, icon: .bundle("Chat/Context Menu/Schedule"), emoji: "⏳"),
        VGSkeletonTab(id: .privacySpoofing, section: .privacyTabs, order: 300, title: { VGStrings.Menu.Tab.Privacy.spoofing }, info: { VGStrings.Menu.Tab.Privacy.spoofingInfo }, icon: .bundle("Chat/Context Menu/Replace"), emoji: "🎭"),
        VGSkeletonTab(id: .privacyAnonymousMode, section: .privacyTabs, order: 400, title: { VGStrings.Menu.Tab.Privacy.anonymousMode }, info: { VGStrings.Menu.Tab.Privacy.anonymousModeInfo }, icon: .bundle("Chat/Context Menu/EyeLocked"), emoji: "🕶"),

        VGSkeletonTab(id: .messagesAntiDelete, section: .messagesTabs, order: 100, title: { VGStrings.Menu.Tab.Messages.antiDelete }, info: { VGStrings.Menu.Tab.Messages.antiDeleteInfo }, icon: .bundle("Chat/Context Menu/Delete"), emoji: "🗑"),
        VGSkeletonTab(id: .messagesRestrictions, section: .messagesTabs, order: 200, title: { VGStrings.Menu.Tab.Messages.restrictions }, info: { VGStrings.Menu.Tab.Messages.restrictionsInfo }, icon: .bundle("Chat/Context Menu/Copy"), emoji: "🔓"),
        VGSkeletonTab(id: .messagesSending, section: .messagesTabs, order: 300, title: { VGStrings.Menu.Tab.Messages.sending }, info: { VGStrings.Menu.Tab.Messages.sendingInfo }, icon: .bundle("Chat/Context Menu/FormatText"), emoji: "✉️"),
        VGSkeletonTab(id: .messagesTranslation, section: .messagesTabs, order: 400, title: { VGStrings.Menu.Tab.Messages.translation }, info: { VGStrings.Menu.Tab.Messages.translationInfo }, icon: .bundle("Chat/Context Menu/Translate"), emoji: "🌐"),
        VGSkeletonTab(id: .messagesMenuGestures, section: .messagesTabs, order: 500, title: { VGStrings.Menu.Tab.Messages.menuGestures }, info: { VGStrings.Menu.Tab.Messages.menuGesturesInfo }, icon: .bundle("Chat/Context Menu/List"), emoji: "👆"),
        VGSkeletonTab(id: .messagesExport, section: .messagesTabs, order: 600, title: { VGStrings.Menu.Tab.Messages.export }, info: { VGStrings.Menu.Tab.Messages.exportInfo }, icon: .bundle("Chat/Context Menu/Share"), emoji: "📦"),
        VGSkeletonTab(id: .messagesEncryption, section: .messagesTabs, order: 650, title: { VGStrings.Menu.Tab.Messages.encryption }, info: { VGStrings.Menu.Tab.Messages.encryptionInfo }, icon: .bundle("Chat/Context Menu/Lock"), emoji: "🔏"),

        VGSkeletonTab(id: .mediaVoice, section: .mediaTabs, order: 100, title: { VGStrings.Menu.Tab.Media.voice }, info: { VGStrings.Menu.Tab.Media.voiceInfo }, icon: .bundle("Chat/Context Menu/VoiceChat"), emoji: "🎙"),
        VGSkeletonTab(id: .mediaCameraVideoMessages, section: .mediaTabs, order: 200, title: { VGStrings.Menu.Tab.Media.cameraVideoMessages }, info: { VGStrings.Menu.Tab.Media.cameraVideoMessagesInfo }, icon: .bundle("Chat/Context Menu/Camera"), emoji: "📹"),
        VGSkeletonTab(id: .mediaCalls, section: .mediaTabs, order: 300, title: { VGStrings.Menu.Tab.Media.calls }, info: { VGStrings.Menu.Tab.Media.callsInfo }, icon: .bundle("Chat/Context Menu/PhoneCall"), emoji: "📞"),
        VGSkeletonTab(id: .mediaDownloads, section: .mediaTabs, order: 400, title: { VGStrings.Menu.Tab.Media.downloads }, info: { VGStrings.Menu.Tab.Media.downloadsInfo }, icon: .bundle("Chat/Context Menu/Download"), emoji: "⚡️"),

        VGSkeletonTab(id: .appearanceMessages, section: .appearanceTabs, order: 100, title: { VGStrings.Menu.Tab.Appearance.messages }, info: { VGStrings.Menu.Tab.Appearance.messagesInfo }, icon: .bundle("Chat/Context Menu/MessageBubble"), emoji: "💬"),
        VGSkeletonTab(id: .appearanceChatList, section: .appearanceTabs, order: 200, title: { VGStrings.Menu.Tab.Appearance.chatList }, info: { VGStrings.Menu.Tab.Appearance.chatListInfo }, icon: .bundle("Chat/Context Menu/Chats"), emoji: "📋"),
        VGSkeletonTab(id: .appearancePanels, section: .appearanceTabs, order: 300, title: { VGStrings.Menu.Tab.Appearance.panels }, info: { VGStrings.Menu.Tab.Appearance.panelsInfo }, icon: .bundle("Chat/Context Menu/AlignBottom"), emoji: "🧩"),
        VGSkeletonTab(id: .appearanceThemeBackground, section: .appearanceTabs, order: 400, title: { VGStrings.Menu.Tab.Appearance.themeBackground }, info: { VGStrings.Menu.Tab.Appearance.themeBackgroundInfo }, icon: .bundle("Chat/Context Menu/ApplyTheme"), emoji: "🎨"),
        VGSkeletonTab(id: .appearanceIcons, section: .appearanceTabs, order: 500, title: { VGStrings.Menu.Tab.Appearance.icons }, info: { VGStrings.Menu.Tab.Appearance.iconsInfo }, icon: .bundle("Chat/Context Menu/Apps"), emoji: "🖼"),
        VGSkeletonTab(id: .appearanceProfileSettings, section: .appearanceTabs, order: 600, title: { VGStrings.Menu.Tab.Appearance.profileSettings }, info: { VGStrings.Menu.Tab.Appearance.profileSettingsInfo }, icon: .bundle("Chat/Context Menu/User"), emoji: "🪪"),

        VGSkeletonTab(id: .securityChatProtection, section: .securityTabs, order: 100, title: { VGStrings.Menu.Tab.Security.chatProtection }, info: { VGStrings.Menu.Tab.Security.chatProtectionInfo }, icon: .bundle("Chat/Context Menu/Lock"), emoji: "🔐"),
        VGSkeletonTab(id: .securityPasscode, section: .securityTabs, order: 300, title: { VGStrings.Menu.Tab.Security.passcode }, info: { VGStrings.Menu.Tab.Security.passcodeInfo }, icon: .bundle("Chat/Context Menu/FaceId"), emoji: "🔢"),
        VGSkeletonTab(id: .securityAccounts, section: .securityTabs, order: 400, title: { VGStrings.Menu.Tab.Security.accounts }, info: { VGStrings.Menu.Tab.Security.accountsInfo }, icon: .bundle("Chat/Context Menu/AddUser"), emoji: "👤"),
        VGSkeletonTab(id: .securityAntiScam, section: .securityTabs, order: 500, title: { VGStrings.Menu.Tab.Security.antiScam }, info: { VGStrings.Menu.Tab.Security.antiScamInfo }, icon: .bundle("Chat/Context Menu/Report"), emoji: "🛡️"),

        VGSkeletonTab(id: .moreVpn, section: .moreTabs, order: 100, title: { VGStrings.Menu.Tab.More.vpn }, info: { VGStrings.Menu.Tab.More.vpnInfo }, icon: .bundle("Chat/Context Menu/Globe"), emoji: "🛡"),
        VGSkeletonTab(id: .moreAI, section: .moreTabs, order: 150, title: { VGStrings.Menu.Tab.More.ai }, info: { VGStrings.Menu.Tab.More.aiInfo }, icon: .bundle("Chat/Context Menu/Bots"), emoji: "🤖"),
        VGSkeletonTab(id: .morePlugins, section: .moreTabs, order: 200, title: { VGStrings.Menu.Tab.More.plugins }, info: { VGStrings.Menu.Tab.More.pluginsInfo }, icon: .bundle("Chat/Context Menu/Apps"), emoji: "🧩"),
        VGSkeletonTab(id: .moreFakeGifts, section: .moreTabs, order: 300, title: { VGStrings.Menu.Tab.More.fakeGifts }, info: { VGStrings.Menu.Tab.More.fakeGiftsInfo }, icon: .bundle("Chat/Context Menu/Gift"), emoji: "🎁"),
        VGSkeletonTab(id: .moreVengramSettings, section: .moreTabs, order: 400, title: { VGStrings.Menu.Tab.More.vengramSettings }, info: { VGStrings.Menu.Tab.More.vengramSettingsInfo }, icon: .bundle("Chat/Context Menu/Settings"), emoji: "⚙️"),
        VGSkeletonTab(id: .moreAbout, section: .moreTabs, order: 500, title: { VGStrings.Menu.Tab.More.about }, info: { VGStrings.Menu.Tab.More.aboutInfo }, icon: .bundle("Chat/Context Menu/Info"), emoji: "🖤")
    ]
}

func vgRegisterMenuSkeleton() {
    // Category screens.
    VGMenuRegistry.register(section: VGMenuSectionDescriptor(id: .privacyPreview, screen: .category(.privacy), order: 100))
    VGMenuRegistry.register(section: VGMenuSectionDescriptor(id: .privacyGhostMode, screen: .category(.privacy), order: 200, header: { VGStrings.Menu.Section.Privacy.ghostMode }))
    VGMenuRegistry.register(section: VGMenuSectionDescriptor(id: .privacyTabs, screen: .category(.privacy), order: 300))
    VGMenuRegistry.register(section: VGMenuSectionDescriptor(id: .privacyTraces, screen: .category(.privacy), order: 400, header: { VGStrings.Menu.Section.Privacy.traces }))

    VGMenuRegistry.register(section: VGMenuSectionDescriptor(id: .messagesPreview, screen: .category(.messages), order: 100))
    VGMenuRegistry.register(section: VGMenuSectionDescriptor(id: .messagesTabs, screen: .category(.messages), order: 200))
    VGMenuRegistry.register(section: VGMenuSectionDescriptor(id: .messagesChats, screen: .category(.messages), order: 300, header: { VGStrings.Menu.Section.Messages.chats }))

    VGMenuRegistry.register(section: VGMenuSectionDescriptor(id: .mediaTabs, screen: .category(.media), order: 100))
    VGMenuRegistry.register(section: VGMenuSectionDescriptor(id: .appearanceTabs, screen: .category(.appearance), order: 100))
    VGMenuRegistry.register(section: VGMenuSectionDescriptor(id: .securityTabs, screen: .category(.security), order: 100))
    VGMenuRegistry.register(section: VGMenuSectionDescriptor(id: .moreTabs, screen: .category(.more), order: 100))

    // Tabs, their links and their default sections.
    for tab in vgSkeletonTabs() {
        let emoji = tab.emoji
        let info = tab.info
        VGMenuRegistry.register(
            tab: VGMenuTabDescriptor(
                id: tab.id,
                parent: VGMenuStorage.shared.sectionsById[tab.section]?.screen ?? .root,
                title: tab.title,
                topView: VGMenuTopView(content: .emoji(emoji), text: info),
                searchKeywords: { [info()] }
            ),
            linkIn: tab.section,
            order: tab.order,
            subtitle: info,
            icon: tab.icon
        )
        VGMenuRegistry.register(section: VGMenuSectionDescriptor(id: .preview(of: tab.id), screen: .tab(tab.id), order: 100))
        VGMenuRegistry.register(section: VGMenuSectionDescriptor(id: .main(of: tab.id), screen: .tab(tab.id), order: 200))
    }

    // «Настройки Vengram» and «О приложении» carry W1-3's own rows (see VGSettingsDataScreens.swift).
    VGMenuRegistry.register(section: VGMenuSectionDescriptor(id: .vengramSettingsLanguage, screen: .tab(.moreVengramSettings), order: 300, header: { VGStrings.Menu.Settings.languageHeader }, footer: { _ in VGStrings.Menu.Settings.languageFooter }))
    VGMenuRegistry.register(section: VGMenuSectionDescriptor(id: .vengramSettingsData, screen: .tab(.moreVengramSettings), order: 400, header: { VGStrings.Menu.Settings.dataHeader }, footer: { _ in VGStrings.Menu.Settings.dataFooter }))
    VGMenuRegistry.register(section: VGMenuSectionDescriptor(id: .aboutInfo, screen: .tab(.moreAbout), order: 300))
    VGMenuRegistry.register(section: VGMenuSectionDescriptor(id: .aboutLinks, screen: .tab(.moreAbout), order: 400, header: { VGStrings.Menu.Root.links }))
    VGMenuRegistry.register(section: VGMenuSectionDescriptor(id: .aboutLicense, screen: .tab(.moreAbout), order: 500, header: { VGStrings.Menu.About.licenseHeader }, footer: { _ in VGStrings.Menu.About.licenseFooter }))
}
