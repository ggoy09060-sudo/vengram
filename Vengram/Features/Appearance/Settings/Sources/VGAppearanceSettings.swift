import Foundation
import VGCore

/// Every appearance setting of Vengram, declared once (FOUNDATION_SPEC §3.1). Kept in its own small
/// module (VGCore only) so the upstream modules that draw them — down to the bubble background, which
/// sits below TelegramCore — read the same registry the menu writes.
///
/// Cells and layout never read these one by one on their hot paths: they read the immutable
/// `VGAppearanceSnapshot.current`, rebuilt once per change.
public enum VGAppearanceSettings {
    // MARK: Font (applied at launch: upstream keeps fonts in file-scope constants)

    /// `VGFontFamily.rawValue`; "system" = Telegram's font. Or "custom:<file>" — a font the user
    /// added (owner 2026-10-27, `customFonts`). Any other value reads as "system".
    public static let fontFamily = VGSetting<String>("appearance.font.family", default: "system", flags: [.requiresRestart])
    /// Fonts the user added from Files, in the order added: "<file name>\t<family name>". The files
    /// live in the app's container (Application Support/vengram/appearance/userFonts).
    /// Not exported: the files stay on this device.
    public static let customFonts = VGSetting<[String]>("appearance.font.custom", default: [], flags: [.noExport])

    // MARK: Bubbles

    public static let bubbleEditor = VGSetting<Bool>("appearance.bubbles.editor", default: false)
    public static let bubbleIncomingRadius = VGSetting<Double>("appearance.bubbles.incomingRadius", default: 16.0)
    public static let bubbleOutgoingRadius = VGSetting<Double>("appearance.bubbles.outgoingRadius", default: 16.0)
    /// Horizontal text inset inside a bubble, pt.
    public static let bubblePadding = VGSetting<Double>("appearance.bubbles.padding", default: 11.0)
    /// Share of the upstream maximum bubble width, %.
    public static let bubbleWidth = VGSetting<Double>("appearance.bubbles.width", default: 100.0)
    public static let bubbleBackgroundOpacity = VGSetting<Double>("appearance.bubbles.backgroundOpacity", default: 100.0)
    public static let bubbleOutlineOpacity = VGSetting<Double>("appearance.bubbles.outlineOpacity", default: 0.0)
    /// pt, 0.5…3 in steps of 0.5 (OWN1108: the outline's thickness). 0.5 = Telegram's own hairline.
    public static let bubbleOutlineWidth = VGSetting<Double>("appearance.bubbles.outlineWidth", default: 0.5)
    /// "RRGGBB"; "" = the message's text color (as before OWN1108).
    public static let bubbleOutlineColor = VGSetting<String>("appearance.bubbles.outlineColor", default: "")
    /// `VGBubbleStyle.rawValue` (OWN1108): a solid fill, or liquid glass.
    public static let bubbleStyle = VGSetting<String>("appearance.bubbles.style", default: VGBubbleStyle.solid.rawValue)
    /// %, 0…100: how transparent liquid-glass bubbles are (owner 2026-11-09, «как тут крутая прозрачность»). 0 — frosted,
    /// coloured; 100 — clear glass with only a trace of the bubble's colour. From 70 the system's clear material.
    public static let bubbleGlassTransparency = VGSetting<Double>("appearance.bubbles.glassTransparency", default: 35.0)
    public static let bubbleHideTails = VGSetting<Bool>("appearance.bubbles.hideTails", default: false)

    // MARK: Checkmarks ("" = the theme's color)

    public static let readCheckColor = VGSetting<String>("appearance.checkmarks.readColor", default: "")
    public static let unreadCheckColor = VGSetting<String>("appearance.checkmarks.unreadColor", default: "")
    public static let unreadCheckSameAsRead = VGSetting<Bool>("appearance.checkmarks.unreadSameAsRead", default: false)
    public static let checkColorsInChatList = VGSetting<Bool>("appearance.checkmarks.inChatList", default: false)

    // MARK: Stickers

