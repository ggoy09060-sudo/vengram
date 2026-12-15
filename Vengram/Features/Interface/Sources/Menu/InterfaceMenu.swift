import Foundation
import UIKit
import Display
import TelegramPresentationData
import AccountContext
import SettingsUI
import VGCore
import VGSettingsUI
import VGFeaturesShared

/// The zone's part of the menu: «Оформление › Список чатов / Панели / Иконки» and the Settings
/// half of «Профиль и Настройки». Every setting has one row; every row applies at once except the
/// app icon (iOS asks itself) — nothing here restarts the app.
enum InterfaceMenu {
    private static let chatListStories = VGMenuSectionID("appearance.chatList.stories")
    private static let chatListPreviews = VGMenuSectionID("appearance.chatList.previews")
    private static let chatListAvatars = VGMenuSectionID("appearance.chatList.avatars")
    private static let chatListFolders = VGMenuSectionID("appearance.chatList.folders")
    private static let panelsTabBarPreview = VGMenuSectionID("appearance.panels.tabBarPreview")
    private static let panelsTabBar = VGMenuSectionID("appearance.panels.tabBar")
    private static let panelsInput = VGMenuSectionID("appearance.panels.input")
    private static let panelsInputPreview = VGMenuSectionID("appearance.panels.inputPreview")
    private static let panelsTyping = VGMenuSectionID("appearance.panels.typing")
    private static let panelsButtons = VGMenuSectionID("appearance.panels.buttons")
    private static let panelsReactions = VGMenuSectionID("appearance.panels.reactions")
    private static let iconsBadge = VGMenuSectionID("appearance.icons.badge")
    private static let settingsTab = VGMenuSectionID("appearance.profileSettings.settingsTab")

    static func register() {
        InterfaceMenu.registerChatList()
        InterfaceMenu.registerPanels()
        InterfaceMenu.registerIcons()
        InterfaceMenu.registerSettingsTab()
    }

    private static func percent(_ value: Double) -> String {
        return VGStrings.Interface.Menu.percent(value: "\(Int(value.rounded()))")
    }

    private static func points(_ value: Double) -> String {
        return VGStrings.Interface.Menu.points(value: "\(Int(value.rounded()))")
    }

    private static func options(_ values: [String], title: @escaping (String) -> String) -> [VGMenuChoiceOption] {
        return values.map { value in
            return VGMenuChoiceOption(value: value, title: { title(value) })
        }
    }

    // MARK: Список чатов

