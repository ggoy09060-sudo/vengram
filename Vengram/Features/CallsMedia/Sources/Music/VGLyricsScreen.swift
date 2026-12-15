import Foundation
import UIKit
import AsyncDisplayKit
import Display
import SwiftSignalKit
import Postbox
import TelegramCore
import TelegramPresentationData
import AccountContext
import ContextUI
import AppBundle
import UniversalMediaPlayer
import VGCore
import VGHooks

/// «Текст песни» (after FullGram): from the menu of a music file. Synced lyrics follow Telegram's player
/// line by line, with a karaoke sweep, while the same track is playing; otherwise the text simply
/// scrolls.
enum VGLyrics {
    static let enabled = VGSetting<Bool>("music.lyrics", default: true)

    static func register() {
        let _ = VGLyrics.enabled
        VGMessageMenuHooks.items.register({ menu in
            guard VGLyrics.enabled.value, menu.messages.count == 1, let message = menu.messages.first else {
                return []
            }
            guard let file = message.media.compactMap({ $0 as? TelegramMediaFile }).first(where: { $0.isMusic }) else {
                return []
            }
            var title = file.fileName ?? ""
            var performer: String?
            var duration: Double = 0.0
            for attribute in file.attributes {
                if case let .Audio(_, audioDuration, audioTitle, audioPerformer, _) = attribute {
                    if let audioTitle, !audioTitle.isEmpty {
                        title = audioTitle
                    }
                    performer = audioPerformer
                    duration = Double(audioDuration)
                }
            }
            if title.isEmpty {
                return []
            }
            let context = menu.context
            let trackTitle = title
            let trackPerformer = performer
            let trackDuration = duration
            return [VGMessageMenuEntry(position: .bottom, item: .action(ContextMenuActionItem(text: VGStrings.Music.Lyrics.action, icon: { theme in
                return generateTintedImage(image: UIImage(bundleImageName: "Chat/Context Menu/Translate"), color: theme.contextMenu.primaryColor)
            }, action: { _, f in
                f(.default)
                guard let navigationController = context.sharedContext.mainWindow?.viewController as? NavigationController else {
                    return
                }
                navigationController.pushViewController(VGLyricsController(context: context, title: trackTitle, performer: trackPerformer, duration: trackDuration))
            })))]
        })
    }
}

final class VGLyricsController: ViewController {
    private let context: AccountContext
    private let trackTitle: String
    private let trackPerformer: String?
    private let trackDuration: Double
    private var lyricsView: VGLyricsView?
    private let fetchDisposable = MetaDisposable()
    private var playerDisposable: Disposable?
    private var playerStatus: MediaPlayerStatus?
    private var displayLink: CADisplayLink?

    init(context: AccountContext, title: String, performer: String?, duration: Double) {
        self.context = context
        self.trackTitle = title
        self.trackPerformer = performer
        self.trackDuration = duration
        let presentationData = context.sharedContext.currentPresentationData.with { $0 }
        super.init(navigationBarPresentationData: NavigationBarPresentationData(presentationData: presentationData))
        self.title = VGStrings.Music.Lyrics.title
    }

    required init(coder aDecoder: NSCoder) {
        preconditionFailure()
    }

    deinit {
        self.fetchDisposable.dispose()
        self.playerDisposable?.dispose()
        self.displayLink?.invalidate()
    }

    override func loadDisplayNode() {
        self.displayNode = ASDisplayNode()
        self.displayNode.backgroundColor = .black
        let lyricsView = VGLyricsView(frame: .zero)
        lyricsView.header = [self.trackPerformer, self.trackTitle].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " — ")
        lyricsView.status = VGStrings.Music.Lyrics.searching
        self.displayNode.view.addSubview(lyricsView)
        self.lyricsView = lyricsView
        self.displayNodeDidLoad()

        self.fetchDisposable.set((VGLyricsFetcher.fetch(title: self.trackTitle, artist: self.trackPerformer, duration: self.trackDuration)
        |> deliverOnMainQueue).start(next: { [weak self] result in
            self?.lyricsView?.apply(result)
        }))

