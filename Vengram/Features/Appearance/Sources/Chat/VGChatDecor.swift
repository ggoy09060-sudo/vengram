import Foundation
import UIKit
import AsyncDisplayKit
import Display
import SwiftSignalKit
import TelegramCore
import TelegramPresentationData
import AccountContext
import VGCore
import VGHooks
import VGAppearanceSettings

/// Decorations of the chat screen, as feature overlays (VGChatScreenHooks.overlays) instead of edits
/// in ChatControllerNode: the animated background and the snowfall above the wallpaper, the blur and
/// gradient bands at the screen edges above the messages. Each overlay follows its settings with one
/// signal, created once per chat screen; nothing here takes part in theme rebuilds.
enum VGChatDecor {
    static func register() {
        VGChatScreenHooks.overlays.register({ screen in
            if screen.isPreview {
                return []
            }
            return [VGChatBackgroundOverlay(), VGChatEdgesOverlay(context: screen.context)]
        }, order: 100)

        VGLifecycleHooks.applicationDidBecomeActive.register({
            VGLoopingVideoView.resumeAll()
        }, order: 100)
    }
}

// MARK: - Settings as values

struct VGBackgroundDecorSettings: Equatable {
    var background: Bool
    var backgroundOpacity: Double
    var backgroundVersion: Int
    var snow: Bool
    var snowInChats: Bool
    var snowStyle: VGSnowStyle
    var snowIntensity: Double

    /// `double` reads the sliders (the stored value, or the menu preview's draft).
    static func current(double: (VGSetting<Double>) -> Double = { $0.value }) -> VGBackgroundDecorSettings {
        return VGBackgroundDecorSettings(
            background: VGAppearanceSettings.chatBackground.value,
            backgroundOpacity: vgClampPercent(double(VGAppearanceSettings.chatBackgroundOpacity)),
            backgroundVersion: VGAppearanceSettings.chatBackgroundVersion.value,
            snow: VGAppearanceSettings.snow.value,
            snowInChats: !VGAppearanceSettings.snowHideInChats.value,
            snowStyle: VGSnowStyle(rawValue: VGAppearanceSettings.snowStyle.value) ?? .snow,
            snowIntensity: vgClampPercent(double(VGAppearanceSettings.snowIntensity))
        )
    }

    /// Distinct values only, re-read on every settings revision (a struct compare, no disk).
    static var signal: Signal<VGBackgroundDecorSettings, NoError> {
        return VGSettingsStore.shared.revision
        |> map { _ -> VGBackgroundDecorSettings in
            return VGBackgroundDecorSettings.current()
        }
        |> distinctUntilChanged
    }
}

/// «Затемнение краёв»: one kind of band (blur or gradient) with one color, height and strength.
struct VGEdgeDecorSettings: Equatable {
    var style: VGEdgeStyle
    var rgb: UInt32?
    var size: Double
    var intensity: Double
    var hideInChatList: Bool

    var isEmpty: Bool {
        return self.style == .off
    }

    /// The chat list shows the gradient only (the blur is drawn in chats).
    var showsInChatList: Bool {
        return self.style == .gradient && !self.hideInChatList
    }

    /// `double` reads the sliders (the stored value, or the menu preview's draft).
    static func current(double: (VGSetting<Double>) -> Double = { $0.value }) -> VGEdgeDecorSettings {
        return VGEdgeDecorSettings(
            style: VGEdgeStyle(rawValue: VGAppearanceSettings.edgeStyle.value) ?? .off,
            rgb: vgAppearanceParseColor(VGAppearanceSettings.edgeColor.value),
            size: min(VGEdgeStyle.sizeRange.upperBound, max(VGEdgeStyle.sizeRange.lowerBound, double(VGAppearanceSettings.edgeSize))),
            intensity: vgClampPercent(double(VGAppearanceSettings.edgeIntensity)),
            hideInChatList: VGAppearanceSettings.edgeHideInChatList.value
        )
    }

    static var signal: Signal<VGEdgeDecorSettings, NoError> {
        return VGSettingsStore.shared.revision
        |> map { _ -> VGEdgeDecorSettings in
            return VGEdgeDecorSettings.current()
        }
        |> distinctUntilChanged
    }

    /// The band for one edge, with the theme's color where the user chose «automatic»: in the
    /// `blur` or the `gradient` slot, by the style.
    func bands(autoColor: UIColor) -> (blur: VGEdgeBandView.Band?, gradient: VGEdgeBandView.Band?) {
        let band = VGEdgeBandView.Band(color: self.rgb.flatMap { UIColor(rgb: $0) } ?? autoColor, size: CGFloat(self.size), intensity: CGFloat(self.intensity))
        switch self.style {
        case .off:
            return (nil, nil)
        case .blur:
            return (band, nil)
        case .gradient:
            return (nil, band)
        }
    }
}

/// 0…100 % → 0…1.
func vgClampPercent(_ value: Double) -> Double {
    return min(1.0, max(0.0, value / 100.0))
}

// MARK: - Above the wallpaper: animated background and snow

final class VGChatBackgroundOverlay: VGChatOverlay {
    let node: ASDisplayNode
    let placement: VGChatOverlayPlacement = .aboveWallpaper