    /// %, 50…200 (bigger than 100 since 2026-10-27; a big sticker still fits the chat's width).
    public static let stickerSize = VGSetting<Double>("appearance.stickers.size", default: 100.0)
    public static let stickerHideTime = VGSetting<Bool>("appearance.stickers.hideTime", default: false)

    // MARK: Messages

    public static let wideChannelPosts = VGSetting<Bool>("appearance.messages.wideChannelPosts", default: false)
    public static let secondsInTime = VGSetting<Bool>("appearance.messages.secondsInTime", default: false)
    /// `VGHiddenReactions.rawValue` (one choice since 2026-10-27; replaced «…in chats» / «…in channels»).
    public static let hideReactions = VGSetting<String>("appearance.messages.hideReactions", default: VGHiddenReactions.off.rawValue)
    public static let hideEdited = VGSetting<Bool>("appearance.messages.hideEdited", default: false)
    public static let hideTime = VGSetting<Bool>("appearance.messages.hideTime", default: false)
    /// `VGHiddenFormatting.rawValue` (one choice since 2026-10-27; replaced «…incoming» / «…own»).
    public static let hideFormatting = VGSetting<String>("appearance.messages.hideFormatting", default: VGHiddenFormatting.off.rawValue)
    public static let hideChannelComments = VGSetting<Bool>("appearance.messages.hideChannelComments", default: false)
    public static let hideViewCounts = VGSetting<Bool>("appearance.messages.hideViewCounts", default: false)
    public static let colorSwatches = VGSetting<Bool>("appearance.messages.colorSwatches", default: false)
    public static let authorOnlineIndicator = VGSetting<Bool>("appearance.messages.authorOnline", default: false)
    public static let exactLastSeen = VGSetting<Bool>("appearance.messages.exactLastSeen", default: false)
    /// `VGTripleTapDelete.rawValue`.
    public static let tripleTapDelete = VGSetting<String>("appearance.messages.tripleTapDelete", default: "off")
    public static let noSelectionBlur = VGSetting<Bool>("appearance.messages.noSelectionBlur", default: false)

    // MARK: Chat top bar

    public static let hideBackButton = VGSetting<Bool>("appearance.chatTopBar.hideBackButton", default: false)
    public static let hideTitlePanel = VGSetting<Bool>("appearance.chatTopBar.hideTitle", default: false)
    public static let hideAvatar = VGSetting<Bool>("appearance.chatTopBar.hideAvatar", default: false)
    public static let hidePinnedMessages = VGSetting<Bool>("appearance.chatTopBar.hidePinned", default: false)

    // MARK: Theme

    public static let amoled = VGSetting<Bool>("appearance.theme.amoled", default: false)
    public static let amoledKeyboard = VGSetting<Bool>("appearance.theme.amoledKeyboard", default: false)
    public static let hideSeparators = VGSetting<Bool>("appearance.theme.hideSeparators", default: false)
    /// %, 0…100; 100 = the server's colors.
    public static let nameColorSaturation = VGSetting<Double>("appearance.theme.nameSaturation", default: 100.0)

    // MARK: Liquid Glass (OWN1108, back after 2026-10-27; a new prefix: `appearance.glass.*` is wiped by a migration)

