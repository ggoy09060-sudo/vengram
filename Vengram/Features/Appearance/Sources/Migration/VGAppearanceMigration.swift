import Foundation
import VGCore
import VGAppearanceSettings

/// One-time move of the old Vengram's appearance settings (three stores: `FontCustomization.*` /
/// `GG.fontCustomization.*`, `GG.checkmark.*`, and the Vengram keys parked in SGSimpleSettings)
/// into the registry. Only values the user actually stored are moved: an absent key
/// leaves the new default (toggles off). Old «show …» toggles that were ON by default became
/// «hide …» toggles that are OFF by default.
///
/// Dead keys are not moved: `readStatusColor*` (no consumer), the `chatListGradient*` switches
/// (the gradient never painted; its color, size and strength only fill the one edge group when the
/// blur's are absent). The glass settings (`GG.liquidGlass*`) are not moved at all: the feature was
/// removed (owner 2026-10-27), its keys only go (`appearance.glass.removed.v1`).
enum VGAppearanceMigration {
    static func register() {
        VGMigrations.registerGlobal(id: "appearance.v1") { legacy in
            VGAppearanceMigration.moveBubbles(legacy)
            VGAppearanceMigration.moveCheckmarks(legacy)
            VGAppearanceMigration.moveMessages(legacy)
            VGAppearanceMigration.moveTheme(legacy)
            VGAppearanceMigration.moveEdges(legacy)
            VGAppearanceMigration.moveBackgrounds(legacy)
            VGAppearanceMigration.moveProfile(legacy)
        }
        VGMigrations.registerGlobal(id: "appearance.font.v2") { legacy in
            VGAppearanceMigration.dropRemovedFonts(legacy)
        }
        VGMigrations.registerGlobal(id: "appearance.merge.v1") { _ in
            VGAppearanceMigration.mergeRetiredSettings()
        }
        // «Стекло» (Liquid Glass) was removed by the owner on 2026-10-27, its upstream edits went back
        // to upstream. Whatever it stored goes once: the old client's keys and this app's
        // `appearance.glass.*` (build 185 and earlier).
        VGMigrations.registerGlobal(id: "appearance.glass.removed.v1") { legacy in
            for key in VGAppearanceMigration.removedGlassLegacyKeys {
                legacy.removeLegacyKey(key)
            }
            VGRetiredSettings.remove(prefixes: ["appearance.glass."])
        }
    }

    /// The old client's glass keys: its raw `UserDefaults` switches and the Swiftgram key of the system
    /// glass (`SGSimpleSettings.systemLiquidGlassEnabled` used the same name).
    static let removedGlassLegacyKeys: [String] = [
        "GG.liquidGlass", "GG.liquidGlassIntensity", "GG.liquidGlass.tintColor", "GG.liquidGlass.cornerRadius",
        "GG.liquidGlass.disableBlur", "GG.liquidGlass.disableShadow", "GG.liquidGlass.disableHighlight",
        "GG.liquidGlass.tabBar", "GG.liquidGlass.navBar", "GG.liquidGlass.search", "GG.liquidGlass.chatInput",
        "GG.liquidGlass.chatButtons", "GG.systemLiquidGlass.enabled"
    ]

    /// Builds ≤ 185 had two switches for hidden reactions, two for hidden formatting and nine rows
    /// of screen edges; since 2026-10-27 each is one setting (`VGAppearanceChoices.swift`). Their
    /// stored values are carried over once, then dropped from the settings file.
    static let retiredKeys: [String] = [
        "appearance.messages.hideReactionsInChats", "appearance.messages.hideReactionsInChannels",
        "appearance.messages.hideIncomingFormatting", "appearance.messages.hideOutgoingFormatting",
        "appearance.edges.blur", "appearance.edges.blurColor", "appearance.edges.blurSize", "appearance.edges.blurIntensity",
        "appearance.edges.gradient", "appearance.edges.gradientColor", "appearance.edges.gradientSize",
        "appearance.edges.gradientIntensity", "appearance.edges.gradientHideInChatList"
    ]