        let expectedTitle = VGLyricsFetcher.normalize(title: self.trackTitle, artist: self.trackPerformer).title.lowercased()
        self.playerDisposable = (self.context.sharedContext.mediaManager.globalMediaPlayerState
        |> deliverOnMainQueue).start(next: { [weak self] value in
            guard let self else {
                return
            }
            var status: MediaPlayerStatus?
            if let value, case let .state(playback) = value.1, case let .music(title, performer, _, _, _) = playback.item.displayData {
                let playingTitle = VGLyricsFetcher.normalize(title: title ?? "", artist: performer).title.lowercased()
                if playingTitle == expectedTitle {
                    status = playback.status
                }
            }
            self.playerStatus = status
            self.updateDisplayLink()
        })
    }

    private func updateDisplayLink() {
        if self.playerStatus != nil {
            if self.displayLink == nil {
                let displayLink = CADisplayLink(target: VGLyricsDisplayLinkTarget { [weak self] in
                    self?.tick()
                }, selector: #selector(VGLyricsDisplayLinkTarget.tick))
                displayLink.preferredFramesPerSecond = 30
                displayLink.add(to: .main, forMode: .common)
                self.displayLink = displayLink
            }
            self.tick()
        } else {
            self.displayLink?.invalidate()
            self.displayLink = nil
        }
    }

    private func tick() {
        guard let status = self.playerStatus else {
            return
        }
        var time = status.timestamp
        if case .playing = status.status {
            time += (CACurrentMediaTime() - status.generationTimestamp) * status.baseRate
        }
        self.lyricsView?.updatePlayback(time: time)
    }

    override func containerLayoutUpdated(_ layout: ContainerViewLayout, transition: ContainedViewLayoutTransition) {
        super.containerLayoutUpdated(layout, transition: transition)
        let top = self.navigationLayout(layout: layout).navigationFrame.maxY
        self.lyricsView?.frame = CGRect(x: 0.0, y: top, width: layout.size.width, height: layout.size.height - top)
    }
}

/// CADisplayLink keeps its target strongly; this breaks the cycle with the controller.
private final class VGLyricsDisplayLinkTarget: NSObject {
    private let action: () -> Void

    init(_ action: @escaping () -> Void) {
        self.action = action
    }

    @objc func tick() {
        self.action()
    }
}

/// One line: a dim copy and a bright copy revealed left to right by a gradient mask (the karaoke sweep).
private final class VGLyricsLineView: UIView {
    private let dimLabel = UILabel()
    private let brightLabel = UILabel()
    private let maskLayer = CAGradientLayer()

    var text: String = "" {
        didSet {
            self.dimLabel.text = self.text
            self.brightLabel.text = self.text
            self.setNeedsLayout()
        }
    }

    var isCurrent: Bool = false {
        didSet {
            self.dimLabel.alpha = self.isCurrent ? 0.35 : 0.28
            self.brightLabel.isHidden = !self.isCurrent
        }
    }

    var progress: CGFloat = 0.0 {
        didSet {
            let value = max(0.0, min(1.0, self.progress))
            let feather: CGFloat = 0.08
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            self.maskLayer.locations = [0.0, NSNumber(value: Double(max(0.0, value - feather))), NSNumber(value: Double(min(1.0, value + feather))), 1.0]
            CATransaction.commit()
        }
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        for label in [self.dimLabel, self.brightLabel] {
            label.font = .systemFont(ofSize: 24.0, weight: .bold)
            label.textColor = .white
            label.numberOfLines = 0
            self.addSubview(label)
        }
        self.dimLabel.alpha = 0.28
        self.brightLabel.isHidden = true
        self.maskLayer.colors = [UIColor.white.cgColor, UIColor.white.cgColor, UIColor.clear.cgColor, UIColor.clear.cgColor]
        self.maskLayer.startPoint = CGPoint(x: 0.0, y: 0.5)
        self.maskLayer.endPoint = CGPoint(x: 1.0, y: 0.5)
        self.maskLayer.locations = [0.0, 0.0, 0.08, 1.0]
        self.brightLabel.layer.mask = self.maskLayer
    }

    required init?(coder: NSCoder) {
        return nil
    }

    override func sizeThatFits(_ size: CGSize) -> CGSize {
        let fit = self.dimLabel.sizeThatFits(CGSize(width: size.width, height: .greatestFiniteMagnitude))
        return CGSize(width: size.width, height: ceil(fit.height))
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        self.dimLabel.frame = self.bounds
        self.brightLabel.frame = self.bounds
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        self.maskLayer.frame = self.bounds
        CATransaction.commit()
    }
}

private final class VGLyricsView: UIView {
    private let headerLabel = UILabel()
    private let statusLabel = UILabel()
    private let sourceLabel = UILabel()
    private let scrollView = UIScrollView()
    private var lines: [VGLyricsLine] = []
    private var lineViews: [VGLyricsLineView] = []
    private var currentIndex = -1