    /// `VGGlassKind.rawValue`: the system's glass (iOS 26+) or Telegram's own. A glass view picks its
    /// implementation when it is made, so the change applies after a restart.
    public static let glassKind = VGSetting<String>("appearance.liquidGlass.kind", default: VGGlassKind.system.rawValue, flags: [.requiresRestart])
    /// On: the glass as the system draws it (Telegram's look). Off: `glassTransparency` applies.
    public static let glassFollowSystem = VGSetting<Bool>("appearance.liquidGlass.followSystem", default: true)
    /// %, 0…100; 50 = Telegram's own glass, 0 — nearly opaque, 100 — clear.
    public static let glassTransparency = VGSetting<Double>("appearance.liquidGlass.transparency", default: 50.0)
    // The rest of the glass (owner 2026-11-09: «полноценный цвет, закругление, абсолютно все»). All of it
    // applies only while «Как в системе» is off, to every glass view of the app (bars, buttons, the tab bar,
    // the message field), and at once: a glass view reads it on its next layout.
    /// `VGGlassStyle.rawValue`: the regular glass, or the clear one (iOS 26's `UIGlassEffect.Style.clear`).
    public static let glassStyle = VGSetting<String>("appearance.liquidGlass.style", default: VGGlassStyle.regular.rawValue)
    /// "RRGGBB"; "" = no colour of one's own.
    public static let glassTintColor = VGSetting<String>("appearance.liquidGlass.tintColor", default: "")
    /// %, 0…100: how strongly the colour tints the glass.
    public static let glassTintIntensity = VGSetting<Double>("appearance.liquidGlass.tintIntensity", default: 35.0)
    /// %, 0…100 of the rounding Telegram gives each glass view; 100 = as Telegram draws it, 0 = square corners.
    public static let glassCornerRadius = VGSetting<Double>("appearance.liquidGlass.cornerRadius", default: 100.0)
    /// pt, 0…20 (the system's glass only); 0 = the system's own blur.
    public static let glassBlur = VGSetting<Double>("appearance.liquidGlass.blur", default: 0.0)
    /// The glass answers a press (lifts and glows, `UIGlassEffect.isInteractive`).
    public static let glassInteractive = VGSetting<Bool>("appearance.liquidGlass.interactive", default: true)

    // MARK: Screen edges («Затемнение краёв»: one group since 2026-10-27 instead of blur + gradient)

    /// `VGEdgeStyle.rawValue`.
    public static let edgeStyle = VGSetting<String>("appearance.edges.style", default: VGEdgeStyle.off.rawValue)
    /// "" = automatic (the theme's background).
    public static let edgeColor = VGSetting<String>("appearance.edges.color", default: "")
    /// pt, `VGEdgeStyle.sizeRange`.
    public static let edgeSize = VGSetting<Double>("appearance.edges.size", default: VGEdgeStyle.defaultSize)
    /// %, 0…100.
    public static let edgeIntensity = VGSetting<Double>("appearance.edges.intensity", default: VGEdgeStyle.defaultIntensity)
    /// The gradient only (the blur is never drawn in the chat list).
    public static let edgeHideInChatList = VGSetting<Bool>("appearance.edges.hideInChatList", default: false)

    // MARK: Animated backgrounds (files live in the app container; settings keep only a version)

    public static let chatBackground = VGSetting<Bool>("appearance.chatBackground.enabled", default: false)
    public static let chatBackgroundOpacity = VGSetting<Double>("appearance.chatBackground.opacity", default: 30.0)
    /// Version of the converted file; 0 = none. Bumps on every new pick so players reload.
    public static let chatBackgroundVersion = VGSetting<Int>("appearance.chatBackground.version", default: 0, flags: [.noExport])
    public static let profileBackground = VGSetting<Bool>("appearance.profileBackground.enabled", default: false)
    public static let profileBackgroundOpacity = VGSetting<Double>("appearance.profileBackground.opacity", default: 50.0)
    public static let profileBackgroundVersion = VGSetting<Int>("appearance.profileBackground.version", default: 0, flags: [.noExport])

    // MARK: Snowfall (also the former «New Year» wallpaper effect)

    public static let snow = VGSetting<Bool>("appearance.snow.enabled", default: false)
    /// `VGSnowStyle.rawValue`.
    public static let snowStyle = VGSetting<String>("appearance.snow.style", default: "snow")
    /// %, 10…100.
    public static let snowIntensity = VGSetting<Double>("appearance.snow.intensity", default: 100.0)
    public static let snowHideInChats = VGSetting<Bool>("appearance.snow.hideInChats", default: false)

    // MARK: Profile

