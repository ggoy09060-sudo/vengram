import Foundation
import Darwin
import os
import SwiftSignalKit
import VGCore

/// Bubble geometry and paint of the bubble editor (nil in the snapshot while the editor is off).
public struct VGBubbleAppearance: Equatable {
    public var incomingRadius: Double
    public var outgoingRadius: Double
    public var padding: Double
    /// 0.4…1, share of the upstream maximum width.
    public var widthFraction: Double
    /// 0…1.
    public var backgroundAlpha: Double
    /// 0…1.
    public var outlineAlpha: Double
    /// pt, 0.5…3.
    public var outlineWidth: Double
    /// nil = the message's text color.
    public var outlineRGB: UInt32?
    /// Liquid-glass bubbles: the bubble's body is a real glass view (`ChatMessageBackground`, 2026-11-09;
    /// OWN1108 drew a translucent fill over a copy of the wallpaper instead).
    public var isGlass: Bool
    /// 0…1: how transparent glass bubbles are (`bubbleGlassTransparency`).
    public var glassTransparency: Double

    /// Whether bubbles get an outline image even on a plain-color background (upstream draws the
    /// outline only over a wallpaper): the editor's outline. Glass has an edge of its own.
    public var drawsOutline: Bool {
        return self.outlineAlpha > 0.0
    }
}

/// Liquid Glass of the bars, buttons and fields (OWN1108). The default is Telegram's look.
public struct VGGlassAppearance: Equatable {
    /// The chosen kind is Telegram's own glass (only meaningful on iOS 26+, where the system's exists).
    /// The app's glass views use the kind of the launch (`VGGlassRuntime`); previews use this one.
    public var usesTelegramGlass = false
    public var followsSystem = true
    /// 0…1; 0.5 = Telegram's own tint, 0 — nearly opaque, 1 — clear.
    public var transparency: Double = 0.5
    // Below: 2026-11-09, read only while `followsSystem` is off (the snapshot keeps the defaults otherwise).
    /// The clear material instead of the regular one.
    public var isClear = false
    /// The glass's own colour; nil = none.
    public var tintRGB: UInt32?
    /// 0…1: how strongly `tintRGB` tints.
    public var tintIntensity: Double = 0.35
    /// 0…1 of each glass view's own rounding; 1 = Telegram's.
    public var cornerFactor: Double = 1.0
    /// pt; 0 = the system's own blur. The system's glass only.
    public var blurRadius: Double = 0.0
    /// The glass answers a press.
    public var isInteractive = true

    public init() {
    }

    /// The tint of the glass is changed (else every glass view keeps Telegram's own).
    public var adjustsTint: Bool {
        if self.followsSystem {
            return false
        }
        return abs(self.transparency - 0.5) > 0.001 || self.isClear || (self.tintRGB != nil && self.tintIntensity > 0.001)
    }

    /// The glass is drawn with rounding of its own.
    public var adjustsShape: Bool {
        return !self.followsSystem && self.cornerFactor < 0.999
    }
}

/// Everything about Vengram's appearance that changes the theme or the layout of messages and
/// chrome, as one immutable value. Built once per settings change; the hot paths (cells, layout) read
/// `VGAppearanceSnapshot.current` — one lock-protected load, no disk, no JSON.
///
/// Decorations that do not need a relayout (animated backgrounds, snow, screen-edge blur) are not
/// part of it: they follow their own settings' signals, so they never rebuild the theme.
public struct VGAppearanceSnapshot: Equatable {
    // Theme
    public var amoled = false
    public var amoledKeyboard = false
    public var hideSeparators = false
    /// 0…1; 1 = the server's colors.
    public var nameColorSaturation: Double = 1.0
    public var readCheckRGB: UInt32?
    public var unreadCheckRGB: UInt32?
    public var checkColorsInChatList = false
    public var bubbles: VGBubbleAppearance?
    public var hideTails = false
    public var glass = VGGlassAppearance()

