import Foundation
import UIKit
import ObjectiveC
import AsyncDisplayKit
import Display
import SwiftSignalKit
import TelegramPresentationData
import AccountContext
import ChatListHeaderComponent
import VGCore
import VGHooks
import VGAppearanceSettings

/// The chat list's header and footer decorations: the header gradient and snowfall (the old
/// «Градиент хедера/футера» never painted anything — its six settings were read by nobody), the
/// footer gradient. Attached once to the navigation bar view / the container node and kept in sync
/// by one subscription each; the layout hooks only move them.
enum VGChatListDecor {
    private static let themePromise = Promise<PresentationTheme>()
    private static var isTrackingTheme = false

    static func register() {
        VGChatListChromeHooks.containerDidLayout.register({ layout in
            VGChatListDecor.trackTheme(layout.context)
            VGChatListFooterDecor.update(node: layout.node, layout: layout.layout, contentView: layout.contentView)
        }, order: 100)

        VGChatListChromeHooks.navigationBarDidLayout.register({ layout in
            guard let barView = layout.view as? ChatListNavigationBar.View else {
                return
            }
            VGChatListHeaderDecor.update(barView: barView, size: layout.size)
        }, order: 100)
    }

    /// The app's theme, for the «automatic» colors (the same for every account).
    static var theme: Signal<PresentationTheme, NoError> {
        return VGChatListDecor.themePromise.get()
    }

    private static func trackTheme(_ context: AccountContext) {
        if VGChatListDecor.isTrackingTheme {
            return
        }
        VGChatListDecor.isTrackingTheme = true
        VGChatListDecor.themePromise.set(context.sharedContext.presentationData
        |> map { presentationData -> PresentationTheme in
            return presentationData.theme
        })
    }
}

private final class VGChatListHeaderDecor {
    private static var key: UInt8 = 0

    private weak var barView: ChatListNavigationBar.View?
    private let bandView = VGEdgeBandView(edge: .top)
    private let snowView = VGSnowView(frame: CGRect(), kind: .header)
    private var size = CGSize()
    private var state: (VGEdgeDecorSettings, VGBackgroundDecorSettings, Bool, PresentationTheme)?
    private var disposable: Disposable?

    private init(barView: ChatListNavigationBar.View) {
        self.barView = barView
        self.bandView.isHidden = true
        self.snowView.isHidden = true

        self.disposable = (combineLatest(VGEdgeDecorSettings.signal, VGBackgroundDecorSettings.signal, VGSystemState.reducesMotion, VGChatListDecor.theme)
        |> deliverOnMainQueue).start(next: { [weak self] edges, background, reducesMotion, theme in
            guard let self else {
                return
            }
            self.state = (edges, background, reducesMotion, theme)
            self.apply()
        })
    }

    deinit {
        self.disposable?.dispose()
    }

    static func update(barView: ChatListNavigationBar.View, size: CGSize) {
        let decor: VGChatListHeaderDecor
        if let current = objc_getAssociatedObject(barView, &VGChatListHeaderDecor.key) as? VGChatListHeaderDecor {
            decor = current
        } else {
            decor = VGChatListHeaderDecor(barView: barView)
            objc_setAssociatedObject(barView, &VGChatListHeaderDecor.key, decor, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        }
        decor.size = size
        decor.apply()
    }

    private func apply() {
        guard let barView = self.barView, let (edges, background, reducesMotion, theme) = self.state, self.size.width > 0.0 else {
            return
        }
        // Behind the search field and the header content, above the bar's own fade.
        let edgeView = barView.edgeEffectBackgroundView
        for view in [self.bandView, self.snowView] where view.superview !== barView {
            if edgeView.superview === barView {
                barView.insertSubview(view, aboveSubview: edgeView)
            } else {
                barView.insertSubview(view, at: 0)
            }
        }

        let showsGradient = edges.showsInChatList
        self.bandView.isHidden = !showsGradient
        if showsGradient {
            let bands = edges.bands(autoColor: theme.rootController.navigationBar.opaqueBackgroundColor)
            self.bandView.update(width: self.size.width, inset: self.size.height, blur: nil, gradient: bands.gradient)
            self.bandView.frame = CGRect(x: 0.0, y: 0.0, width: self.size.width, height: self.bandView.bandHeight(inset: self.size.height, blur: nil, gradient: bands.gradient))
        }

        if background.snow {
            self.snowView.frame = CGRect(origin: CGPoint(), size: self.size)
            self.snowView.update(style: background.snowStyle, intensity: background.snowIntensity, isPaused: reducesMotion)
        } else {
            self.snowView.isHidden = true
        }
    }
}

private final class VGChatListFooterDecor {
    private static var key: UInt8 = 0

    private weak var node: ASDisplayNode?
    /// The list's own view: the band lies right above it, so the chrome over the list (the
    /// «Папки внизу» strip, search) stays above the band.
    private weak var contentView: UIView?
    private let bandView = VGEdgeBandView(edge: .bottom)
    private var layout: ContainerViewLayout?
    private var state: (VGEdgeDecorSettings, PresentationTheme)?
    private var disposable: Disposable?

    private init(node: ASDisplayNode) {
        self.node = node
        self.bandView.isHidden = true
        self.disposable = (combineLatest(VGEdgeDecorSettings.signal, VGChatListDecor.theme)
        |> deliverOnMainQueue).start(next: { [weak self] edges, theme in
            guard let self else {
                return
            }
            self.state = (edges, theme)
            self.apply()
        })
    }

    deinit {
        self.disposable?.dispose()
    }

    static func update(node: ASDisplayNode, layout: ContainerViewLayout, contentView: UIView?) {
        let decor: VGChatListFooterDecor
        if let current = objc_getAssociatedObject(node, &VGChatListFooterDecor.key) as? VGChatListFooterDecor {
            decor = current
        } else {
            decor = VGChatListFooterDecor(node: node)
            objc_setAssociatedObject(node, &VGChatListFooterDecor.key, decor, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        }
        decor.layout = layout
        decor.contentView = contentView
        decor.apply()
    }

    private func apply() {
        guard let node = self.node, let layout = self.layout, let (edges, theme) = self.state else {
            return
        }
        let showsGradient = edges.showsInChatList
        self.bandView.isHidden = !showsGradient
        if !showsGradient {
            return
        }
        if let contentView = self.contentView, contentView.superview === node.view {
            let subviews = node.view.subviews
            if let contentIndex = subviews.firstIndex(where: { $0 === contentView }), !(contentIndex + 1 < subviews.count && subviews[contentIndex + 1] === self.bandView) {
                node.view.insertSubview(self.bandView, aboveSubview: contentView)
            }
        } else if self.bandView.superview !== node.view {
            node.view.addSubview(self.bandView)
        } else {
            node.view.bringSubviewToFront(self.bandView)
        }
        let bands = edges.bands(autoColor: theme.rootController.tabBar.backgroundColor.withAlphaComponent(1.0))
        let inset = layout.intrinsicInsets.bottom
        self.bandView.update(width: layout.size.width, inset: inset, blur: nil, gradient: bands.gradient)
        let height = self.bandView.bandHeight(inset: inset, blur: nil, gradient: bands.gradient)
        self.bandView.frame = CGRect(x: 0.0, y: layout.size.height - height, width: layout.size.width, height: height)
    }
}