    /// On by default, as Swiftgram's `showProfileId` (W6-SGD, owner's decision 2026-10-29).
    public static let profileShowId = VGSetting<Bool>("appearance.profile.showId", default: true)
    public static let profileShowDataCenter = VGSetting<Bool>("appearance.profile.showDataCenter", default: false)
    /// On by default: Swiftgram's `showCreationDate` is on, and its «mutual contact» and «joined» rows
    /// have no switch at all (W6-SGD).
    public static let profileShowDates = VGSetting<Bool>("appearance.profile.showDates", default: true)
    public static let profileHideDescription = VGSetting<Bool>("appearance.profile.hideDescription", default: false)
    public static let profileHideShareButton = VGSetting<Bool>("appearance.profile.hideShareButton", default: false)
    public static let profileHideStarRating = VGSetting<Bool>("appearance.profile.hideStarRating", default: false)

    /// Touches every declaration so the registry knows them before export, search and migrations.
    public static func declare() {
        let _ = VGAppearanceSettings.fontFamily
        let _ = VGAppearanceSettings.customFonts
        let _ = VGAppearanceSettings.bubbleEditor
        let _ = VGAppearanceSettings.bubbleIncomingRadius
        let _ = VGAppearanceSettings.bubbleOutgoingRadius
        let _ = VGAppearanceSettings.bubblePadding
        let _ = VGAppearanceSettings.bubbleWidth
        let _ = VGAppearanceSettings.bubbleBackgroundOpacity
        let _ = VGAppearanceSettings.bubbleOutlineOpacity
        let _ = VGAppearanceSettings.bubbleOutlineWidth
        let _ = VGAppearanceSettings.bubbleOutlineColor
        let _ = VGAppearanceSettings.bubbleStyle
        let _ = VGAppearanceSettings.bubbleGlassTransparency
        let _ = VGAppearanceSettings.bubbleHideTails
        let _ = VGAppearanceSettings.readCheckColor
        let _ = VGAppearanceSettings.unreadCheckColor
        let _ = VGAppearanceSettings.unreadCheckSameAsRead
        let _ = VGAppearanceSettings.checkColorsInChatList
        let _ = VGAppearanceSettings.stickerSize
        let _ = VGAppearanceSettings.stickerHideTime
        let _ = VGAppearanceSettings.wideChannelPosts
        let _ = VGAppearanceSettings.secondsInTime
        let _ = VGAppearanceSettings.hideReactions
        let _ = VGAppearanceSettings.hideEdited
        let _ = VGAppearanceSettings.hideTime
        let _ = VGAppearanceSettings.hideFormatting
        let _ = VGAppearanceSettings.hideChannelComments
        let _ = VGAppearanceSettings.hideViewCounts
        let _ = VGAppearanceSettings.colorSwatches
        let _ = VGAppearanceSettings.authorOnlineIndicator
        let _ = VGAppearanceSettings.exactLastSeen
        let _ = VGAppearanceSettings.tripleTapDelete
        let _ = VGAppearanceSettings.noSelectionBlur
        let _ = VGAppearanceSettings.hideBackButton
        let _ = VGAppearanceSettings.hideTitlePanel
        let _ = VGAppearanceSettings.hideAvatar
        let _ = VGAppearanceSettings.hidePinnedMessages
        let _ = VGAppearanceSettings.amoled
        let _ = VGAppearanceSettings.amoledKeyboard
        let _ = VGAppearanceSettings.hideSeparators
        let _ = VGAppearanceSettings.nameColorSaturation
        let _ = VGAppearanceSettings.glassKind
        let _ = VGAppearanceSettings.glassFollowSystem
        let _ = VGAppearanceSettings.glassTransparency
        let _ = VGAppearanceSettings.glassStyle
        let _ = VGAppearanceSettings.glassTintColor
        let _ = VGAppearanceSettings.glassTintIntensity
        let _ = VGAppearanceSettings.glassCornerRadius
        let _ = VGAppearanceSettings.glassBlur
        let _ = VGAppearanceSettings.glassInteractive
        let _ = VGAppearanceSettings.edgeStyle
        let _ = VGAppearanceSettings.edgeColor
        let _ = VGAppearanceSettings.edgeSize
        let _ = VGAppearanceSettings.edgeIntensity
        let _ = VGAppearanceSettings.edgeHideInChatList
        let _ = VGAppearanceSettings.chatBackground
        let _ = VGAppearanceSettings.chatBackgroundOpacity
        let _ = VGAppearanceSettings.chatBackgroundVersion
        let _ = VGAppearanceSettings.profileBackground
        let _ = VGAppearanceSettings.profileBackgroundOpacity
        let _ = VGAppearanceSettings.profileBackgroundVersion
        let _ = VGAppearanceSettings.snow
        let _ = VGAppearanceSettings.snowStyle
        let _ = VGAppearanceSettings.snowIntensity
        let _ = VGAppearanceSettings.snowHideInChats
        let _ = VGAppearanceSettings.profileShowId
        let _ = VGAppearanceSettings.profileShowDataCenter
        let _ = VGAppearanceSettings.profileShowDates
        let _ = VGAppearanceSettings.profileHideDescription
        let _ = VGAppearanceSettings.profileHideShareButton
        let _ = VGAppearanceSettings.profileHideStarRating
    }
}

