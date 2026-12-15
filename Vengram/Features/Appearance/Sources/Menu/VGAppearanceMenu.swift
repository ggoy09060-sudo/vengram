import Foundation
import UIKit
import Display
import ItemListUI
import TelegramPresentationData
import VGCore
import VGSettingsUI
import VGAppearanceSettings

/// The appearance rows of the Vengram menu (PLAN §2.4): tabs «Сообщения», «Тема и фон» and the
/// «Профиль» part of «Профиль и Настройки». Every setting has exactly one row; titles are computed
/// at display time; sliders write once, on release (the preview follows the finger).
enum VGAppearanceMenu {
    // «Свои пузыри» (OWN1108: its own screen, after the owner's reference; was a section of «Сообщения»).
    static let bubblesTab = VGMenuTabID("appearance.bubbles")
    static let bubblesCard = VGMenuSectionID("appearance.bubbles.card")
    static let bubblesShape = VGMenuSectionID("appearance.bubbles.shape")
    static let bubblesPaint = VGMenuSectionID("appearance.bubbles.paint")
    static let bubblesReset = VGMenuSectionID("appearance.bubbles.resetSection")
    // «Жидкое стекло» (OWN1108).
    static let glassTab = VGMenuTabID("appearance.liquidGlass")
    static let glassCard = VGMenuSectionID("appearance.liquidGlass.card")
    static let glassTransparency = VGMenuSectionID("appearance.liquidGlass.transparencySection")
    static let glassLook = VGMenuSectionID("appearance.liquidGlass.lookSection")
    static let glassColor = VGMenuSectionID("appearance.liquidGlass.colorSection")
    static let glassShape = VGMenuSectionID("appearance.liquidGlass.shapeSection")
    static let glassBlur = VGMenuSectionID("appearance.liquidGlass.blurSection")
    static let glassReset = VGMenuSectionID("appearance.liquidGlass.resetSection")
    // Sections of «Сообщения».
    static let messagesChecks = VGMenuSectionID("appearance.messages.checkmarks")
    static let messagesStickers = VGMenuSectionID("appearance.messages.stickers")
    static let messagesInterface = VGMenuSectionID("appearance.messages.interface")
    static let messagesTopBar = VGMenuSectionID("appearance.messages.topBar")
    // Sections of «Тема и фон».
    static let themeEdges = VGMenuSectionID("appearance.themeBackground.edges")
    static let themeBackground = VGMenuSectionID("appearance.themeBackground.chatBackground")
    static let themeSnow = VGMenuSectionID("appearance.themeBackground.snow")
    // Sections of «Профиль и Настройки» (the «Настройки» part belongs to the interface feature).
    static let profileInfo = VGMenuSectionID("appearance.profileSettings.profile")
    static let profileBackground = VGMenuSectionID("appearance.profileSettings.profileBackground")
    // The font tab.
    static let fontTab = VGMenuTabID("appearance.font")
    static let fontSystem = VGMenuSectionID("appearance.font.systemDesigns")
    static let fontFamilies = VGMenuSectionID("appearance.font.families")
    static let fontCustom = VGMenuSectionID("appearance.font.custom")

    static func register() {
        VGAppearanceMenu.registerMessages()
        VGAppearanceMenu.registerBubbles()
        VGAppearanceMenu.registerGlass()
        VGAppearanceMenu.registerFont()
        VGAppearanceMenu.registerTheme()
        VGAppearanceMenu.registerProfile()
    }

    // MARK: Formats

    static func percent(_ value: Double) -> String {
        return VGStrings.Appearance.Common.percent(value: "\(Int(value.rounded()))")
    }

    static func points(_ value: Double) -> String {
        return VGStrings.Appearance.Common.points(value: "\(Int(value.rounded()))")
    }

    static func colorLabel(_ setting: VGSetting<String>) -> String {
        if let rgb = vgAppearanceParseColor(setting.value) {
            return "#" + vgAppearanceColorString(rgb)
        }
        return VGStrings.Appearance.Common.automatic
    }

    // MARK: «Сообщения»