    private static func registerChatList() {
        let tab = VGMenuTabID.appearanceChatList
        let main = VGMenuSectionID.main(of: tab)

        VGMenuRegistry.register(VGMenuRow(
            id: "interface.chatList.preview",
            section: .preview(of: tab),
            order: 100,
            title: { "" },
            kind: .preview(.miniChatList(VGMiniChatListConfiguration(scope: "interface.chatList", height: 228.0, rows: { _ in
                return VGPreviewChatListRow.samples()
            })))
        ))
        // Hidden previews show in the mini list the way they do in the real one.
        VGPreviewModifiers.registerChatListModifier(id: "interface.hidePreview", order: 100, { rows, context in
            guard context.previewScope == "interface.chatList", InterfaceSettings.hidePreview.value, InterfaceSettings.hidePreviewScope.value == "all" else {
                return
            }
            for index in rows.indices {
                rows[index].text = ""
                rows[index].authorName = nil
            }
        })

        let toggles: [(String, Int, () -> String, (() -> String)?, VGSetting<Bool>, () -> [String])] = [
            ("interface.chatList.compact", 200, { VGStrings.Interface.Menu.compactList }, { VGStrings.Interface.Menu.compactListInfo }, InterfaceSettings.compactList, { [] }),
            ("interface.chatList.senderAvatars", 600, { VGStrings.Interface.Menu.senderAvatars }, { VGStrings.Interface.Menu.senderAvatarsInfo }, InterfaceSettings.senderAvatars, { [] }),
            ("interface.chatList.hideEmojiStatus", 700, { VGStrings.Interface.Menu.hideEmojiStatus }, nil, InterfaceSettings.hideEmojiStatus, { [] }),
            ("interface.chatList.hideSearchField", 800, { VGStrings.Interface.Menu.hideSearchField }, { VGStrings.Interface.Menu.hideSearchFieldInfo }, InterfaceSettings.hideSearchField, { [] }),
            ("interface.chatList.searchById", 900, { VGStrings.Interface.Menu.searchById }, { VGStrings.Interface.Menu.searchByIdInfo }, InterfaceSettings.searchById, { [] }),
            ("interface.chatList.hideConnectionText", 1000, { VGStrings.Interface.Menu.hideConnectionText }, { VGStrings.Interface.Menu.hideConnectionTextInfo }, InterfaceSettings.hideConnectionText, { [] }),
            ("interface.chatList.hideProxySponsor", 1200, { VGStrings.Interface.Menu.hideProxySponsor }, { VGStrings.Interface.Menu.hideProxySponsorInfo }, InterfaceSettings.hideProxySponsor, { [] })
        ]
        for (id, order, title, subtitle, setting, keywords) in toggles {
            VGMenuRegistry.register(VGMenuRow(id: id, section: main, order: order, title: title, subtitle: subtitle, kind: .toggle(.global(setting)), searchKeywords: keywords))
        }
        VGMenuRegistry.register(VGMenuRow(id: "interface.chatList.previewLines", section: main, order: 300, title: { VGStrings.Interface.Menu.previewLines }, kind: .discreteChoice(.global(InterfaceSettings.previewLines), options: InterfaceMenu.options(["1", "2", "3"], title: { VGStrings.Interface.Menu.number(value: $0) }))))
        VGMenuRegistry.register(VGMenuRow(id: "interface.chatList.rowScale", section: main, order: 400, title: { VGStrings.Interface.Menu.rowScale }, kind: .choice(.global(InterfaceSettings.rowScale), options: InterfaceMenu.options(VGChatListFeature.rowScaleOptions, title: { InterfaceMenu.percent(Double($0) ?? 100.0) }))))
        VGMenuRegistry.register(VGMenuRow(id: "interface.chatList.avatarScale", section: main, order: 500, title: { VGStrings.Interface.Menu.avatarScale }, kind: .choice(.global(InterfaceSettings.avatarScale), options: InterfaceMenu.options(VGChatListFeature.avatarScaleOptions, title: { InterfaceMenu.percent(Double($0) ?? 100.0) }))))
        VGMenuRegistry.register(VGMenuRow(id: "interface.chatList.swipeActions", section: main, order: 1100, title: { VGStrings.Interface.Menu.swipeActions }, kind: .choice(.global(InterfaceSettings.swipeActions), options: [
            VGMenuChoiceOption(value: "all", title: { VGStrings.Interface.Menu.swipeAll }),
            VGMenuChoiceOption(value: "noDelete", title: { VGStrings.Interface.Menu.swipeNoDelete }),
            VGMenuChoiceOption(value: "none", title: { VGStrings.Interface.Menu.swipeNone })
        ])))

        // Stories
        VGMenuRegistry.register(section: VGMenuSectionDescriptor(id: InterfaceMenu.chatListStories, screen: .tab(tab), order: 300, header: { VGStrings.Interface.Menu.storiesHeader }))
        VGMenuRegistry.register(VGMenuRow(id: "interface.chatList.hideStories", section: InterfaceMenu.chatListStories, order: 100, title: { VGStrings.Interface.Menu.hideStories }, kind: .toggle(.global(InterfaceSettings.hideStories))))
        VGMenuRegistry.register(VGMenuRow(id: "interface.chatList.hideStoryRings", section: InterfaceMenu.chatListStories, order: 200, title: { VGStrings.Interface.Menu.hideStoryRings }, kind: .toggle(.global(InterfaceSettings.hideStoryRings))))
        VGMenuRegistry.register(VGMenuRow(id: "interface.chatList.disableStoryCameraSwipe", section: InterfaceMenu.chatListStories, order: 300, title: { VGStrings.Interface.Menu.disableStoryCameraSwipe }, subtitle: { VGStrings.Interface.Menu.disableStoryCameraSwipeInfo }, kind: .toggle(.global(InterfaceSettings.disableStoryCameraSwipe))))
        let ringColors: [(String, () -> String)] = [
            ("", { VGStrings.Interface.Menu.colorTheme }),
            ("3390EC", { VGStrings.Interface.Menu.colorBlue }),
            ("34C759", { VGStrings.Interface.Menu.colorGreen }),
            ("FF9500", { VGStrings.Interface.Menu.colorOrange }),
            ("FF2D55", { VGStrings.Interface.Menu.colorPink }),
            ("AF52DE", { VGStrings.Interface.Menu.colorPurple }),
            ("FFFFFF", { VGStrings.Interface.Menu.colorWhite }),
            ("8E8E93", { VGStrings.Interface.Menu.colorGray })
        ]
        VGMenuRegistry.register(VGMenuRow(id: "interface.avatars.storyRingColor", section: InterfaceMenu.chatListStories, order: 400, title: { VGStrings.Interface.Menu.storyRingColor }, kind: .choice(.global(InterfaceSettings.storyRingColor), options: ringColors.map { VGMenuChoiceOption(value: $0.0, title: $0.1) }), isVisible: { _ in !InterfaceSettings.hideStoryRings.value }))

        // Message previews
        VGMenuRegistry.register(section: VGMenuSectionDescriptor(id: InterfaceMenu.chatListPreviews, screen: .tab(tab), order: 400, header: { VGStrings.Interface.Menu.previewsHeader }))
        VGMenuRegistry.register(VGMenuRow(id: "interface.chatList.hidePreview", section: InterfaceMenu.chatListPreviews, order: 100, title: { VGStrings.Interface.Menu.hidePreview }, subtitle: { VGStrings.Interface.Menu.hidePreviewInfo }, kind: .toggle(.global(InterfaceSettings.hidePreview))))
        VGMenuRegistry.register(VGMenuRow(id: "interface.chatList.hidePreviewScope", section: InterfaceMenu.chatListPreviews, order: 200, title: { VGStrings.Interface.Menu.hidePreviewScope }, kind: .choice(.global(InterfaceSettings.hidePreviewScope), options: [
            VGMenuChoiceOption(value: "all", title: { VGStrings.Interface.Menu.scopeAll }),
            VGMenuChoiceOption(value: "selected", title: { VGStrings.Interface.Menu.scopeSelected })
        ]), isVisible: { _ in InterfaceSettings.hidePreview.value }))
        VGMenuRegistry.register(VGMenuRow(id: "interface.chatList.hidePreviewPeers", section: InterfaceMenu.chatListPreviews, order: 300, title: { VGStrings.Interface.ChatList.hiddenPreviewChats }, kind: .action({ menu in
            menu.push(VGHiddenPreviewScreens.makeScreen(context: menu.context))
        }), isVisible: { _ in InterfaceSettings.hidePreview.value && InterfaceSettings.hidePreviewScope.value == "selected" }, label: { menu in
            let count = InterfaceSettings.hidePreviewPeers.value(for: menu.accountID).count
            return count == 0 ? nil : "\(count)"
        }))

        // Avatars
        VGMenuRegistry.register(section: VGMenuSectionDescriptor(id: InterfaceMenu.chatListAvatars, screen: .tab(tab), order: 500, header: { VGStrings.Interface.Menu.avatarsHeader }, footer: { _ in VGStrings.Interface.Menu.avatarsFooter }))
        // One row since 2026-10-27: the circle is the first stop, the square the last.
        VGMenuRegistry.register(VGMenuRow(id: "interface.avatars.corners", section: InterfaceMenu.chatListAvatars, order: 100, title: { VGStrings.Interface.Menu.squareness }, kind: .discreteChoice(.global(InterfaceSettings.avatarCorners), options: [
            VGMenuChoiceOption(value: VGAvatarCorners.round, title: { VGStrings.Interface.Menu.squarenessNone }),
            VGMenuChoiceOption(value: "25", title: { VGStrings.Interface.Menu.squarenessSlight }),
            VGMenuChoiceOption(value: "50", title: { VGStrings.Interface.Menu.squarenessMedium }),
            VGMenuChoiceOption(value: "75", title: { VGStrings.Interface.Menu.squarenessStrong }),
            VGMenuChoiceOption(value: "100", title: { VGStrings.Interface.Menu.squarenessFull })
        ]), searchKeywords: { [VGStrings.Interface.Menu.squarenessKeywords] }))
        // Forums are drawn as circles with any corner setting, so the switch is always shown.
        VGMenuRegistry.register(VGMenuRow(id: "interface.avatars.roundInForums", section: InterfaceMenu.chatListAvatars, order: 200, title: { VGStrings.Interface.Menu.roundInForums }, kind: .toggle(.global(InterfaceSettings.roundAvatarsInForums))))

        // Folders
        VGMenuRegistry.register(section: VGMenuSectionDescriptor(id: InterfaceMenu.chatListFolders, screen: .tab(tab), order: 600, header: { VGStrings.Interface.Menu.foldersHeader }))
        VGMenuRegistry.register(VGMenuRow(id: "interface.folders.hideAllChats", section: InterfaceMenu.chatListFolders, order: 100, title: { VGStrings.Interface.Menu.hideAllChats }, subtitle: { VGStrings.Interface.Menu.hideAllChatsInfo }, kind: .toggle(.global(InterfaceSettings.hideAllChats))))
        VGMenuRegistry.register(VGMenuRow(id: "interface.folders.allChatsTitle", section: InterfaceMenu.chatListFolders, order: 200, title: { VGStrings.Interface.Menu.allChatsTitle }, kind: .choice(.global(InterfaceSettings.allChatsTitle), options: [
            VGMenuChoiceOption(value: "default", title: { VGStrings.Interface.Menu.allChatsTitleDefault }),
            VGMenuChoiceOption(value: "long", title: { VGStrings.Interface.Menu.allChatsTitleLong })
        ]), isVisible: { _ in !InterfaceSettings.hideAllChats.value }))
        VGMenuRegistry.register(VGMenuRow(id: "interface.folders.compactTabs", section: InterfaceMenu.chatListFolders, order: 300, title: { VGStrings.Interface.Menu.compactFolderTabs }, kind: .toggle(.global(InterfaceSettings.compactFolderTabs))))
        VGMenuRegistry.register(VGMenuRow(id: "interface.folders.atBottom", section: InterfaceMenu.chatListFolders, order: 400, title: { VGStrings.Interface.Menu.foldersAtBottom }, subtitle: { VGStrings.Interface.Menu.foldersAtBottomInfo }, kind: .toggle(.global(InterfaceSettings.foldersAtBottom))))
        VGMenuRegistry.register(VGMenuRow(id: "interface.folders.barHeightOffset", section: InterfaceMenu.chatListFolders, order: 500, title: { VGStrings.Interface.Menu.folderBarHeight }, kind: .slider(.global(InterfaceSettings.folderBarHeightOffset), range: 0.0 ... 24.0, step: 1.0, format: InterfaceMenu.points)))
        VGMenuRegistry.register(VGMenuRow(id: "interface.folders.rememberLast", section: InterfaceMenu.chatListFolders, order: 600, title: { VGStrings.Interface.Menu.rememberLastFolder }, subtitle: { VGStrings.Interface.Menu.rememberLastFolderInfo }, kind: .toggle(.global(InterfaceSettings.rememberLastFolder))))
    }