    private static func mergeRetiredSettings() {
        if let value = VGHiddenReactions.merged(inChats: VGRetiredSettings.value("appearance.messages.hideReactionsInChats", as: Bool.self), inChannels: VGRetiredSettings.value("appearance.messages.hideReactionsInChannels", as: Bool.self)) {
            VGAppearanceSettings.hideReactions.set(value.rawValue)
        }
        if let value = VGHiddenFormatting.merged(inIncoming: VGRetiredSettings.value("appearance.messages.hideIncomingFormatting", as: Bool.self), inOutgoing: VGRetiredSettings.value("appearance.messages.hideOutgoingFormatting", as: Bool.self)) {
            VGAppearanceSettings.hideFormatting.set(value.rawValue)
        }
        var old = VGEdgeMerge.Old()
        old.blur = VGRetiredSettings.value("appearance.edges.blur", as: Bool.self)
        old.blurColor = VGRetiredSettings.value("appearance.edges.blurColor", as: String.self)
        old.blurSize = VGRetiredSettings.value("appearance.edges.blurSize", as: Double.self)
        old.blurIntensity = VGRetiredSettings.value("appearance.edges.blurIntensity", as: Double.self)
        old.gradient = VGRetiredSettings.value("appearance.edges.gradient", as: Bool.self)
        old.gradientColor = VGRetiredSettings.value("appearance.edges.gradientColor", as: String.self)
        old.gradientSize = VGRetiredSettings.value("appearance.edges.gradientSize", as: Double.self)
        old.gradientIntensity = VGRetiredSettings.value("appearance.edges.gradientIntensity", as: Double.self)
        old.gradientHideInChatList = VGRetiredSettings.value("appearance.edges.gradientHideInChatList", as: Bool.self)
        if let merge = VGEdgeMerge.merged(old) {
            VGAppearanceMigration.apply(merge)
        }
        VGRetiredSettings.remove(keys: VGAppearanceMigration.retiredKeys)
    }

    private static func apply(_ merge: VGEdgeMerge) {
        if merge.style != .off {
            VGAppearanceSettings.edgeStyle.set(merge.style.rawValue)
        }
        if let color = merge.color, let rgb = vgAppearanceParseColor(color) {
            VGAppearanceSettings.edgeColor.set(vgAppearanceColorString(rgb))
        }
        if let size = merge.size {
            VGAppearanceSettings.edgeSize.set(size)
        }
        if let intensity = merge.intensity {
            VGAppearanceSettings.edgeIntensity.set(intensity)
        }
        if let hideInChatList = merge.hideInChatList {
            VGAppearanceSettings.edgeHideInChatList.set(hideInChatList)
        }
    }

    // MARK: Helpers

    private static func bool(_ legacy: VGLegacyDefaults, _ key: String, to setting: VGSetting<Bool>, inverted: Bool = false) {
        if let value = legacy.bool(key) {
            setting.set(inverted ? !value : value)
            legacy.removeLegacyKey(key)
        }
    }

    private static func double(_ legacy: VGLegacyDefaults, _ key: String, to setting: VGSetting<Double>, range: ClosedRange<Double>) {
        if let value = legacy.double(key) {
            setting.set(min(range.upperBound, max(range.lowerBound, value)))
            legacy.removeLegacyKey(key)
        }
    }

    /// The old checkmark colors were stored as `[r, g, b, a]` doubles.
    private static func rgbaColor(_ legacy: VGLegacyDefaults, _ key: String) -> String? {
        guard let components = legacy.object(key) as? [NSNumber], components.count >= 3 else {
            return nil
        }
        let r = UInt32(max(0.0, min(1.0, components[0].doubleValue)) * 255.0)
        let g = UInt32(max(0.0, min(1.0, components[1].doubleValue)) * 255.0)
        let b = UInt32(max(0.0, min(1.0, components[2].doubleValue)) * 255.0)
        return vgAppearanceColorString((r << 16) | (g << 8) | b)
    }

    /// The old code stored absolute paths, which break when iOS moves the app container: the same
    /// file name is looked up in Documents as well.
    static func legacyFile(_ path: String) -> URL? {
        if path.isEmpty {
            return nil
        }
        if FileManager.default.fileExists(atPath: path) {
            return URL(fileURLWithPath: path)
        }
        let name = (path as NSString).lastPathComponent
        guard !name.isEmpty, let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else {
            return nil
        }
        let candidate = documents.appendingPathComponent(name)
        return FileManager.default.fileExists(atPath: candidate.path) ? candidate : nil
    }

    /// Deletes a leftover directory off the main thread (migrations run on it at launch).
    static func removeInBackground(_ url: URL) {
        DispatchQueue.global(qos: .utility).async {
            if FileManager.default.fileExists(atPath: url.path) {
                try? FileManager.default.removeItem(at: url)
            }
        }
    }

    // MARK: Groups