    private static func registerMessages() {
        let tab = VGMenuTabID.appearanceMessages

        VGMenuRegistry.register(VGMenuRow(
            id: "appearance.messages.preview",
            section: .preview(of: tab),
            order: 100,
            title: { "" },
            // Live: bubbles follow the sliders of the bubble editor while dragged (U6); the top bar
            // follows «Скрыть в шапке чата» (U7).
            kind: .preview(.miniChat(VGAppearancePreview.configuration(scope: "appearance.messages", overlays: false, content: { _ in
                var content = VGAppearancePreview.sampleContent()
                if content.messages.count > 1 {
                    // Shows the «edited» label, the time and the checkmarks the options change.
                    content.messages[1].isEdited = true
                }
                return content
            })))
        ))

        // Font: its own tab with samples.
        VGMenuRegistry.register(tab: VGMenuTabDescriptor(
            id: VGAppearanceMenu.fontTab,
            parent: .tab(tab),
            title: { VGStrings.Appearance.Font.title },
            topView: VGMenuTopView(content: .emoji("🔤"), text: { VGStrings.Appearance.Font.info }),
            searchKeywords: { [VGStrings.Appearance.Font.keywords] }
        ), linkIn: .main(of: tab), order: 100, subtitle: { VGStrings.Appearance.Font.subtitle }, icon: .bundle("Chat/Context Menu/FormatText"), label: { _ in
            return VGFonts.selectedDisplayName
        })

        // Bubbles: their own screen «Свои пузыри» (`registerBubbles`, OWN1108), linked from this tab.

        // Checkmarks.
        VGMenuRegistry.register(section: VGMenuSectionDescriptor(id: VGAppearanceMenu.messagesChecks, screen: .tab(tab), order: 400, header: { VGStrings.Appearance.Checkmarks.header }))
        VGMenuRegistry.register(VGMenuRow(id: "appearance.checkmarks.readColor", section: VGAppearanceMenu.messagesChecks, order: 100, title: { VGStrings.Appearance.Checkmarks.readColor }, kind: .action({ context in
            VGColorPicker.present(context: context, setting: VGAppearanceSettings.readCheckColor, fallback: UIColor(rgb: 0x19c700))
        }), searchKeywords: { [VGStrings.Appearance.Checkmarks.keywords] }, label: { _ in VGAppearanceMenu.colorLabel(VGAppearanceSettings.readCheckColor) }))
        VGMenuRegistry.register(VGMenuRow(id: "appearance.checkmarks.unreadSameAsRead", section: VGAppearanceMenu.messagesChecks, order: 200, title: { VGStrings.Appearance.Checkmarks.unreadSameAsRead }, kind: .toggle(.global(VGAppearanceSettings.unreadCheckSameAsRead)), isVisible: { _ in !VGAppearanceSettings.readCheckColor.value.isEmpty }))
        VGMenuRegistry.register(VGMenuRow(id: "appearance.checkmarks.unreadColor", section: VGAppearanceMenu.messagesChecks, order: 300, title: { VGStrings.Appearance.Checkmarks.unreadColor }, kind: .action({ context in
            VGColorPicker.present(context: context, setting: VGAppearanceSettings.unreadCheckColor, fallback: UIColor(rgb: 0xa3a3a3))
        }), isVisible: { _ in !VGAppearanceSettings.unreadCheckSameAsRead.value || VGAppearanceSettings.readCheckColor.value.isEmpty }, label: { _ in VGAppearanceMenu.colorLabel(VGAppearanceSettings.unreadCheckColor) }))
        VGMenuRegistry.register(VGMenuRow(id: "appearance.checkmarks.inChatList", section: VGAppearanceMenu.messagesChecks, order: 400, title: { VGStrings.Appearance.Checkmarks.inChatList }, kind: .toggle(.global(VGAppearanceSettings.checkColorsInChatList)), isVisible: { _ in !VGAppearanceSettings.readCheckColor.value.isEmpty }))
        VGMenuRegistry.register(VGMenuRow(id: "appearance.checkmarks.reset", section: VGAppearanceMenu.messagesChecks, order: 500, title: { VGStrings.Appearance.Checkmarks.reset }, kind: .action({ _ in
            VGAppearanceSettings.readCheckColor.reset()
            VGAppearanceSettings.unreadCheckColor.reset()
        }), isVisible: { _ in !VGAppearanceSettings.readCheckColor.value.isEmpty || !VGAppearanceSettings.unreadCheckColor.value.isEmpty }, isDestructive: true))

        // Stickers.
        VGMenuRegistry.register(section: VGMenuSectionDescriptor(id: VGAppearanceMenu.messagesStickers, screen: .tab(tab), order: 500, header: { VGStrings.Appearance.Stickers.header }))
        // Live: the emoji and the sticker follow the size slider while it is dragged (2026-11-02).
        VGMenuRegistry.register(VGMenuRow(id: "appearance.stickers.preview", section: VGAppearanceMenu.messagesStickers, order: 50, title: { "" }, kind: .preview(.custom(height: VGStickerSizePreviewView.height, make: { _ in
            return VGStickerSizePreviewView(frame: .zero)
        }))))
        VGMenuRegistry.register(VGMenuRow(id: "appearance.stickers.size", section: VGAppearanceMenu.messagesStickers, order: 100, title: { VGStrings.Appearance.Stickers.size }, kind: .slider(.global(VGAppearanceSettings.stickerSize), range: 50.0 ... 200.0, step: 5.0, format: VGAppearanceMenu.percent)))
        VGMenuRegistry.register(VGMenuRow(id: "appearance.stickers.hideTime", section: VGAppearanceMenu.messagesStickers, order: 200, title: { VGStrings.Appearance.Stickers.hideTime }, kind: .toggle(.global(VGAppearanceSettings.stickerHideTime))))

        // Message interface.
        VGMenuRegistry.register(section: VGMenuSectionDescriptor(id: VGAppearanceMenu.messagesInterface, screen: .tab(tab), order: 600, header: { VGStrings.Appearance.Messages.header }))
        // «Скрыть в сообщениях» (2026-10-27): four switches in one row that opens in place.
        let hiddenInMessages: [(String, () -> String, VGSetting<Bool>)] = [
            ("appearance.messages.hideEdited", { VGStrings.Appearance.Messages.hiddenEdited }, VGAppearanceSettings.hideEdited),
            ("appearance.messages.hideTime", { VGStrings.Appearance.Messages.hiddenTime }, VGAppearanceSettings.hideTime),
            ("appearance.messages.hideViewCounts", { VGStrings.Appearance.Messages.hiddenViewCounts }, VGAppearanceSettings.hideViewCounts),
            ("appearance.messages.hideChannelComments", { VGStrings.Appearance.Messages.hiddenChannelComments }, VGAppearanceSettings.hideChannelComments)
        ]
        VGMenuRegistry.register(VGMenuRow(id: "appearance.messages.hidden", section: VGAppearanceMenu.messagesInterface, order: 100, title: { VGStrings.Appearance.Messages.hidden }, kind: .expandableList(children: VGAppearanceMenu.hiddenChildren(hiddenInMessages, section: VGAppearanceMenu.messagesInterface), summary: VGAppearanceMenu.hiddenSummary)))
        let toggles: [(String, Int, () -> String, (() -> String)?, VGSetting<Bool>)] = [
            ("appearance.messages.secondsInTime", 300, { VGStrings.Appearance.Messages.secondsInTime }, { VGStrings.Appearance.Messages.secondsInTimeInfo }, VGAppearanceSettings.secondsInTime),
            ("appearance.messages.exactLastSeen", 400, { VGStrings.Appearance.Messages.exactLastSeen }, { VGStrings.Appearance.Messages.exactLastSeenInfo }, VGAppearanceSettings.exactLastSeen),
            ("appearance.messages.wideChannelPosts", 900, { VGStrings.Appearance.Messages.wideChannelPosts }, nil, VGAppearanceSettings.wideChannelPosts),
            ("appearance.messages.authorOnline", 1000, { VGStrings.Appearance.Messages.authorOnline }, { VGStrings.Appearance.Messages.authorOnlineInfo }, VGAppearanceSettings.authorOnlineIndicator),
            ("appearance.messages.colorSwatches", 1100, { VGStrings.Appearance.Messages.colorSwatches }, { VGStrings.Appearance.Messages.colorSwatchesInfo }, VGAppearanceSettings.colorSwatches),
            ("appearance.messages.noSelectionBlur", 1200, { VGStrings.Appearance.Messages.noSelectionBlur }, nil, VGAppearanceSettings.noSelectionBlur)
        ]
        for (id, order, title, subtitle, setting) in toggles {
            VGMenuRegistry.register(VGMenuRow(id: id, section: VGAppearanceMenu.messagesInterface, order: order, title: title, subtitle: subtitle, kind: .toggle(.global(setting))))
        }
        // Two choices instead of four switches (2026-10-27): where reactions and formatting are hidden.
        VGMenuRegistry.register(VGMenuRow(id: "appearance.messages.hideReactions", section: VGAppearanceMenu.messagesInterface, order: 500, title: { VGStrings.Appearance.Messages.hideReactions }, kind: .choice(.global(VGAppearanceSettings.hideReactions), options: [
            VGMenuChoiceOption(value: VGHiddenReactions.off.rawValue, title: { VGStrings.Appearance.Messages.hiddenNowhere }),
            VGMenuChoiceOption(value: VGHiddenReactions.chats.rawValue, title: { VGStrings.Appearance.Messages.hideReactionsChats }),
            VGMenuChoiceOption(value: VGHiddenReactions.channels.rawValue, title: { VGStrings.Appearance.Messages.hideReactionsChannels }),
            VGMenuChoiceOption(value: VGHiddenReactions.all.rawValue, title: { VGStrings.Appearance.Messages.hiddenEverywhere })
        ])))
        VGMenuRegistry.register(VGMenuRow(id: "appearance.messages.hideFormatting", section: VGAppearanceMenu.messagesInterface, order: 800, title: { VGStrings.Appearance.Messages.hideFormatting }, subtitle: { VGStrings.Appearance.Messages.hideFormattingInfo }, kind: .choice(.global(VGAppearanceSettings.hideFormatting), options: [
            VGMenuChoiceOption(value: VGHiddenFormatting.off.rawValue, title: { VGStrings.Appearance.Messages.hiddenNowhere }),
            VGMenuChoiceOption(value: VGHiddenFormatting.incoming.rawValue, title: { VGStrings.Appearance.Messages.hideFormattingIncoming }),
            VGMenuChoiceOption(value: VGHiddenFormatting.outgoing.rawValue, title: { VGStrings.Appearance.Messages.hideFormattingOutgoing }),
            VGMenuChoiceOption(value: VGHiddenFormatting.all.rawValue, title: { VGStrings.Appearance.Messages.hiddenEverywhere })
        ])))
        VGMenuRegistry.register(VGMenuRow(id: "appearance.messages.tripleTapDelete", section: VGAppearanceMenu.messagesInterface, order: 1300, title: { VGStrings.Appearance.Messages.tripleTapDelete }, kind: .choice(.global(VGAppearanceSettings.tripleTapDelete), options: [
            VGMenuChoiceOption(value: VGTripleTapDelete.off.rawValue, title: { VGStrings.Appearance.Messages.tripleTapOff }),
            VGMenuChoiceOption(value: VGTripleTapDelete.local.rawValue, title: { VGStrings.Appearance.Messages.tripleTapLocal }),
            VGMenuChoiceOption(value: VGTripleTapDelete.everyone.rawValue, title: { VGStrings.Appearance.Messages.tripleTapEveryone })
        ])))

        // «Скрыть в шапке чата» (2026-10-27): the chat's top bar, four switches in one row. The
        // section keeps only its footer: the row's title says what it is.
        VGMenuRegistry.register(section: VGMenuSectionDescriptor(id: VGAppearanceMenu.messagesTopBar, screen: .tab(tab), order: 700, footer: { _ in VGStrings.Appearance.TopBar.footer }))
        let hiddenInTopBar: [(String, () -> String, VGSetting<Bool>)] = [
            ("appearance.chatTopBar.hideBackButton", { VGStrings.Appearance.TopBar.backButton }, VGAppearanceSettings.hideBackButton),
            ("appearance.chatTopBar.hideTitle", { VGStrings.Appearance.TopBar.title }, VGAppearanceSettings.hideTitlePanel),
            ("appearance.chatTopBar.hideAvatar", { VGStrings.Appearance.TopBar.avatar }, VGAppearanceSettings.hideAvatar),
            ("appearance.chatTopBar.hidePinned", { VGStrings.Appearance.TopBar.pinned }, VGAppearanceSettings.hidePinnedMessages)
        ]
        VGMenuRegistry.register(VGMenuRow(id: "appearance.chatTopBar.hidden", section: VGAppearanceMenu.messagesTopBar, order: 100, title: { VGStrings.Appearance.TopBar.hidden }, kind: .expandableList(children: VGAppearanceMenu.hiddenChildren(hiddenInTopBar, section: VGAppearanceMenu.messagesTopBar), summary: VGAppearanceMenu.hiddenSummary), searchKeywords: { [VGStrings.Appearance.TopBar.keywords] }))
    }