    // MARK: Панели

    private static func registerPanels() {
        let tab = VGMenuTabID.appearancePanels

        // Two previews, each under its section's header and over its rows (owner, builds 188–189): the
        // tab bar, the input field.
        VGMenuRegistry.register(section: VGMenuSectionDescriptor(id: InterfaceMenu.panelsTabBarPreview, screen: .tab(tab), order: 240, header: { VGStrings.Interface.Menu.tabBarHeader }))
        VGMenuRegistry.register(VGMenuRow(id: "interface.panels.preview", section: InterfaceMenu.panelsTabBarPreview, order: 100, title: { "" }, kind: .preview(.custom(height: VGTabBarPreviewView.height, make: { _ in
            return VGTabBarPreviewView(frame: CGRect())
        }))))

        let main = InterfaceMenu.panelsTabBar
        VGMenuRegistry.register(section: VGMenuSectionDescriptor(id: main, screen: .tab(tab), order: 250))
        VGMenuRegistry.register(VGMenuRow(id: "interface.tabBar.organizer", section: main, order: 100, title: { VGStrings.Interface.TabBar.organizerTitle }, subtitle: { VGStrings.Interface.Menu.tabOrganizerInfo }, kind: .action({ menu in
            menu.push(VGTabBarScreens.makeOrganizer(context: menu.context))
        }), searchKeywords: { [VGStrings.Interface.Menu.tabKeywords] }, label: { _ in
            let changed = !InterfaceSettings.tabOrder.isDefault || !InterfaceSettings.tabTitles.isDefault || !InterfaceSettings.hiddenTabs.isDefault
            return changed ? VGStrings.Interface.Menu.changedLabel : nil
        }))
        VGMenuRegistry.register(VGMenuRow(id: "interface.tabBar.hideTitles", section: main, order: 200, title: { VGStrings.Interface.Menu.hideTabTitles }, subtitle: { VGStrings.Interface.Menu.hideTabTitlesInfo }, kind: .toggle(.global(InterfaceSettings.hideTabTitles))))
        VGMenuRegistry.register(VGMenuRow(id: "interface.tabBar.wide", section: main, order: 300, title: { VGStrings.Interface.Menu.wideTabBar }, kind: .toggle(.global(InterfaceSettings.wideTabBar))))
        VGMenuRegistry.register(VGMenuRow(id: "interface.tabBar.search", section: main, order: 350, title: { VGStrings.Interface.Menu.tabBarSearch }, subtitle: { VGStrings.Interface.Menu.tabBarSearchInfo }, kind: .toggle(.global(InterfaceSettings.tabBarSearch)), searchKeywords: { [VGStrings.Interface.Menu.tabKeywords] }))
        VGMenuRegistry.register(VGMenuRow(id: "interface.tabBar.hide", section: main, order: 400, title: { VGStrings.Interface.Menu.hideTabBar }, subtitle: { VGStrings.Interface.Menu.hideTabBarInfo }, kind: .toggle(.global(InterfaceSettings.hideTabBar))))
        VGMenuRegistry.register(VGMenuRow(id: "interface.tabBar.heightOffset", section: main, order: 500, title: { VGStrings.Interface.Menu.tabBarHeight }, kind: .slider(.global(InterfaceSettings.tabBarHeightOffset), range: VGTabBarLayout.heightOffsetRange, step: 1.0, format: InterfaceMenu.points), isVisible: { _ in !InterfaceSettings.hideTabBar.value }))
        VGMenuRegistry.register(VGMenuRow(id: "interface.tabBar.bottomOffset", section: main, order: 600, title: { VGStrings.Interface.Menu.tabBarLift }, kind: .slider(.global(InterfaceSettings.tabBarBottomOffset), range: VGTabBarLayout.bottomOffsetRange, step: 1.0, format: InterfaceMenu.points), isVisible: { _ in !InterfaceSettings.hideTabBar.value }))

        // Input field
        VGMenuRegistry.register(section: VGMenuSectionDescriptor(id: InterfaceMenu.panelsInputPreview, screen: .tab(tab), order: 290, header: { VGStrings.Interface.Menu.inputHeader }))
        VGMenuRegistry.register(VGMenuRow(id: "interface.panels.inputPreview", section: InterfaceMenu.panelsInputPreview, order: 100, title: { "" }, kind: .preview(.custom(height: VGInputBarPreviewView.height, make: { _ in
            return VGInputBarPreviewView(frame: CGRect())
        }))))
        VGMenuRegistry.register(section: VGMenuSectionDescriptor(id: InterfaceMenu.panelsInput, screen: .tab(tab), order: 300))
        VGMenuRegistry.register(VGMenuRow(id: "interface.inputBar.editor", section: InterfaceMenu.panelsInput, order: 100, title: { VGStrings.Interface.Menu.inputEditor }, subtitle: { VGStrings.Interface.Menu.inputEditorInfo }, kind: .action({ menu in
            VGInputBarEditor.start(context: menu.context, navigationController: menu.navigationController)
        }), label: { _ in
            return InterfaceSettings.inputBarGeometry.isDefault ? nil : VGStrings.Interface.Menu.changedLabel
        }))
        VGMenuRegistry.register(VGMenuRow(id: "interface.inputBar.characterCounter", section: InterfaceMenu.panelsInput, order: 200, title: { VGStrings.Interface.Menu.characterCounter }, subtitle: { VGStrings.Interface.Menu.characterCounterInfo }, kind: .toggle(.global(InterfaceSettings.characterCounter))))
        VGMenuRegistry.register(VGMenuRow(id: "interface.inputBar.formattingToolbar", section: InterfaceMenu.panelsInput, order: 300, title: { VGStrings.Interface.Menu.formattingToolbar }, subtitle: { VGStrings.Interface.Menu.formattingToolbarInfo }, kind: .toggle(.global(InterfaceSettings.formattingToolbar))))
        VGMenuRegistry.register(VGMenuRow(id: "interface.inputBar.autoFormatting", section: InterfaceMenu.panelsInput, order: 400, title: { VGStrings.Interface.Menu.autoFormatting }, subtitle: { VGStrings.Interface.Menu.autoFormattingInfo }, kind: .toggle(.global(InterfaceSettings.autoFormatting))))
        VGMenuRegistry.register(VGMenuRow(id: "interface.inputBar.autoFormattingStyle", section: InterfaceMenu.panelsInput, order: 500, title: { VGStrings.Interface.Menu.autoFormattingStyle }, kind: .choice(.global(InterfaceSettings.autoFormattingStyle), options: InterfaceMenu.options(VGAutoFormatting.styles, title: VGAutoFormatting.title)), isVisible: { _ in InterfaceSettings.autoFormatting.value }))
        VGMenuRegistry.register(VGMenuRow(id: "interface.inputBar.emojiTabFirst", section: InterfaceMenu.panelsInput, order: 600, title: { VGStrings.Interface.Menu.emojiTabFirst }, kind: .toggle(.global(InterfaceSettings.emojiTabFirst))))
        VGMenuRegistry.register(VGMenuRow(id: "interface.inputBar.standardEmojiFirst", section: InterfaceMenu.panelsInput, order: 700, title: { VGStrings.Interface.Menu.standardEmojiFirst }, kind: .toggle(.global(InterfaceSettings.standardEmojiFirst))))

        // Typing animation
        VGMenuRegistry.register(section: VGMenuSectionDescriptor(id: InterfaceMenu.panelsTyping, screen: .tab(tab), order: 400, header: { VGStrings.Interface.Menu.typingHeader }, footer: { _ in VGStrings.Interface.Menu.typingFooter }))
        VGMenuRegistry.register(VGMenuRow(id: "interface.typingAnimation.enabled", section: InterfaceMenu.panelsTyping, order: 100, title: { VGStrings.Interface.Menu.typingAnimation }, kind: .toggle(.global(InterfaceSettings.typingAnimation))))
        VGMenuRegistry.register(VGMenuRow(id: "interface.typingAnimation.preset", section: InterfaceMenu.panelsTyping, order: 200, title: { VGStrings.Interface.Menu.typingPreset }, kind: .choice(.global(InterfaceSettings.typingAnimationPreset), options: InterfaceMenu.options(VGTypingAnimationParameters.presets, title: InterfaceMenu.presetTitle)), isVisible: { _ in InterfaceSettings.typingAnimation.value }))
        let isCustom: (VGMenuContext) -> Bool = { _ in InterfaceSettings.typingAnimation.value && InterfaceSettings.typingAnimationPreset.value == "custom" }
        let sliders: [(String, Int, () -> String, VGSetting<Double>)] = [
            ("interface.typingAnimation.intensity", 300, { VGStrings.Interface.Menu.typingIntensity }, InterfaceSettings.typingAnimationIntensity),
            ("interface.typingAnimation.speed", 400, { VGStrings.Interface.Menu.typingSpeed }, InterfaceSettings.typingAnimationSpeed),
            ("interface.typingAnimation.scale", 500, { VGStrings.Interface.Menu.typingScale }, InterfaceSettings.typingAnimationScale),
            ("interface.typingAnimation.offset", 600, { VGStrings.Interface.Menu.typingOffset }, InterfaceSettings.typingAnimationOffset),
            ("interface.typingAnimation.glow", 700, { VGStrings.Interface.Menu.typingGlow }, InterfaceSettings.typingAnimationGlow)
        ]
        for (id, order, title, setting) in sliders {
            VGMenuRegistry.register(VGMenuRow(id: id, section: InterfaceMenu.panelsTyping, order: order, title: title, kind: .slider(.global(setting), range: 0.0 ... 100.0, step: 5.0, format: InterfaceMenu.percent), isVisible: isCustom))
        }

        // Quick buttons
        VGMenuRegistry.register(section: VGMenuSectionDescriptor(id: InterfaceMenu.panelsButtons, screen: .tab(tab), order: 500, header: { VGStrings.Interface.Menu.buttonsHeader }, footer: { _ in VGStrings.Interface.Menu.buttonsFooter }))
        VGMenuRegistry.register(VGMenuRow(id: "interface.bindButtons.enabled", section: InterfaceMenu.panelsButtons, order: 100, title: { VGStrings.Interface.Menu.bindButtons }, kind: .toggle(.global(InterfaceSettings.bindButtons))))
        // The buttons on a full chat preview: dragged into place, width and height by sliders.
        VGMenuRegistry.register(VGMenuRow(id: "interface.bindButtons.layout", section: InterfaceMenu.panelsButtons, order: 150, title: { VGStrings.Interface.Binds.editorTitle }, kind: .action({ menu in
            menu.push(VGQuickButtonsEditorController(context: menu.context))
        }), isVisible: { _ in InterfaceSettings.bindButtons.value }, label: { _ in
            let size = VGQuickButtonsLayout.size()
            let defaultSide = CGFloat(VGQuickButtonsLayout.defaultSide)
            if size.width != defaultSide || size.height != defaultSide {
                return "\(Int(size.width))×\(Int(size.height))"
            }
            return InterfaceSettings.bindButtonsPositions.value.isEmpty ? nil : VGStrings.Interface.Binds.customLayout
        }))
        VGMenuRegistry.register(VGMenuRow(id: "interface.bindButtons.hidden", section: InterfaceMenu.panelsButtons, order: 200, title: { VGStrings.Interface.Binds.buttonsTitle }, kind: .action({ menu in
            menu.push(VGQuickButtonScreens.makeScreen(context: menu.context))
        }), isVisible: { _ in InterfaceSettings.bindButtons.value }, label: { _ in
            let all = VGQuickActions.all.map { $0.id }
            let hidden = Set(InterfaceSettings.bindButtonsHidden.value)
            return "\(all.filter { !hidden.contains($0) }.count)/\(all.count)"
        }))

        // Reactions
        VGMenuRegistry.register(section: VGMenuSectionDescriptor(id: InterfaceMenu.panelsReactions, screen: .tab(tab), order: 600, header: { VGStrings.Interface.Menu.reactionsHeader }, footer: { _ in VGStrings.Interface.Menu.reactionsFooter }))
        VGMenuRegistry.register(VGMenuRow(id: "interface.customReactions.enabled", section: InterfaceMenu.panelsReactions, order: 100, title: { VGStrings.Interface.Menu.customReactions }, kind: .toggle(.global(InterfaceSettings.customReactions))))
        VGMenuRegistry.register(VGMenuRow(id: "interface.customReactions.list", section: InterfaceMenu.panelsReactions, order: 200, title: { VGStrings.Interface.Reactions.editorTitle }, kind: .action({ menu in
            menu.push(VGReactionScreens.makeEditor(context: menu.context))
        }), isVisible: { _ in InterfaceSettings.customReactions.value }, label: { _ in
            return "\(InterfaceSettings.customReactionsList.value.count)"
        }))
        VGMenuRegistry.register(VGMenuRow(id: "interface.customReactions.appendStandard", section: InterfaceMenu.panelsReactions, order: 300, title: { VGStrings.Interface.Menu.appendStandardReactions }, kind: .toggle(.global(InterfaceSettings.customReactionsAppendStandard)), isVisible: { _ in InterfaceSettings.customReactions.value }))
    }