    // Messages
    public var wideChannelPosts = false
    public var secondsInTime = false
    public var hideReactionsInChats = false
    public var hideReactionsInChannels = false
    public var hideEdited = false
    public var hideTime = false
    public var hideIncomingFormatting = false
    public var hideOutgoingFormatting = false
    public var hideChannelComments = false
    public var hideViewCounts = false
    public var colorSwatches = false
    public var authorOnlineIndicator = false
    public var exactLastSeen = false
    public var tripleTapDelete: VGTripleTapDelete = .off
    public var noSelectionBlur = false
    /// 0.5…2.
    public var stickerScale: Double = 1.0
    public var stickerHideTime = false

    // Chat top bar
    public var hideBackButton = false
    public var hideTitlePanel = false
    public var hideAvatar = false
    public var hidePinnedMessages = false

    public init() {
    }

    /// All upstream: the theme transformer returns the PresentationData untouched.
    public var isDefault: Bool {
        return self == VGAppearanceSnapshot()
    }

    /// The parts that change the theme's colors or images (the rest only needs a relayout).
    public var changesThemeColors: Bool {
        if self.amoled || self.amoledKeyboard || self.hideSeparators {
            return true
        }
        if self.readCheckRGB != nil || self.unreadCheckRGB != nil {
            return true
        }
        if self.bubbles != nil {
            return true
        }
        return false
    }

    /// The current snapshot. Any thread; the hot path. Inside `withPreview` on the main thread —
    /// the preview's snapshot.
    public static var current: VGAppearanceSnapshot {
        if pthread_main_np() != 0, let preview = VGAppearanceSnapshotStore.mainThreadPreview {
            return preview
        }
        return VGAppearanceSnapshotStore.shared.current()
    }

    /// Runs `body` with `current` answering `snapshot` on the main thread only (other threads keep
    /// the real one): the menu's live preview lays its bubbles out with the values a slider is
    /// being dragged to, while the settings are written only on release. Main thread, synchronous.
    public static func withPreview(_ snapshot: VGAppearanceSnapshot, _ body: () -> Void) {
        assert(pthread_main_np() != 0)
        let previous = VGAppearanceSnapshotStore.mainThreadPreview
        VGAppearanceSnapshotStore.mainThreadPreview = snapshot
        body()
        VGAppearanceSnapshotStore.mainThreadPreview = previous
    }

    /// The snapshot as the settings would make it with these slider values (setting key → value):
    /// what a live preview shows while a slider is dragged.
    public static func make(overriding values: [String: Double]) -> VGAppearanceSnapshot {
        if values.isEmpty {
            return VGAppearanceSnapshot.current
        }
        return VGAppearanceSnapshot.make(double: { setting in
            return values[setting.key] ?? setting.value
        })
    }

    /// The current snapshot first, then every distinct one. Delivered on the writer's thread.
    public static var signal: Signal<VGAppearanceSnapshot, NoError> {
        return VGAppearanceSnapshotStore.shared.signal()
    }