    /// The switches of a «Скрыть в …» row, in the given order.
    private static func hiddenChildren(_ items: [(String, () -> String, VGSetting<Bool>)], section: VGMenuSectionID) -> [VGMenuRow] {
        var result: [VGMenuRow] = []
        var order = 100
        for (id, title, setting) in items {
            result.append(VGMenuRow(id: id, section: section, order: order, title: title, kind: .toggle(.global(setting))))
            order += 100
        }
        return result
    }

    /// «скрыто: 2 из 4» on the right of a «Скрыть в …» row (nothing while none is hidden).
    static func hiddenSummary(_ count: VGMenuGroupCount) -> String {
        return VGStrings.Appearance.Messages.hiddenCount(selected: "\(count.selected)", total: "\(count.total)")
    }

    // MARK: «Свои пузыри» (OWN1108)

    /// «0,5 pt», «1 pt»: the outline's width moves in halves.
    static func halfPoints(_ value: Double) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.minimumFractionDigits = 0
        formatter.maximumFractionDigits = 1
        let rounded = (value * 2.0).rounded() / 2.0
        let text = formatter.string(from: NSNumber(value: rounded)) ?? "\(rounded)"
        return VGStrings.Appearance.Common.points(value: text)
    }

    private static func bubbleStyleTitle() -> String {
        switch VGBubbleStyle(rawValue: VGAppearanceSettings.bubbleStyle.value) ?? .solid {
        case .solid:
            return VGStrings.Appearance.Bubbles.styleSolid
        case .glass:
            return VGStrings.Appearance.Bubbles.styleGlass
        }
    }

    /// A slider drawn in its own capsule with an icon at each end (the owner's reference, OWN1108).
    private static func registerCapsuleSlider(id: String, section: VGMenuSectionID, order: Int, title: @escaping () -> String, setting: VGSetting<Double>, range: ClosedRange<Double>, step: Double, format: @escaping (Double) -> String, icons: (left: VGMenuIcon, right: VGMenuIcon), hidesTitle: Bool = false, isVisible: ((VGMenuContext) -> Bool)? = nil) {
        VGMenuRegistry.register(VGMenuRow(id: id, section: section, order: order, title: title, kind: .slider(.global(setting), range: range, step: step, format: format), isVisible: isVisible))
        VGMenuRowStyle.register(capsuleSlider: VGMenuRowStyle.CapsuleSlider(leftIcon: icons.left, rightIcon: icons.right, hidesTitle: hidesTitle), forRow: id)
    }

    /// One screen for the bubbles, after the owner's reference: a card with the switch, the kind of
    /// bubble and the bubbles themselves on the wallpaper between the rows; below it the sliders, each
    /// in its capsule. The bubbles follow every slider while it is dragged; a slider writes on release.
    private static func registerBubbles() {
        let tab = VGAppearanceMenu.bubblesTab
        let editorOn: (VGMenuContext) -> Bool = { _ in VGAppearanceSettings.bubbleEditor.value }

        VGMenuRegistry.register(tab: VGMenuTabDescriptor(
            id: tab,
            parent: .tab(.appearanceMessages),
            title: { VGStrings.Appearance.Bubbles.title },
            searchKeywords: { [VGStrings.Appearance.Bubbles.keywords] }
        ), linkIn: .main(of: .appearanceMessages), order: 200, subtitle: { VGStrings.Appearance.Bubbles.subtitle }, icon: .bundle("Chat/Context Menu/MessageBubble"), label: { _ in
            return VGAppearanceSettings.bubbleEditor.value ? VGAppearanceMenu.bubbleStyleTitle() : nil
        })

        // The card: the switch, the kind of bubble, the bubbles themselves, the tails.
        VGMenuRegistry.register(section: VGMenuSectionDescriptor(id: VGAppearanceMenu.bubblesCard, screen: .tab(tab), order: 100, header: { VGStrings.Appearance.Bubbles.header }, footer: { _ in VGStrings.Appearance.Bubbles.footer }))
        VGMenuRegistry.register(VGMenuRow(id: "appearance.bubbles.editor", section: VGAppearanceMenu.bubblesCard, order: 100, title: { VGStrings.Appearance.Bubbles.editor }, subtitle: { VGStrings.Appearance.Bubbles.editorInfo }, kind: .toggle(.global(VGAppearanceSettings.bubbleEditor)), searchKeywords: { [VGStrings.Appearance.Bubbles.keywords] }))
        VGMenuRegistry.register(VGMenuRow(id: "appearance.bubbles.style", section: VGAppearanceMenu.bubblesCard, order: 200, title: { VGStrings.Appearance.Bubbles.style }, kind: .choice(.global(VGAppearanceSettings.bubbleStyle), options: [
            VGMenuChoiceOption(value: VGBubbleStyle.solid.rawValue, title: { VGStrings.Appearance.Bubbles.styleSolid }),
            VGMenuChoiceOption(value: VGBubbleStyle.glass.rawValue, title: { VGStrings.Appearance.Bubbles.styleGlass })
        ]), isVisible: editorOn, searchKeywords: { [VGStrings.Appearance.Bubbles.styleKeywords] }))
        VGMenuRowStyle.registerOptionArrows(forRow: "appearance.bubbles.style")
        // Live: the bubbles follow every slider of this screen while it is dragged (drafts → snapshot).
        VGMenuRegistry.register(VGMenuRow(id: "appearance.bubbles.preview", section: VGAppearanceMenu.bubblesCard, order: 300, title: { "" }, kind: .preview(.miniChat(VGAppearancePreview.configuration(scope: "appearance.bubbles", overlays: false, height: 132.0, content: { _ in
            return VGAppearancePreview.bubblesContent()
        })))))
        VGMenuRegistry.register(VGMenuRow(id: "appearance.bubbles.hideTails", section: VGAppearanceMenu.bubblesCard, order: 400, title: { VGStrings.Appearance.Bubbles.hideTails }, subtitle: { VGStrings.Appearance.Bubbles.hideTailsInfo }, kind: .toggle(.global(VGAppearanceSettings.bubbleHideTails))))

        // Shape.
        VGMenuRegistry.register(section: VGMenuSectionDescriptor(id: VGAppearanceMenu.bubblesShape, screen: .tab(tab), order: 200, header: { VGStrings.Appearance.Bubbles.shapeHeader }, isVisible: editorOn))
        VGAppearanceMenu.registerCapsuleSlider(id: "appearance.bubbles.incomingRadius", section: VGAppearanceMenu.bubblesShape, order: 100, title: { VGStrings.Appearance.Bubbles.incomingRadius }, setting: VGAppearanceSettings.bubbleIncomingRadius, range: 0.0 ... 16.0, step: 1.0, format: VGAppearanceMenu.points, icons: (left: .system("square"), right: .system("circle")))
        VGAppearanceMenu.registerCapsuleSlider(id: "appearance.bubbles.outgoingRadius", section: VGAppearanceMenu.bubblesShape, order: 200, title: { VGStrings.Appearance.Bubbles.outgoingRadius }, setting: VGAppearanceSettings.bubbleOutgoingRadius, range: 0.0 ... 16.0, step: 1.0, format: VGAppearanceMenu.points, icons: (left: .system("square"), right: .system("circle")))
        VGAppearanceMenu.registerCapsuleSlider(id: "appearance.bubbles.padding", section: VGAppearanceMenu.bubblesShape, order: 300, title: { VGStrings.Appearance.Bubbles.padding }, setting: VGAppearanceSettings.bubblePadding, range: 0.0 ... 24.0, step: 1.0, format: VGAppearanceMenu.points, icons: (left: .system("arrow.down.right.and.arrow.up.left"), right: .system("arrow.up.left.and.arrow.down.right")))
        VGAppearanceMenu.registerCapsuleSlider(id: "appearance.bubbles.width", section: VGAppearanceMenu.bubblesShape, order: 400, title: { VGStrings.Appearance.Bubbles.width }, setting: VGAppearanceSettings.bubbleWidth, range: 40.0 ... 100.0, step: 5.0, format: VGAppearanceMenu.percent, icons: (left: .system("square"), right: .system("rectangle")))

        // Fill and outline.
        VGMenuRegistry.register(section: VGMenuSectionDescriptor(id: VGAppearanceMenu.bubblesPaint, screen: .tab(tab), order: 300, header: { VGStrings.Appearance.Bubbles.paintHeader }, footer: { _ in VGStrings.Appearance.Bubbles.paintFooter }, isVisible: editorOn))
        let isGlass: (VGMenuContext) -> Bool = { _ in VGBubbleStyle(rawValue: VGAppearanceSettings.bubbleStyle.value) == .glass }
        VGAppearanceMenu.registerCapsuleSlider(id: "appearance.bubbles.backgroundOpacity", section: VGAppearanceMenu.bubblesPaint, order: 100, title: { VGStrings.Appearance.Bubbles.backgroundOpacity }, setting: VGAppearanceSettings.bubbleBackgroundOpacity, range: 0.0 ... 100.0, step: 5.0, format: VGAppearanceMenu.percent, icons: (left: .system("circle"), right: .system("circle.fill")), isVisible: { context in !isGlass(context) })
        // Glass bubbles: their own transparency instead of the fill's opacity (2026-11-09).
        VGAppearanceMenu.registerCapsuleSlider(id: "appearance.bubbles.glassTransparency", section: VGAppearanceMenu.bubblesPaint, order: 150, title: { VGStrings.Appearance.Bubbles.glassTransparency }, setting: VGAppearanceSettings.bubbleGlassTransparency, range: 0.0 ... 100.0, step: 5.0, format: VGAppearanceMenu.percent, icons: (left: .system("square.fill.on.square.fill"), right: .system("square.on.square")), isVisible: isGlass)
        VGAppearanceMenu.registerCapsuleSlider(id: "appearance.bubbles.outlineOpacity", section: VGAppearanceMenu.bubblesPaint, order: 200, title: { VGStrings.Appearance.Bubbles.outlineOpacity }, setting: VGAppearanceSettings.bubbleOutlineOpacity, range: 0.0 ... 100.0, step: 5.0, format: VGAppearanceMenu.percent, icons: (left: .system("eye.slash"), right: .system("eye")))
        VGAppearanceMenu.registerCapsuleSlider(id: "appearance.bubbles.outlineWidth", section: VGAppearanceMenu.bubblesPaint, order: 300, title: { VGStrings.Appearance.Bubbles.outlineWidth }, setting: VGAppearanceSettings.bubbleOutlineWidth, range: 0.5 ... 3.0, step: 0.5, format: VGAppearanceMenu.halfPoints, icons: (left: .system("minus"), right: .system("plus")))
        VGMenuRegistry.register(VGMenuRow(id: "appearance.bubbles.outlineColor", section: VGAppearanceMenu.bubblesPaint, order: 400, title: { VGStrings.Appearance.Bubbles.outlineColor }, kind: .action({ context in
            VGColorPicker.present(context: context, setting: VGAppearanceSettings.bubbleOutlineColor, fallback: context.presentationData.theme.chat.message.outgoing.primaryTextColor)
        }), label: { _ in
            if let rgb = vgAppearanceParseColor(VGAppearanceSettings.bubbleOutlineColor.value) {
                return "#" + vgAppearanceColorString(rgb)
            }
            return VGStrings.Appearance.Bubbles.outlineColorText
        }))
        VGMenuRegistry.register(VGMenuRow(id: "appearance.bubbles.resetOutlineColor", section: VGAppearanceMenu.bubblesPaint, order: 450, title: { VGStrings.Appearance.Bubbles.resetOutlineColor }, kind: .action({ _ in
            VGAppearanceSettings.bubbleOutlineColor.reset()
        }), isVisible: { _ in !VGAppearanceSettings.bubbleOutlineColor.value.isEmpty }, isDestructive: true))

        // Reset (the switch stays as it is).
        VGMenuRegistry.register(section: VGMenuSectionDescriptor(id: VGAppearanceMenu.bubblesReset, screen: .tab(tab), order: 400, isVisible: editorOn))
        VGMenuRegistry.register(VGMenuRow(id: "appearance.bubbles.reset", section: VGAppearanceMenu.bubblesReset, order: 100, title: { VGStrings.Appearance.Bubbles.reset }, kind: .action({ _ in
            VGAppearanceSettings.bubbleStyle.reset()
            VGAppearanceSettings.bubbleIncomingRadius.reset()
            VGAppearanceSettings.bubbleOutgoingRadius.reset()
            VGAppearanceSettings.bubblePadding.reset()
            VGAppearanceSettings.bubbleWidth.reset()
            VGAppearanceSettings.bubbleBackgroundOpacity.reset()
            VGAppearanceSettings.bubbleGlassTransparency.reset()
            VGAppearanceSettings.bubbleOutlineOpacity.reset()
            VGAppearanceSettings.bubbleOutlineWidth.reset()
            VGAppearanceSettings.bubbleOutlineColor.reset()
        }), isDestructive: true))
    }

    // MARK: «Жидкое стекло» (OWN1108)

    /// The glass of Telegram's bars, buttons, tab bar and message field: Telegram's or the system's
    /// (iOS 26+), as the system shows it or at a transparency of one's own; a preview in the card.
    private static func registerGlass() {
        let tab = VGAppearanceMenu.glassTab
        let followsSystem: (VGMenuContext) -> Bool = { _ in VGAppearanceSettings.glassFollowSystem.value }

        VGMenuRegistry.register(tab: VGMenuTabDescriptor(
            id: tab,
            parent: .category(.appearance),
            title: { VGStrings.Appearance.LiquidGlass.title },
            searchKeywords: { [VGStrings.Appearance.LiquidGlass.keywords] }
        ), linkIn: .appearanceTabs, order: 450, subtitle: { VGStrings.Appearance.LiquidGlass.subtitle }, icon: .system("drop"))

        VGMenuRegistry.register(section: VGMenuSectionDescriptor(id: VGAppearanceMenu.glassCard, screen: .tab(tab), order: 100, header: { VGStrings.Appearance.LiquidGlass.title }, footer: { context in
            var parts: [String] = []
            if VGGlassRuntime.systemGlassIsAvailable {
                parts.append(VGStrings.Appearance.LiquidGlass.kindInfo)
            }
            if followsSystem(context) {
                // With the slider shown, this text goes under it (as on the reference).
                parts.append(VGStrings.Appearance.LiquidGlass.footer)
            }
            return parts.isEmpty ? nil : parts.joined(separator: "\n\n")
        }))
        VGMenuRegistry.register(VGMenuRow(id: "appearance.liquidGlass.kind", section: VGAppearanceMenu.glassCard, order: 100, title: { VGStrings.Appearance.LiquidGlass.kind }, icon: .system("drop"), kind: .choice(.global(VGAppearanceSettings.glassKind), options: [
            VGMenuChoiceOption(value: VGGlassKind.system.rawValue, title: { VGStrings.Appearance.LiquidGlass.kindSystem }),
            VGMenuChoiceOption(value: VGGlassKind.telegram.rawValue, title: { VGStrings.Appearance.LiquidGlass.kindTelegram })
        ]), isVisible: { _ in VGGlassRuntime.systemGlassIsAvailable }, searchKeywords: { [VGStrings.Appearance.LiquidGlass.keywords] }))
        VGMenuRowStyle.registerOptionArrows(forRow: "appearance.liquidGlass.kind")
        // Live: real glass views over the wallpaper; the transparency follows the slider while dragged.
        VGMenuRegistry.register(VGMenuRow(id: "appearance.liquidGlass.preview", section: VGAppearanceMenu.glassCard, order: 200, title: { "" }, kind: .preview(.custom(height: VGGlassPreviewView.height, make: { _ in
            return VGGlassPreviewView(frame: .zero)
        }))))
        VGMenuRegistry.register(VGMenuRow(id: "appearance.liquidGlass.followSystem", section: VGAppearanceMenu.glassCard, order: 300, title: { VGStrings.Appearance.LiquidGlass.followSystem }, kind: .toggle(.global(VGAppearanceSettings.glassFollowSystem))))

        let customizes: (VGMenuContext) -> Bool = { context in
            return !followsSystem(context)
        }

        // «Вид»: the material and the press (2026-11-09).
        VGMenuRegistry.register(section: VGMenuSectionDescriptor(id: VGAppearanceMenu.glassLook, screen: .tab(tab), order: 150, header: { VGStrings.Appearance.LiquidGlass.lookHeader }, footer: { _ in VGStrings.Appearance.LiquidGlass.lookFooter }, isVisible: customizes))
        VGMenuRegistry.register(VGMenuRow(id: "appearance.liquidGlass.style", section: VGAppearanceMenu.glassLook, order: 100, title: { VGStrings.Appearance.LiquidGlass.style }, kind: .choice(.global(VGAppearanceSettings.glassStyle), options: [
            VGMenuChoiceOption(value: VGGlassStyle.regular.rawValue, title: { VGStrings.Appearance.LiquidGlass.styleRegular }),
            VGMenuChoiceOption(value: VGGlassStyle.clear.rawValue, title: { VGStrings.Appearance.LiquidGlass.styleClear })
        ]), searchKeywords: { [VGStrings.Appearance.LiquidGlass.keywords] }))
        VGMenuRowStyle.registerOptionArrows(forRow: "appearance.liquidGlass.style")
        VGMenuRegistry.register(VGMenuRow(id: "appearance.liquidGlass.interactive", section: VGAppearanceMenu.glassLook, order: 200, title: { VGStrings.Appearance.LiquidGlass.interactive }, subtitle: { VGStrings.Appearance.LiquidGlass.interactiveInfo }, kind: .toggle(.global(VGAppearanceSettings.glassInteractive))))

        // The transparency: a capsule of its own, as on the reference.
        VGMenuRegistry.register(section: VGMenuSectionDescriptor(id: VGAppearanceMenu.glassTransparency, screen: .tab(tab), order: 200, header: { VGStrings.Appearance.LiquidGlass.transparency }, footer: { _ in VGStrings.Appearance.LiquidGlass.transparencyFooter }, isVisible: customizes))
        VGAppearanceMenu.registerCapsuleSlider(id: "appearance.liquidGlass.transparency", section: VGAppearanceMenu.glassTransparency, order: 100, title: { VGStrings.Appearance.LiquidGlass.transparency }, setting: VGAppearanceSettings.glassTransparency, range: 0.0 ... 100.0, step: 5.0, format: VGAppearanceMenu.percent, icons: (left: .system("square.fill.on.square.fill"), right: .system("square.on.square")), hidesTitle: true)

        // «Цвет»: a colour of one's own and how strongly it tints.
        let hasColor: (VGMenuContext) -> Bool = { _ in vgAppearanceParseColor(VGAppearanceSettings.glassTintColor.value) != nil }
        VGMenuRegistry.register(section: VGMenuSectionDescriptor(id: VGAppearanceMenu.glassColor, screen: .tab(tab), order: 300, header: { VGStrings.Appearance.LiquidGlass.colorHeader }, footer: { _ in VGStrings.Appearance.LiquidGlass.colorFooter }, isVisible: customizes))
        VGMenuRegistry.register(VGMenuRow(id: "appearance.liquidGlass.tintColor", section: VGAppearanceMenu.glassColor, order: 100, title: { VGStrings.Appearance.LiquidGlass.color }, kind: .action({ context in
            VGColorPicker.present(context: context, setting: VGAppearanceSettings.glassTintColor, fallback: context.presentationData.theme.list.itemAccentColor)
        }), searchKeywords: { [VGStrings.Appearance.LiquidGlass.keywords] }, label: { _ in
            if let rgb = vgAppearanceParseColor(VGAppearanceSettings.glassTintColor.value) {
                return "#" + vgAppearanceColorString(rgb)
            }
            return VGStrings.Appearance.LiquidGlass.colorNone
        }))
        VGAppearanceMenu.registerCapsuleSlider(id: "appearance.liquidGlass.tintIntensity", section: VGAppearanceMenu.glassColor, order: 200, title: { VGStrings.Appearance.LiquidGlass.colorIntensity }, setting: VGAppearanceSettings.glassTintIntensity, range: 0.0 ... 100.0, step: 5.0, format: VGAppearanceMenu.percent, icons: (left: .system("drop"), right: .system("drop.fill")), isVisible: hasColor)
        VGMenuRegistry.register(VGMenuRow(id: "appearance.liquidGlass.resetColor", section: VGAppearanceMenu.glassColor, order: 300, title: { VGStrings.Appearance.LiquidGlass.colorReset }, kind: .action({ _ in
            VGAppearanceSettings.glassTintColor.reset()
        }), isVisible: hasColor, isDestructive: true))

        // «Форма»: the rounding of every glass view.
        VGMenuRegistry.register(section: VGMenuSectionDescriptor(id: VGAppearanceMenu.glassShape, screen: .tab(tab), order: 400, header: { VGStrings.Appearance.LiquidGlass.cornerRadius }, footer: { _ in VGStrings.Appearance.LiquidGlass.cornerRadiusFooter }, isVisible: customizes))
        VGAppearanceMenu.registerCapsuleSlider(id: "appearance.liquidGlass.cornerRadius", section: VGAppearanceMenu.glassShape, order: 100, title: { VGStrings.Appearance.LiquidGlass.cornerRadius }, setting: VGAppearanceSettings.glassCornerRadius, range: 0.0 ... 100.0, step: 5.0, format: VGAppearanceMenu.percent, icons: (left: .system("square"), right: .system("capsule")), hidesTitle: true)

        // «Размытие»: only the system's glass has a blur radius to set.
        VGMenuRegistry.register(section: VGMenuSectionDescriptor(id: VGAppearanceMenu.glassBlur, screen: .tab(tab), order: 500, header: { VGStrings.Appearance.LiquidGlass.blur }, footer: { _ in VGStrings.Appearance.LiquidGlass.blurFooter }, isVisible: { context in
            return customizes(context) && VGGlassRuntime.systemGlassIsAvailable && VGGlassKind(rawValue: VGAppearanceSettings.glassKind.value) != .telegram
        }))
        VGAppearanceMenu.registerCapsuleSlider(id: "appearance.liquidGlass.blur", section: VGAppearanceMenu.glassBlur, order: 100, title: { VGStrings.Appearance.LiquidGlass.blur }, setting: VGAppearanceSettings.glassBlur, range: 0.0 ... 20.0, step: 1.0, format: { value in
            if value < 0.5 {
                return VGStrings.Appearance.LiquidGlass.blurSystem
            }
            return VGAppearanceMenu.points(value)
        }, icons: (left: .system("circle.dotted"), right: .system("circle.fill")), hidesTitle: true)

        // Reset (the kind and «Как в системе» stay).
        VGMenuRegistry.register(section: VGMenuSectionDescriptor(id: VGAppearanceMenu.glassReset, screen: .tab(tab), order: 600, isVisible: customizes))
        VGMenuRegistry.register(VGMenuRow(id: "appearance.liquidGlass.reset", section: VGAppearanceMenu.glassReset, order: 100, title: { VGStrings.Appearance.LiquidGlass.reset }, kind: .action({ _ in
            VGAppearanceSettings.glassTransparency.reset()
            VGAppearanceSettings.glassStyle.reset()
            VGAppearanceSettings.glassTintColor.reset()
            VGAppearanceSettings.glassTintIntensity.reset()
            VGAppearanceSettings.glassCornerRadius.reset()
            VGAppearanceSettings.glassBlur.reset()
            VGAppearanceSettings.glassInteractive.reset()
        }), isDestructive: true))
    }

    // MARK: Font tab

    /// The user's own fonts (owner 2026-10-27), then the system font and its designs, then the
    /// families preinstalled in iOS. Nothing bundled, no font licenses to list.
    private static func registerFont() {
        VGAppearanceMenu.registerCustomFonts()

        VGMenuRegistry.register(section: VGMenuSectionDescriptor(id: VGAppearanceMenu.fontSystem, screen: .tab(VGAppearanceMenu.fontTab), order: 300, header: { VGStrings.Appearance.Font.systemHeader }, footer: { _ in
            if VGFonts.needsRestart {
                return VGStrings.Core.requiresRestartFooter
            }
            return VGStrings.Appearance.Font.systemFooter
        }))
        var order = 100
        for family in [VGFontFamily.system] + VGFonts.designFamilies {
            VGAppearanceMenu.registerFontRow(family: family, section: VGAppearanceMenu.fontSystem, order: order)
            order += 100
        }

        VGMenuRegistry.register(section: VGMenuSectionDescriptor(id: VGAppearanceMenu.fontFamilies, screen: .tab(VGAppearanceMenu.fontTab), order: 400, header: { VGStrings.Appearance.Font.familiesHeader }, footer: { _ in VGStrings.Appearance.Font.familiesFooter }))
        order = 100
        for family in VGFonts.installedFamilies {
            VGAppearanceMenu.registerFontRow(family: family, section: VGAppearanceMenu.fontFamilies, order: order)
            order += 100
        }
    }

    private static func registerFontRow(family: VGFontFamily, section: VGMenuSectionID, order: Int) {
        // «SF Mono», «New York» find the rows of the system designs too.
        let properName = VGFonts.properName(family)
        VGMenuRegistry.register(VGMenuRow(id: "appearance.font.\(family.rawValue)", section: section, order: order, title: { VGFonts.displayName(family) }, kind: .custom({ context in
            return VGAppearanceMenu.fontItem(family: family, context: context)
        }), isVisible: { _ in VGFonts.isAvailable(family) }, searchKeywords: { properName.map { [$0] } ?? [] }))
    }

    /// «Свои шрифты»: a row per added font (fixed slots: the registry is static, the list is a
    /// setting), «Добавить шрифт…» and «Удалить шрифт…».
    private static func registerCustomFonts() {
        VGMenuRegistry.register(section: VGMenuSectionDescriptor(id: VGAppearanceMenu.fontCustom, screen: .tab(VGAppearanceMenu.fontTab), order: 200, header: { VGStrings.Appearance.Font.customHeader }, footer: { _ in
            if VGFonts.needsRestart && VGFonts.selectedCustomFont != nil {
                return VGStrings.Core.requiresRestartFooter
            }
            return VGStrings.Appearance.Font.customFooter
        }))
        for index in 0 ..< VGCustomFonts.maximumCount {
            let font: () -> VGCustomFont? = {
                let fonts = VGCustomFonts.fonts
                return index < fonts.count ? fonts[index] : nil
            }
            VGMenuRegistry.register(VGMenuRow(id: "appearance.font.custom.\(index)", section: VGAppearanceMenu.fontCustom, order: 100 + index * 10, title: { font()?.familyName ?? "" }, kind: .custom({ context in
                guard let customFont = font() else {
                    return VGAppearanceMenu.fontItem(family: .system, context: context)
                }
                return VGAppearanceMenu.customFontItem(customFont, context: context)
            }), isVisible: { _ in font() != nil }))
        }
        VGMenuRegistry.register(VGMenuRow(id: "appearance.font.add", section: VGAppearanceMenu.fontCustom, order: 500, title: { VGStrings.Appearance.Font.add }, kind: .action({ context in
            VGPickers.pickFont(context: context)
        }), searchKeywords: { [VGStrings.Appearance.Font.keywords] }))
        VGMenuRegistry.register(VGMenuRow(id: "appearance.font.remove", section: VGAppearanceMenu.fontCustom, order: 600, title: { VGStrings.Appearance.Font.remove }, kind: .action({ context in
            VGAppearanceMenu.presentRemoveFont(context: context)
        }), isVisible: { _ in !VGCustomFonts.fonts.isEmpty }, isDestructive: true))
    }

    private static func customFontItem(_ customFont: VGCustomFont, context: VGMenuContext) -> ListViewItem {
        let presentationData = context.itemListPresentationData
        let sample = VGFonts.sampleImage(customFont: customFont, color: presentationData.theme.list.itemPrimaryTextColor)
        let detail: String? = VGFonts.hasCyrillic(customFont) ? nil : VGStrings.Appearance.Font.noCyrillic
        return ItemListCheckboxItem(presentationData: presentationData, systemStyle: .glass, icon: sample, iconSize: sample?.size, title: customFont.familyName, subtitle: detail, style: .right, checked: VGFonts.selectedCustomFont == customFont, zeroSeparatorInsets: false, sectionId: context.sectionId, action: {
            VGMenuBinding.global(VGAppearanceSettings.fontFamily).set(VGCustomFonts.settingValue(customFont), in: context)
        })
    }

    private static func presentRemoveFont(context: VGMenuContext) {
        let sheet = UIAlertController(title: VGStrings.Appearance.Font.removeTitle, message: nil, preferredStyle: .actionSheet)
        for customFont in VGCustomFonts.fonts {
            sheet.addAction(UIAlertAction(title: customFont.familyName, style: .destructive, handler: { _ in
                VGCustomFonts.remove(customFont)
            }))
        }
        sheet.addAction(UIAlertAction(title: context.presentationData.strings.Common_Cancel, style: .cancel, handler: nil))
        context.presentNative(sheet)
    }

    private static func fontItem(family: VGFontFamily, context: VGMenuContext) -> ListViewItem {
        let presentationData = context.itemListPresentationData
        let isSelected = VGFonts.selectedCustomFont == nil && VGFonts.selectedFamily == family
        let sample = VGFonts.sampleImage(family: family, color: presentationData.theme.list.itemPrimaryTextColor)
        return ItemListCheckboxItem(presentationData: presentationData, systemStyle: .glass, icon: sample, iconSize: sample?.size, title: VGFonts.displayName(family), subtitle: VGFonts.detail(family), style: .right, checked: isSelected, zeroSeparatorInsets: false, sectionId: context.sectionId, action: {
            VGMenuBinding.global(VGAppearanceSettings.fontFamily).set(family.rawValue, in: context)
        })
    }

    // MARK: «Тема и фон»

    private static func registerTheme() {
        let tab = VGMenuTabID.appearanceThemeBackground

        VGMenuRegistry.register(VGMenuRow(
            id: "appearance.theme.preview",
            section: .preview(of: tab),
            order: 100,
            title: { "" },
            // Live: the theme follows its sliders while dragged; the animated background, the snow
            // and the edge bands are shown as in a chat (U6, U7).
            kind: .preview(.miniChat(VGAppearancePreview.configuration(scope: "appearance.theme", overlays: true, content: { _ in
                return VGAppearancePreview.sampleContent()
            })))
        ))

        let main = VGMenuSectionID.main(of: tab)
        VGMenuRegistry.register(VGMenuRow(id: "appearance.theme.amoled", section: main, order: 100, title: { VGStrings.Appearance.Theme.amoled }, subtitle: { VGStrings.Appearance.Theme.amoledInfo }, kind: .toggle(.global(VGAppearanceSettings.amoled)), searchKeywords: { [VGStrings.Appearance.Theme.amoledKeywords] }))
        VGMenuRegistry.register(VGMenuRow(id: "appearance.theme.amoledKeyboard", section: main, order: 200, title: { VGStrings.Appearance.Theme.amoledKeyboard }, subtitle: { VGStrings.Appearance.Theme.amoledKeyboardInfo }, kind: .toggle(.global(VGAppearanceSettings.amoledKeyboard))))
        VGMenuRegistry.register(VGMenuRow(id: "appearance.theme.hideSeparators", section: main, order: 300, title: { VGStrings.Appearance.Theme.hideSeparators }, kind: .toggle(.global(VGAppearanceSettings.hideSeparators))))
        VGMenuRegistry.register(VGMenuRow(id: "appearance.theme.nameSaturation", section: main, order: 400, title: { VGStrings.Appearance.Theme.nameSaturation }, subtitle: { VGStrings.Appearance.Theme.nameSaturationInfo }, kind: .slider(.global(VGAppearanceSettings.nameColorSaturation), range: 0.0 ... 100.0, step: 5.0, format: VGAppearanceMenu.percent)))

        // «Затемнение краёв» (one group since 2026-10-27): the kind of band, then only what it uses.
        VGMenuRegistry.register(section: VGMenuSectionDescriptor(id: VGAppearanceMenu.themeEdges, screen: .tab(tab), order: 400, header: { VGStrings.Appearance.Edges.header }, footer: { _ in VGStrings.Appearance.Edges.footer }))
        let edgeStyle: () -> VGEdgeStyle = { VGEdgeStyle(rawValue: VGAppearanceSettings.edgeStyle.value) ?? .off }
        let edgesOn: (VGMenuContext) -> Bool = { _ in edgeStyle() != .off }
        VGMenuRegistry.register(VGMenuRow(id: "appearance.edges.style", section: VGAppearanceMenu.themeEdges, order: 100, title: { VGStrings.Appearance.Edges.header }, kind: .discreteChoice(.global(VGAppearanceSettings.edgeStyle), options: [
            VGMenuChoiceOption(value: VGEdgeStyle.off.rawValue, title: { VGStrings.Appearance.Edges.styleOff }),
            VGMenuChoiceOption(value: VGEdgeStyle.blur.rawValue, title: { VGStrings.Appearance.Edges.styleBlur }),
            VGMenuChoiceOption(value: VGEdgeStyle.gradient.rawValue, title: { VGStrings.Appearance.Edges.styleGradient })
        ]), searchKeywords: { [VGStrings.Appearance.Edges.keywords] }))
        VGMenuRegistry.register(VGMenuRow(id: "appearance.edges.intensity", section: VGAppearanceMenu.themeEdges, order: 200, title: { VGStrings.Appearance.Edges.intensity }, kind: .slider(.global(VGAppearanceSettings.edgeIntensity), range: 0.0 ... 100.0, step: 5.0, format: VGAppearanceMenu.percent), isVisible: edgesOn))
        VGMenuRegistry.register(VGMenuRow(id: "appearance.edges.size", section: VGAppearanceMenu.themeEdges, order: 300, title: { VGStrings.Appearance.Edges.size }, kind: .slider(.global(VGAppearanceSettings.edgeSize), range: VGEdgeStyle.sizeRange, step: 4.0, format: VGAppearanceMenu.points), isVisible: edgesOn))
        VGMenuRegistry.register(VGMenuRow(id: "appearance.edges.color", section: VGAppearanceMenu.themeEdges, order: 400, title: { VGStrings.Appearance.Edges.color }, kind: .action({ context in
            // The picker starts where the old rows did: the bar's color for the blur, the accent for the gradient.
            let fallback = edgeStyle() == .gradient ? context.presentationData.theme.list.itemAccentColor : context.presentationData.theme.rootController.navigationBar.opaqueBackgroundColor
            VGColorPicker.present(context: context, setting: VGAppearanceSettings.edgeColor, fallback: fallback)
        }), isVisible: edgesOn, label: { _ in VGAppearanceMenu.colorLabel(VGAppearanceSettings.edgeColor) }))
        // Back to «Automatic» (the bar's color, following the theme) once a color was chosen.
        VGMenuRegistry.register(VGMenuRow(id: "appearance.edges.resetColor", section: VGAppearanceMenu.themeEdges, order: 450, title: { VGStrings.Appearance.Edges.resetColor }, kind: .action({ _ in
            VGAppearanceSettings.edgeColor.reset()
        }), isVisible: { context in edgesOn(context) && !VGAppearanceSettings.edgeColor.value.isEmpty }, isDestructive: true))
        VGMenuRegistry.register(VGMenuRow(id: "appearance.edges.hideInChatList", section: VGAppearanceMenu.themeEdges, order: 500, title: { VGStrings.Appearance.Edges.hideInChatList }, kind: .toggle(.global(VGAppearanceSettings.edgeHideInChatList)), isVisible: { _ in edgeStyle() == .gradient }))

        // Animated chat background.
        VGMenuRegistry.register(section: VGMenuSectionDescriptor(id: VGAppearanceMenu.themeBackground, screen: .tab(tab), order: 500, header: { VGStrings.Appearance.Background.chatHeader }, footer: { _ in VGStrings.Appearance.Background.footer }))
        VGAppearanceMenu.registerBackgroundRows(kind: .chat, section: VGAppearanceMenu.themeBackground, idPrefix: "appearance.chatBackground")

        // Snowfall.
        VGMenuRegistry.register(section: VGMenuSectionDescriptor(id: VGAppearanceMenu.themeSnow, screen: .tab(tab), order: 600, header: { VGStrings.Appearance.Snow.header }, footer: { _ in
            // Says so when the system is what stops the snow right now (the switch alone looked broken).
            if VGAppearanceSettings.snow.value && VGSystemState.current {
                return VGStrings.Appearance.Snow.footer + "\n\n" + VGStrings.Appearance.Snow.pausedNow
            }
            return VGStrings.Appearance.Snow.footer
        }))
        let snowOn: (VGMenuContext) -> Bool = { _ in VGAppearanceSettings.snow.value }
        VGMenuRegistry.register(VGMenuRow(id: "appearance.snow.enabled", section: VGAppearanceMenu.themeSnow, order: 100, title: { VGStrings.Appearance.Snow.enabled }, kind: .toggle(.global(VGAppearanceSettings.snow)), searchKeywords: { [VGStrings.Appearance.Snow.keywords] }))
        VGMenuRegistry.register(VGMenuRow(id: "appearance.snow.style", section: VGAppearanceMenu.themeSnow, order: 200, title: { VGStrings.Appearance.Snow.style }, kind: .choice(.global(VGAppearanceSettings.snowStyle), options: [
            VGMenuChoiceOption(value: VGSnowStyle.snow.rawValue, title: { VGStrings.Appearance.Snow.styleSnow }),
            VGMenuChoiceOption(value: VGSnowStyle.lightning.rawValue, title: { VGStrings.Appearance.Snow.styleLightning })
        ]), isVisible: snowOn))
        VGMenuRegistry.register(VGMenuRow(id: "appearance.snow.intensity", section: VGAppearanceMenu.themeSnow, order: 300, title: { VGStrings.Appearance.Snow.intensity }, kind: .slider(.global(VGAppearanceSettings.snowIntensity), range: 10.0 ... 100.0, step: 5.0, format: VGAppearanceMenu.percent), isVisible: snowOn))
        VGMenuRegistry.register(VGMenuRow(id: "appearance.snow.hideInChats", section: VGAppearanceMenu.themeSnow, order: 400, title: { VGStrings.Appearance.Snow.hideInChats }, kind: .toggle(.global(VGAppearanceSettings.snowHideInChats)), isVisible: snowOn))
    }

    /// Rows of an animated background: on/off (once a file exists), pick, opacity, delete.
    private static func registerBackgroundRows(kind: VGAnimatedBackgroundKind, section: VGMenuSectionID, idPrefix: String) {
        let hasFile: (VGMenuContext) -> Bool = { _ in kind.versionSetting.value != 0 }
        VGMenuRegistry.register(VGMenuRow(id: "\(idPrefix).enabled", section: section, order: 100, title: { VGStrings.Appearance.Background.enabled }, kind: .toggle(.global(kind.enabledSetting)), isVisible: hasFile))
        VGMenuRegistry.register(VGMenuRow(id: "\(idPrefix).pick", section: section, order: 200, title: { VGStrings.Appearance.Background.pick }, subtitle: { VGStrings.Appearance.Background.pickInfo }, kind: .action({ context in
            VGPickers.pickBackground(context: context, kind: kind)
        }), searchKeywords: { [VGStrings.Appearance.Background.keywords] }, label: { _ in
            return kind.versionSetting.value != 0 ? VGStrings.Appearance.Background.isSet : VGStrings.Appearance.Background.notSet
        }))
        VGMenuRegistry.register(VGMenuRow(id: "\(idPrefix).opacity", section: section, order: 300, title: { VGStrings.Appearance.Background.opacity }, kind: .slider(.global(kind.opacitySetting), range: 5.0 ... 100.0, step: 5.0, format: VGAppearanceMenu.percent), isVisible: hasFile))
        VGMenuRegistry.register(VGMenuRow(id: "\(idPrefix).remove", section: section, order: 400, title: { VGStrings.Appearance.Background.remove }, kind: .action({ _ in
            VGAnimatedBackgrounds.remove(kind)
        }), isVisible: hasFile, isDestructive: true))
    }

    // MARK: «Профиль»

    private static func registerProfile() {
        let tab = VGMenuTabID.appearanceProfileSettings
        VGMenuRegistry.register(section: VGMenuSectionDescriptor(id: VGAppearanceMenu.profileInfo, screen: .tab(tab), order: 300, header: { VGStrings.Appearance.Profile.header }, footer: { _ in VGStrings.Appearance.Profile.footer }))
        let rows: [(String, () -> String, (() -> String)?, VGSetting<Bool>)] = [
            ("appearance.profile.showId", { VGStrings.Appearance.Profile.showId }, nil, VGAppearanceSettings.profileShowId),
            ("appearance.profile.showDataCenter", { VGStrings.Appearance.Profile.showDataCenter }, { VGStrings.Appearance.Profile.showDataCenterInfo }, VGAppearanceSettings.profileShowDataCenter),
            ("appearance.profile.showDates", { VGStrings.Appearance.Profile.showDates }, { VGStrings.Appearance.Profile.showDatesInfo }, VGAppearanceSettings.profileShowDates),
            ("appearance.profile.hideDescription", { VGStrings.Appearance.Profile.hideDescription }, nil, VGAppearanceSettings.profileHideDescription),
            ("appearance.profile.hideShareButton", { VGStrings.Appearance.Profile.hideShareButton }, nil, VGAppearanceSettings.profileHideShareButton),
            ("appearance.profile.hideStarRating", { VGStrings.Appearance.Profile.hideStarRating }, nil, VGAppearanceSettings.profileHideStarRating)
        ]
        var order = 100
        for (id, title, subtitle, setting) in rows {
            VGMenuRegistry.register(VGMenuRow(id: id, section: VGAppearanceMenu.profileInfo, order: order, title: title, subtitle: subtitle, kind: .toggle(.global(setting))))
            order += 100
        }

        VGMenuRegistry.register(section: VGMenuSectionDescriptor(id: VGAppearanceMenu.profileBackground, screen: .tab(tab), order: 400, header: { VGStrings.Appearance.Background.profileHeader }, footer: { _ in VGStrings.Appearance.Background.profileFooter }))
        VGAppearanceMenu.registerBackgroundRows(kind: .profile, section: VGAppearanceMenu.profileBackground, idPrefix: "appearance.profileBackground")
    }
}