    /// Fonts are only the ones that ship with iOS (owner decision 2026-10-22), so no font value is
    /// carried over; whatever pointed at a removed font goes:
    /// - the old Vengram's keys (it offered only its bundled free fonts and an imported file; the
    ///   last one is its «show fonts» list state) and `Documents/Fonts`, where its import copied every
    ///   picked file and never deleted one;
    /// - a family stored by an earlier build of this app (a removed bundled font, «imported») → the
    ///   system font (the default), and that build's directory of imported fonts.
    private static func dropRemovedFonts(_ legacy: VGLegacyDefaults) {
        for key in ["FontCustomization.isEnabled", "FontCustomization.selectedFont", "FontCustomization.isCustomSelected", "FontCustomization.importedFontPath", "FontCustomization.importedFontName", "FontCustomizationController.fontsExpanded"] {
            legacy.removeLegacyKey(key)
        }
        if VGFontFamily(rawValue: VGAppearanceSettings.fontFamily.value) == nil && !VGCustomFonts.isCustomValue(VGAppearanceSettings.fontFamily.value) {
            VGAppearanceSettings.fontFamily.reset()
        }
        if let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first {
            VGAppearanceMigration.removeInBackground(documents.appendingPathComponent("Fonts", isDirectory: true))
        }
        if let applicationSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first {
            VGAppearanceMigration.removeInBackground(applicationSupport.appendingPathComponent("vengram/appearance/fonts", isDirectory: true))
        }
    }

    private static func moveBubbles(_ legacy: VGLegacyDefaults) {
        VGAppearanceMigration.bool(legacy, "bubbleEditorEnabled", to: VGAppearanceSettings.bubbleEditor)
        VGAppearanceMigration.double(legacy, "bubbleIncomingRadius", to: VGAppearanceSettings.bubbleIncomingRadius, range: 0.0 ... 16.0)
        VGAppearanceMigration.double(legacy, "bubbleOutgoingRadius", to: VGAppearanceSettings.bubbleOutgoingRadius, range: 0.0 ... 16.0)
        VGAppearanceMigration.double(legacy, "bubblePadding", to: VGAppearanceSettings.bubblePadding, range: 0.0 ... 24.0)
        VGAppearanceMigration.double(legacy, "bubbleWidthPercent", to: VGAppearanceSettings.bubbleWidth, range: 40.0 ... 100.0)
        VGAppearanceMigration.double(legacy, "bubbleBackgroundOpacity", to: VGAppearanceSettings.bubbleBackgroundOpacity, range: 0.0 ... 100.0)
        VGAppearanceMigration.double(legacy, "bubbleOutlineOpacity", to: VGAppearanceSettings.bubbleOutlineOpacity, range: 0.0 ... 100.0)
        VGAppearanceMigration.bool(legacy, "bubbleHasTails", to: VGAppearanceSettings.bubbleHideTails, inverted: true)
    }

    private static func moveCheckmarks(_ legacy: VGLegacyDefaults) {
        if legacy.bool("GG.checkmark.useCustomReadColor") == true, let color = VGAppearanceMigration.rgbaColor(legacy, "GG.checkmark.readColor") {
            VGAppearanceSettings.readCheckColor.set(color)
        }
        if legacy.bool("GG.checkmark.useCustomUnreadColor") == true, let color = VGAppearanceMigration.rgbaColor(legacy, "GG.checkmark.unreadColor") {
            VGAppearanceSettings.unreadCheckColor.set(color)
        }
        VGAppearanceMigration.bool(legacy, "GG.checkmark.useReadColorForUnread", to: VGAppearanceSettings.unreadCheckSameAsRead)
        VGAppearanceMigration.bool(legacy, "GG.checkmark.applyInChatList", to: VGAppearanceSettings.checkColorsInChatList)
        for key in ["GG.checkmark.useCustomReadColor", "GG.checkmark.readColor", "GG.checkmark.useCustomUnreadColor", "GG.checkmark.unreadColor"] {
            legacy.removeLegacyKey(key)
        }
    }