    /// `double` reads the sliders (the stored value, or a preview's draft).
    static func make(double: (VGSetting<Double>) -> Double = { $0.value }) -> VGAppearanceSnapshot {
        var result = VGAppearanceSnapshot()

        result.amoled = VGAppearanceSettings.amoled.value
        result.amoledKeyboard = VGAppearanceSettings.amoledKeyboard.value
        result.hideSeparators = VGAppearanceSettings.hideSeparators.value
        result.nameColorSaturation = vgClamp(double(VGAppearanceSettings.nameColorSaturation) / 100.0, 0.0, 1.0)

        let readRGB = vgAppearanceParseColor(VGAppearanceSettings.readCheckColor.value)
        result.readCheckRGB = readRGB
        if VGAppearanceSettings.unreadCheckSameAsRead.value, let readRGB {
            result.unreadCheckRGB = readRGB
        } else {
            result.unreadCheckRGB = vgAppearanceParseColor(VGAppearanceSettings.unreadCheckColor.value)
        }
        result.checkColorsInChatList = readRGB != nil && VGAppearanceSettings.checkColorsInChatList.value

        if VGAppearanceSettings.bubbleEditor.value {
            result.bubbles = VGBubbleAppearance(
                incomingRadius: vgClamp(double(VGAppearanceSettings.bubbleIncomingRadius), 0.0, 16.0),
                outgoingRadius: vgClamp(double(VGAppearanceSettings.bubbleOutgoingRadius), 0.0, 16.0),
                padding: vgClamp(double(VGAppearanceSettings.bubblePadding), 0.0, 24.0),
                widthFraction: vgClamp(double(VGAppearanceSettings.bubbleWidth) / 100.0, 0.4, 1.0),
                backgroundAlpha: vgClamp(double(VGAppearanceSettings.bubbleBackgroundOpacity) / 100.0, 0.0, 1.0),
                outlineAlpha: vgClamp(double(VGAppearanceSettings.bubbleOutlineOpacity) / 100.0, 0.0, 1.0),
                outlineWidth: vgClamp(double(VGAppearanceSettings.bubbleOutlineWidth), 0.5, 3.0),
                outlineRGB: vgAppearanceParseColor(VGAppearanceSettings.bubbleOutlineColor.value),
                isGlass: VGBubbleStyle(rawValue: VGAppearanceSettings.bubbleStyle.value) == .glass,
                glassTransparency: vgClamp(double(VGAppearanceSettings.bubbleGlassTransparency) / 100.0, 0.0, 1.0)
            )
        }
        result.hideTails = VGAppearanceSettings.bubbleHideTails.value

        result.glass.usesTelegramGlass = VGGlassRuntime.systemGlassIsAvailable && VGGlassKind(rawValue: VGAppearanceSettings.glassKind.value) == .telegram
        result.glass.followsSystem = VGAppearanceSettings.glassFollowSystem.value
        if !result.glass.followsSystem {
            // While the glass follows the system its settings are hidden and mean nothing.
            result.glass.transparency = vgClamp(double(VGAppearanceSettings.glassTransparency) / 100.0, 0.0, 1.0)
            result.glass.isClear = VGGlassStyle(rawValue: VGAppearanceSettings.glassStyle.value) == .clear
            result.glass.tintRGB = vgAppearanceParseColor(VGAppearanceSettings.glassTintColor.value)
            result.glass.tintIntensity = vgClamp(double(VGAppearanceSettings.glassTintIntensity) / 100.0, 0.0, 1.0)
            result.glass.cornerFactor = vgClamp(double(VGAppearanceSettings.glassCornerRadius) / 100.0, 0.0, 1.0)
            result.glass.blurRadius = vgClamp(double(VGAppearanceSettings.glassBlur), 0.0, 20.0)
            result.glass.isInteractive = VGAppearanceSettings.glassInteractive.value
        }

        result.wideChannelPosts = VGAppearanceSettings.wideChannelPosts.value
        result.secondsInTime = VGAppearanceSettings.secondsInTime.value
        let hiddenReactions = VGHiddenReactions(rawValue: VGAppearanceSettings.hideReactions.value) ?? .off
        result.hideReactionsInChats = hiddenReactions.inChats
        result.hideReactionsInChannels = hiddenReactions.inChannels
        result.hideEdited = VGAppearanceSettings.hideEdited.value
        result.hideTime = VGAppearanceSettings.hideTime.value
        let hiddenFormatting = VGHiddenFormatting(rawValue: VGAppearanceSettings.hideFormatting.value) ?? .off
        result.hideIncomingFormatting = hiddenFormatting.inIncoming
        result.hideOutgoingFormatting = hiddenFormatting.inOutgoing
        result.hideChannelComments = VGAppearanceSettings.hideChannelComments.value
        result.hideViewCounts = VGAppearanceSettings.hideViewCounts.value
        result.colorSwatches = VGAppearanceSettings.colorSwatches.value
        result.authorOnlineIndicator = VGAppearanceSettings.authorOnlineIndicator.value
        result.exactLastSeen = VGAppearanceSettings.exactLastSeen.value
        result.tripleTapDelete = VGTripleTapDelete(rawValue: VGAppearanceSettings.tripleTapDelete.value) ?? .off
        result.noSelectionBlur = VGAppearanceSettings.noSelectionBlur.value
        result.stickerScale = vgClamp(double(VGAppearanceSettings.stickerSize) / 100.0, 0.5, 2.0)
        result.stickerHideTime = VGAppearanceSettings.stickerHideTime.value

        result.hideBackButton = VGAppearanceSettings.hideBackButton.value
        result.hideTitlePanel = VGAppearanceSettings.hideTitlePanel.value
        result.hideAvatar = VGAppearanceSettings.hideAvatar.value
        result.hidePinnedMessages = VGAppearanceSettings.hidePinnedMessages.value

        return result
    }
}