    private static func presetTitle(_ preset: String) -> String {
        switch preset {
        case "pulse":
            return VGStrings.Interface.Menu.presetPulse
        case "wave":
            return VGStrings.Interface.Menu.presetWave
        case "panelWave":
            return VGStrings.Interface.Menu.presetPanelWave
        case "neon":
            return VGStrings.Interface.Menu.presetNeon
        case "shake":
            return VGStrings.Interface.Menu.presetShake
        default:
            return VGStrings.Interface.Menu.presetCustom
        }
    }

    // MARK: Иконки

    private static func registerIcons() {
        let tab = VGMenuTabID.appearanceIcons
        let main = VGMenuSectionID.main(of: tab)

        VGMenuRegistry.register(VGMenuRow(id: "interface.icons.preview", section: .preview(of: tab), order: 100, title: { "" }, kind: .preview(.custom(height: 176.0, make: { _ in
            return VGIconsPreviewView(frame: CGRect())
        }))))

        // No «Иконка приложения» row: Vengram ships one app icon, the ghost (the duck was removed by
        // the owner, 2026-10-28), so there is nothing to choose.
        VGMenuRegistry.register(VGMenuRow(id: "interface.iconPacks", section: main, order: 200, title: { VGStrings.Interface.IconPacks.title }, subtitle: { VGStrings.Interface.Menu.iconPacksInfo }, icon: .bundle("Chat/Context Menu/Apps"), kind: .action({ menu in
            menu.push(VGIconPackScreens.makeListScreen(context: menu.context))
        }), searchKeywords: { [VGStrings.Interface.Menu.iconPacksKeywords] }, label: { _ in
            let count = InterfaceSettings.iconPacks.value.count
            return count == 0 ? VGStrings.Interface.Menu.offLabel : "\(count)"
        }))

        VGMenuRegistry.register(section: VGMenuSectionDescriptor(id: InterfaceMenu.iconsBadge, screen: .tab(tab), order: 300, header: { VGStrings.Interface.Menu.badgeHeader }, footer: { _ in
            return VGIslandBadgeGeometry.isSupported ? VGStrings.Interface.Menu.badgeFooter : VGStrings.Interface.Menu.badgeUnsupported
        }))
        VGMenuRegistry.register(VGMenuRow(id: "interface.islandBadge.enabled", section: InterfaceMenu.iconsBadge, order: 100, title: { VGStrings.Interface.Menu.islandBadge }, kind: .toggle(.global(InterfaceSettings.islandBadge)), searchKeywords: { [VGStrings.Interface.Menu.badgeKeywords] }))
        VGMenuRegistry.register(VGMenuRow(id: "interface.islandBadge.selection", section: InterfaceMenu.iconsBadge, order: 200, title: { VGStrings.Interface.Badge.galleryTitle }, kind: .action({ menu in
            menu.push(VGBadgeGallery.makeScreen(context: menu.context))
        }), label: { _ in
            let selection = InterfaceSettings.islandBadgeSelection.value
            return VGBadgeStore.isValidId(selection) ? VGStrings.Interface.Menu.ownBadgeLabel : VGStrings.Interface.Badge.bundledName
        }))
    }