    private static func moveMessages(_ legacy: VGLegacyDefaults) {
        VGAppearanceMigration.bool(legacy, "FontCustomization.showExactLastSeen", to: VGAppearanceSettings.exactLastSeen)
        // Hidden formatting and hidden reactions are one choice each since 2026-10-27.
        if let value = VGHiddenFormatting.merged(inIncoming: legacy.bool("FontCustomization.hideIncomingTextFormatting"), inOutgoing: legacy.bool("FontCustomization.hideOutgoingTextFormatting")) {
            VGAppearanceSettings.hideFormatting.set(value.rawValue)
        }
        legacy.removeLegacyKey("FontCustomization.hideIncomingTextFormatting")
        legacy.removeLegacyKey("FontCustomization.hideOutgoingTextFormatting")
        VGAppearanceMigration.bool(legacy, "FontCustomization.hideChannelComments", to: VGAppearanceSettings.hideChannelComments)
        VGAppearanceMigration.bool(legacy, "FontCustomization.hideChannelViewCounts", to: VGAppearanceSettings.hideViewCounts)
        VGAppearanceMigration.bool(legacy, "FontCustomization.hideMessageTimestamps", to: VGAppearanceSettings.hideTime)
        VGAppearanceMigration.bool(legacy, "FontCustomization.hideEditedStatus", to: VGAppearanceSettings.hideEdited)
        VGAppearanceMigration.bool(legacy, "FontCustomization.chatAvatarOnlineIndicator", to: VGAppearanceSettings.authorOnlineIndicator)
        if let mode = legacy.string("GG.fontCustomization.tripleTapDeleteMode") {
            switch mode {
            case "local":
                VGAppearanceSettings.tripleTapDelete.set(VGTripleTapDelete.local.rawValue)
            case "everyone":
                VGAppearanceSettings.tripleTapDelete.set(VGTripleTapDelete.everyone.rawValue)
            default:
                break
            }
            legacy.removeLegacyKey("GG.fontCustomization.tripleTapDeleteMode")
        }
        VGAppearanceMigration.bool(legacy, "FontCustomization.showChatTopBarBackButton", to: VGAppearanceSettings.hideBackButton, inverted: true)
        VGAppearanceMigration.bool(legacy, "FontCustomization.showChatTopBarTitlePanel", to: VGAppearanceSettings.hideTitlePanel, inverted: true)
        VGAppearanceMigration.bool(legacy, "FontCustomization.showChatTopBarAvatar", to: VGAppearanceSettings.hideAvatar, inverted: true)
        VGAppearanceMigration.bool(legacy, "FontCustomization.showChatTopBarPinnedMessages", to: VGAppearanceSettings.hidePinnedMessages, inverted: true)
        VGAppearanceMigration.bool(legacy, "disableBlurOnMessageSelection", to: VGAppearanceSettings.noSelectionBlur)
        VGAppearanceMigration.bool(legacy, "wideChannelPosts", to: VGAppearanceSettings.wideChannelPosts)
        VGAppearanceMigration.bool(legacy, "secondsInMessages", to: VGAppearanceSettings.secondsInTime)
        // The old Swiftgram key meant both places; it is older, so the specific keys win.
        let hideEverywhere: Bool? = legacy.bool("hideReactions") == true ? true : nil
        if let value = VGHiddenReactions.merged(inChats: legacy.bool("hideReactionsInChats") ?? hideEverywhere, inChannels: legacy.bool("hideReactionsInChannels") ?? hideEverywhere) {
            VGAppearanceSettings.hideReactions.set(value.rawValue)
        }
        for key in ["hideReactions", "hideReactionsInChats", "hideReactionsInChannels"] {
            legacy.removeLegacyKey(key)
        }
        VGAppearanceMigration.double(legacy, "stickerSize", to: VGAppearanceSettings.stickerSize, range: 50.0 ... 100.0)
        VGAppearanceMigration.bool(legacy, "stickerTimestamp", to: VGAppearanceSettings.stickerHideTime, inverted: true)
    }

    private static func moveTheme(_ legacy: VGLegacyDefaults) {
        VGAppearanceMigration.bool(legacy, "GG.fontCustomization.amoledTrueBlack", to: VGAppearanceSettings.amoled)
        VGAppearanceMigration.bool(legacy, "GG.fontCustomization.amoledKeyboard", to: VGAppearanceSettings.amoledKeyboard)
        VGAppearanceMigration.bool(legacy, "GG.fontCustomization.hideCellSeparators", to: VGAppearanceSettings.hideSeparators)
        VGAppearanceMigration.double(legacy, "accountColorsSaturation", to: VGAppearanceSettings.nameColorSaturation, range: 0.0 ... 100.0)
        VGAppearanceMigration.bool(legacy, "GG.fontCustomization.snowflakes", to: VGAppearanceSettings.snow)
        VGAppearanceMigration.double(legacy, "GG.fontCustomization.snowflakesIntensity", to: VGAppearanceSettings.snowIntensity, range: 10.0 ... 100.0)
        VGAppearanceMigration.bool(legacy, "GG.fontCustomization.snowflakesInChat", to: VGAppearanceSettings.snowHideInChats, inverted: true)
        // Swiftgram's New Year effect needed its server to switch on; its style is kept.
        if let style = legacy.string("nyStyle") {
            if style == "lightning" {
                VGAppearanceSettings.snowStyle.set(VGSnowStyle.lightning.rawValue)
            }
            legacy.removeLegacyKey("nyStyle")
        }
    }