@inline(__always)
func vgClamp(_ value: Double, _ lower: Double, _ upper: Double) -> Double {
    if value.isNaN {
        return lower
    }
    return min(upper, max(lower, value))
}

/// Holds the snapshot. Rebuilt from `VGSettingsStore.shared.revision`, which moves on every write
/// (one rebuild ≈ 60 lock-protected copies, i.e. microseconds, only on writes); subscribers see only
/// distinct snapshots, so a write to an unrelated setting changes nothing downstream.
final class VGAppearanceSnapshotStore {
    static let shared = VGAppearanceSnapshotStore()

    /// The menu preview's snapshot (`VGAppearanceSnapshot.withPreview`). Written and read on the
    /// main thread only (`current` checks the thread first), so other threads never see it.
    static var mainThreadPreview: VGAppearanceSnapshot?

    private let lock: UnsafeMutablePointer<os_unfair_lock>
    private var value: VGAppearanceSnapshot?
    private var isObserving = false
    private let promise = ValuePromise<VGAppearanceSnapshot>(ignoreRepeated: true)
    private var disposable: Disposable?

    private init() {
        self.lock = UnsafeMutablePointer<os_unfair_lock>.allocate(capacity: 1)
        self.lock.initialize(to: os_unfair_lock())
    }

    func current() -> VGAppearanceSnapshot {
        os_unfair_lock_lock(self.lock)
        if let value = self.value {
            os_unfair_lock_unlock(self.lock)
            return value
        }
        let startObserving = !self.isObserving
        self.isObserving = true
        os_unfair_lock_unlock(self.lock)

        if startObserving {
            self.startObserving()
        }
        return self.storeIfNeeded(VGAppearanceSnapshot.make())
    }

    func signal() -> Signal<VGAppearanceSnapshot, NoError> {
        let _ = self.current()
        return self.promise.get()
    }

    private func startObserving() {
        // The revision signal delivers its current value synchronously: done outside the lock.
        let disposable = (VGSettingsStore.shared.revision
        |> distinctUntilChanged).start(next: { [weak self] _ in
            guard let self else {
                return
            }
            let updated = VGAppearanceSnapshot.make()
            os_unfair_lock_lock(self.lock)
            let changed = self.value != updated
            self.value = updated
            os_unfair_lock_unlock(self.lock)
            if changed {
                self.promise.set(updated)
            }
        })
        os_unfair_lock_lock(self.lock)
        self.disposable = disposable
        os_unfair_lock_unlock(self.lock)
    }

    private func storeIfNeeded(_ snapshot: VGAppearanceSnapshot) -> VGAppearanceSnapshot {
        os_unfair_lock_lock(self.lock)
        if let value = self.value {
            os_unfair_lock_unlock(self.lock)
            return value
        }
        self.value = snapshot
        os_unfair_lock_unlock(self.lock)
        self.promise.set(snapshot)
        return snapshot
    }
}