    // MARK: Вкладка «Настройки»

    private static func registerSettingsTab() {
        let tab = VGMenuTabID.appearanceProfileSettings
        VGMenuRegistry.register(section: VGMenuSectionDescriptor(id: InterfaceMenu.settingsTab, screen: .tab(tab), order: 500, header: { VGStrings.Interface.Menu.settingsTabHeader }, footer: { _ in VGStrings.Interface.Menu.settingsTabFooter }))
        VGMenuRegistry.register(VGMenuRow(id: "interface.settingsTab.items", section: InterfaceMenu.settingsTab, order: 100, title: { VGStrings.Interface.SettingsTab.itemsTitle }, subtitle: { VGStrings.Interface.Menu.settingsItemsInfo }, kind: .action({ menu in
            menu.push(VGSettingsTabScreens.makeScreen(context: menu.context))
        }), searchKeywords: { [VGStrings.Interface.Menu.settingsItemsKeywords] }, label: { _ in
            let count = InterfaceSettings.hiddenSettingsItems.value.count
            return count == 0 ? nil : VGStrings.Interface.Menu.hiddenCount(count: count)
        }))
        VGMenuRegistry.register(VGMenuRow(id: "interface.settingsTab.shortcuts", section: InterfaceMenu.settingsTab, order: 200, title: { VGStrings.Interface.Shortcuts.title }, subtitle: { VGStrings.Interface.Menu.shortcutsInfo }, kind: .action({ menu in
            menu.push(VGShortcutScreens.makeScreen(context: menu.context))
        }), searchKeywords: { [VGStrings.Interface.Menu.shortcutsKeywords] }, label: { menu in
            let count = InterfaceSettings.settingsShortcuts.value(for: menu.accountID).count
            return count == 0 ? nil : "\(count)"
        }))
    }
}