    var header: String = "" {
        didSet {
            self.headerLabel.text = self.header
            self.setNeedsLayout()
        }
    }

    var status: String? {
        didSet {
            self.statusLabel.text = self.status
            self.statusLabel.isHidden = self.status == nil
            self.setNeedsLayout()
        }
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        self.backgroundColor = .black
        self.headerLabel.font = .systemFont(ofSize: 16.0, weight: .semibold)
        self.headerLabel.textColor = UIColor(white: 1.0, alpha: 0.8)
        self.headerLabel.numberOfLines = 2
        self.statusLabel.font = .systemFont(ofSize: 15.0, weight: .medium)
        self.statusLabel.textColor = UIColor(white: 1.0, alpha: 0.6)
        self.statusLabel.textAlignment = .center
        self.statusLabel.numberOfLines = 0
        self.sourceLabel.font = .systemFont(ofSize: 12.0)
        self.sourceLabel.textColor = UIColor(white: 1.0, alpha: 0.4)
        self.sourceLabel.textAlignment = .center
        self.sourceLabel.text = VGStrings.Music.Lyrics.source
        self.scrollView.alwaysBounceVertical = true
        self.scrollView.showsVerticalScrollIndicator = false
        self.addSubview(self.scrollView)
        self.addSubview(self.headerLabel)
        self.addSubview(self.statusLabel)
    }

    required init?(coder: NSCoder) {
        return nil
    }

    func apply(_ result: VGLyricsResult) {
        for view in self.lineViews {
            view.removeFromSuperview()
        }
        self.lineViews = []
        self.lines = []
        self.currentIndex = -1
        self.sourceLabel.removeFromSuperview()
        var texts: [String] = []
        switch result {
        case let .synced(lines):
            self.lines = lines
            texts = lines.map { $0.text }
        case let .plain(text):
            texts = text.components(separatedBy: .newlines).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        case .empty:
            break
        }
        self.status = texts.isEmpty ? VGStrings.Music.Lyrics.notFound : nil
        for text in texts {
            let view = VGLyricsLineView(frame: .zero)
            view.text = text
            self.scrollView.addSubview(view)
            self.lineViews.append(view)
        }
        if !texts.isEmpty {
            self.scrollView.addSubview(self.sourceLabel)
        }
        self.setNeedsLayout()
    }

    func updatePlayback(time: Double) {
        guard !self.lines.isEmpty, self.lines.count == self.lineViews.count else {
            return
        }
        var active = -1
        for (index, line) in self.lines.enumerated() where time >= line.time {
            active = index
        }
        if active != self.currentIndex {
            if self.currentIndex >= 0 && self.currentIndex < self.lineViews.count {
                self.lineViews[self.currentIndex].isCurrent = false
            }
            self.currentIndex = active
            if active >= 0 {
                let view = self.lineViews[active]
                view.isCurrent = true
                let maxOffset = max(0.0, self.scrollView.contentSize.height - self.scrollView.bounds.height)
                let offset = min(maxOffset, max(0.0, view.frame.midY - self.scrollView.bounds.height * 0.4))
                self.scrollView.setContentOffset(CGPoint(x: 0.0, y: offset), animated: true)
            }
        }
        if active >= 0 {
            let line = self.lines[active]
            self.lineViews[active].progress = CGFloat((time - line.time) / max(0.1, line.endTime - line.time))
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let inset: CGFloat = 24.0
        let width = self.bounds.width - inset * 2.0
        let headerSize = self.headerLabel.sizeThatFits(CGSize(width: width, height: 60.0))
        self.headerLabel.frame = CGRect(x: inset, y: 16.0, width: width, height: ceil(headerSize.height))
        let top = self.headerLabel.frame.maxY + 12.0
        self.scrollView.frame = CGRect(x: 0.0, y: top, width: self.bounds.width, height: max(0.0, self.bounds.height - top))
        var y: CGFloat = 12.0
        for view in self.lineViews {
            let size = view.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude))
            view.frame = CGRect(x: inset, y: y, width: width, height: size.height)
            y += size.height + 18.0
        }
        if self.sourceLabel.superview != nil {
            self.sourceLabel.frame = CGRect(x: inset, y: y + 12.0, width: width, height: 16.0)
            y += 40.0
        }
        self.scrollView.contentSize = CGSize(width: self.bounds.width, height: y + 80.0)
        let statusSize = self.statusLabel.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude))
        self.statusLabel.frame = CGRect(x: inset, y: floor((self.bounds.height - statusSize.height) / 2.0), width: width, height: ceil(statusSize.height))
    }
}