    /// The old switches are not carried over (the blur was on by default, the gradient never
    /// painted): only the values, into the one group «Затемнение краёв» — the blur's first.
    private static func moveEdges(_ legacy: VGLegacyDefaults) {
        var old = VGEdgeMerge.Old()
        old.blurColor = VGAppearanceMigration.legacyColor(legacy, "chatBlurColor", autoKey: "chatBlurAutoColor")
        old.blurSize = legacy.double("chatBlurSize")
        old.blurIntensity = legacy.double("chatBlurIntensity")
        old.gradientColor = VGAppearanceMigration.legacyColor(legacy, "chatListGradientColor", autoKey: "chatListGradientAutoColor")
        old.gradientSize = legacy.double("chatListGradientSize")
        old.gradientIntensity = legacy.double("chatListGradientIntensity")
        old.gradientHideInChatList = legacy.bool("chatListGradientInChatList").map { !$0 }
        if let merge = VGEdgeMerge.merged(old) {
            VGAppearanceMigration.apply(merge)
        }
        for key in ["displayBlurInChats", "chatBlurAutoColor", "chatBlurColor", "chatBlurSize", "chatBlurIntensity", "chatListGradientEnabled", "chatListGradientAutoColor", "chatListGradientColor", "chatListGradientSize", "chatListGradientIntensity", "chatListGradientInChatList"] {
            legacy.removeLegacyKey(key)
        }
    }

    /// An old color is used only when its «automatic» switch was off.
    private static func legacyColor(_ legacy: VGLegacyDefaults, _ key: String, autoKey: String) -> String? {
        guard legacy.bool(autoKey) == false, let value = legacy.string(key), let rgb = vgAppearanceParseColor(value) else {
            return nil
        }
        return vgAppearanceColorString(rgb)
    }

    private static func moveBackgrounds(_ legacy: VGLegacyDefaults) {
        VGAppearanceMigration.double(legacy, "gifWallpaperOpacity", to: VGAppearanceSettings.chatBackgroundOpacity, range: 5.0 ... 100.0)
        VGAppearanceMigration.double(legacy, "profileGifOpacity", to: VGAppearanceSettings.profileBackgroundOpacity, range: 5.0 ... 100.0)
        // Old files are converted in the background; the background switches on when ready.
        if legacy.bool("gifWallpaperEnabled") == true, let path = legacy.string("gifWallpaperPath"), let url = VGAppearanceMigration.legacyFile(path) {
            VGAnimatedBackgrounds.importFile(at: url, kind: .chat, completion: { _ in })
        }
        if legacy.bool("profileGifEnabled") == true, let path = legacy.string("profileGifPath"), let url = VGAppearanceMigration.legacyFile(path) {
            VGAnimatedBackgrounds.importFile(at: url, kind: .profile, completion: { _ in })
        }
        for key in ["gifWallpaperEnabled", "gifWallpaperPath", "profileGifEnabled", "profileGifPath"] {
            legacy.removeLegacyKey(key)
        }
    }

    private static func moveProfile(_ legacy: VGLegacyDefaults) {
        VGAppearanceMigration.bool(legacy, "showProfileId", to: VGAppearanceSettings.profileShowId)
        VGAppearanceMigration.bool(legacy, "showDC", to: VGAppearanceSettings.profileShowDataCenter)
        VGAppearanceMigration.bool(legacy, "showCreationDate", to: VGAppearanceSettings.profileShowDates)
        VGAppearanceMigration.bool(legacy, "GG.fontCustomization.hideProfileDescription", to: VGAppearanceSettings.profileHideDescription)
        VGAppearanceMigration.bool(legacy, "GG.fontCustomization.showPeerInfoShareButton", to: VGAppearanceSettings.profileHideShareButton, inverted: true)
        VGAppearanceMigration.bool(legacy, "GG.fontCustomization.hideStarRatingBadge", to: VGAppearanceSettings.profileHideStarRating)
    }
}