/// The fonts offered in the menu: the system font, its designs and families preinstalled in iOS 15+
/// (owner decision 2026-10-22: nothing bundled). Fonts the user adds are not cases here: they are
/// "custom:<file>" values of `appearance.font.family` (owner 2026-10-27). The raw values are stored in
/// `appearance.font.family`; the old Vengram's values (bundled free fonts, «imported») are not
/// among them and read as `.system`.
public enum VGFontFamily: String, CaseIterable {
    /// Telegram's font (SF Pro): no substitution at all.
    case system
    // Designs of the system font.
    case rounded
    case serif
    case monospaced
    // Families preinstalled in iOS; the menu lists them in this order (with Cyrillic first).
    case helveticaNeue
    case arial
    case avenirNext
    case gillSans
    case trebuchet
    case verdana
    case georgia
    case timesNewRoman
    case palatino
    case baskerville
    case charter
    case cochin
    case hoeflerText
    case iowanOldStyle
    case rockwell
    case americanTypewriter
    case markerFelt
    case noteworthy
    case chalkboard
    case menlo
    case courierNew
    case futura
    case optima
    case didot
    case bodoni

    /// The stored value as a family; anything unknown (a removed font) is the system font.
    public static func resolved(_ rawValue: String) -> VGFontFamily {
        return VGFontFamily(rawValue: rawValue) ?? .system
    }
}

public enum VGTripleTapDelete: String {
    case off
    case local
    case everyone
}

public enum VGSnowStyle: String {
    case snow
    case lightning
}

/// How the bubbles of the bubble editor are filled (OWN1108).
public enum VGBubbleStyle: String {
    case solid
    /// Translucent over a blurred copy of the wallpaper, with a light rim.
    case glass
}

/// Which Liquid Glass draws the bars, buttons and fields (OWN1108). Only iOS 26+ has the system's.
public enum VGGlassKind: String {
    case system
    case telegram
}

/// The glass material while «Как в системе» is off (2026-11-09).
public enum VGGlassStyle: String {
    case regular
    /// Clearer, for glass over media (`UIGlassEffect.Style.clear`; Telegram's glass draws its clear kind).
    case clear
}

/// "RRGGBB" / "#RRGGBB" → 0xRRGGBB; nil for "" and anything malformed.
public func vgAppearanceParseColor(_ value: String) -> UInt32? {
    var text = value.trimmingCharacters(in: .whitespaces)
    if text.hasPrefix("#") {
        text.removeFirst()
    }
    if text.count != 6 {
        return nil
    }
    return UInt32(text, radix: 16)
}

/// 0xRRGGBB → "RRGGBB".
public func vgAppearanceColorString(_ rgb: UInt32) -> String {
    return String(format: "%06X", Int(rgb & 0xffffff))
}