    private var videoView: VGLoopingVideoView?
    private var snowView: VGSnowView?
    private var settings: VGBackgroundDecorSettings?
    private var reducesMotion = false
    private var bounds = CGRect()
    private var disposable: Disposable?

    init() {
        self.node = ASDisplayNode()
        self.node.isUserInteractionEnabled = false

        self.disposable = (combineLatest(VGBackgroundDecorSettings.signal, VGSystemState.reducesMotion)
        |> deliverOnMainQueue).start(next: { [weak self] settings, reducesMotion in
            guard let self else {
                return
            }
            self.settings = settings
            self.reducesMotion = reducesMotion
            self.apply()
        })
    }

    deinit {
        self.disposable?.dispose()
    }

    func updateLayout(bounds: CGRect, insets: UIEdgeInsets, transition: ContainedViewLayoutTransition) {
        self.bounds = bounds
        self.videoView?.frame = bounds
        self.snowView?.frame = bounds
    }

    private func apply() {
        guard let settings = self.settings else {
            return
        }
        if settings.background, let url = VGAnimatedBackgrounds.fileURL(.chat) {
            let videoView: VGLoopingVideoView
            if let current = self.videoView {
                videoView = current
            } else {
                videoView = VGLoopingVideoView(frame: self.bounds)
                self.node.view.insertSubview(videoView, at: 0)
                self.videoView = videoView
            }
            videoView.alpha = CGFloat(settings.backgroundOpacity)
            videoView.setVideo(url: url, version: settings.backgroundVersion)
        } else if let videoView = self.videoView {
            self.videoView = nil
            videoView.setVideo(url: nil, version: 0)
            videoView.removeFromSuperview()
        }

        if settings.snow && settings.snowInChats {
            let snowView: VGSnowView
            if let current = self.snowView {
                snowView = current
            } else {
                snowView = VGSnowView(frame: self.bounds, kind: .background)
                self.node.view.addSubview(snowView)
                self.snowView = snowView
            }
            snowView.update(style: settings.snowStyle, intensity: settings.snowIntensity, isPaused: self.reducesMotion)
        } else if let snowView = self.snowView {
            self.snowView = nil
            snowView.removeFromSuperview()
        }
    }
}

// MARK: - Above the messages: blur and gradient at the edges

final class VGChatEdgesOverlay: VGChatOverlay {
    let node: ASDisplayNode
    let placement: VGChatOverlayPlacement = .aboveHistory

    private let topView = VGEdgeBandView(edge: .top)
    private let bottomView = VGEdgeBandView(edge: .bottom)
    private var settings: VGEdgeDecorSettings?
    private var theme: PresentationTheme?
    private var layout: (bounds: CGRect, insets: UIEdgeInsets)?
    private var disposable: Disposable?

    init(context: AccountContext) {
        self.node = ASDisplayNode()
        self.node.isUserInteractionEnabled = false
        self.node.view.addSubview(self.topView)
        self.node.view.addSubview(self.bottomView)

        self.disposable = (combineLatest(VGEdgeDecorSettings.signal, context.sharedContext.presentationData)
        |> deliverOnMainQueue).start(next: { [weak self] settings, presentationData in
            guard let self else {
                return
            }
            self.settings = settings
            self.theme = presentationData.theme
            self.apply()
        })
    }

    deinit {
        self.disposable?.dispose()
    }

    func updateLayout(bounds: CGRect, insets: UIEdgeInsets, transition: ContainedViewLayoutTransition) {
        self.layout = (bounds, insets)
        self.apply()
    }

    private func apply() {
        guard let settings = self.settings, let theme = self.theme, let layout = self.layout else {
            return
        }
        self.node.isHidden = settings.isEmpty
        if settings.isEmpty {
            return
        }
        let width = layout.bounds.width
        let topBands = settings.bands(autoColor: theme.rootController.navigationBar.opaqueBackgroundColor)
        self.topView.update(width: width, inset: layout.insets.top, blur: topBands.blur, gradient: topBands.gradient)
        self.topView.frame = CGRect(x: 0.0, y: 0.0, width: width, height: self.topView.bandHeight(inset: layout.insets.top, blur: topBands.blur, gradient: topBands.gradient))

        // The overlay's bottom inset includes the input panels (VGChatScreenHooks.overlays).
        let bottomInset = layout.insets.bottom
        let bottomBands = settings.bands(autoColor: theme.chat.inputPanel.panelBackgroundColor.withAlphaComponent(1.0))
        self.bottomView.update(width: width, inset: bottomInset, blur: bottomBands.blur, gradient: bottomBands.gradient)
        let bottomHeight = self.bottomView.bandHeight(inset: bottomInset, blur: bottomBands.blur, gradient: bottomBands.gradient)
        self.bottomView.frame = CGRect(x: 0.0, y: layout.bounds.height - bottomHeight, width: width, height: bottomHeight)
    }
}

extension VGEdgeBandView {
    func bandHeight(inset: CGFloat, blur: Band?, gradient: Band?) -> CGFloat {
        return max(1.0, inset + max(blur?.size ?? 0.0, gradient?.size ?? 0.0))
    }
}
