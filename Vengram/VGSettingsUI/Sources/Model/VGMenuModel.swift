import Foundation
import UIKit
import Display
import TelegramPresentationData
import VGCore

// Declarative menu model: category → tab → section → row.
// Features register rows into existing sections (and may add deeper tabs); the screens are
// generated from the registry. Order is always the declared sparse `order`, never array position.

public enum VGMenuCategory: String, CaseIterable {
    case privacy
    case messages
    case media
    case appearance
    case security
    case more
}

public struct VGMenuTabID: Hashable, RawRepresentable {
    public let rawValue: String

    public init(rawValue: String) {
        self.rawValue = rawValue
    }

    public init(_ rawValue: String) {
        self.rawValue = rawValue
    }
}

public struct VGMenuSectionID: Hashable, RawRepresentable {
    public let rawValue: String

    public init(rawValue: String) {
        self.rawValue = rawValue
    }

    public init(_ rawValue: String) {
        self.rawValue = rawValue
    }
}

/// A screen of the menu: the root, a category or a tab.
public enum VGMenuScreenID: Hashable {
    case root
    case category(VGMenuCategory)
    case tab(VGMenuTabID)
}

/// Menu row icon. Always rendered as a 24 pt template glyph tinted with `vgMenuIconColor(theme:)`.
public enum VGMenuIcon: Equatable {
    /// A glyph from the app asset catalog (Telegram's own glyphs, e.g. "Chat/Context Menu/Eye").
    case bundle(String)
    /// An SF Symbol available on iOS 15.
    case system(String)
    /// The Vengram ghost from this module's assets.
    case ghost
}

public struct VGMenuChoiceOption {
    public let value: String
    public let title: () -> String

    public init(value: String, title: @escaping () -> String) {
        self.value = value
        self.title = title
    }
}

public struct VGMenuCardOption {
    public let value: String
    public let title: () -> String
    /// Drawn inside the card; called with the current theme, keep it cheap or cache it.
    public let image: (PresentationTheme) -> UIImage?

    public init(value: String, title: @escaping () -> String, image: @escaping (PresentationTheme) -> UIImage?) {
        self.value = value
        self.title = title
        self.image = image
    }
}

/// Binds a row to a VGSetting or to a VGAccountSetting of the account the menu is open for.
public struct VGMenuBinding<Value: VGSettingValue> {
    public let key: String
    public let requiresRestart: Bool
    let read: (VGAccountID) -> Value
    let write: (Value, VGAccountID) -> Void
    let isDefaultValue: (VGAccountID) -> Bool
    let resetValue: (VGAccountID) -> Void

    public static func global(_ setting: VGSetting<Value>) -> VGMenuBinding<Value> {
        return VGMenuBinding<Value>(
            key: setting.key,
            requiresRestart: setting.flags.contains(.requiresRestart),
            read: { _ in
                return setting.value
            },
            write: { value, _ in
                setting.set(value)
            },
            isDefaultValue: { _ in
                return setting.isDefault
            },
            resetValue: { _ in
                setting.reset()
            }
        )
    }

    public static func account(_ setting: VGAccountSetting<Value>) -> VGMenuBinding<Value> {
        return VGMenuBinding<Value>(
            key: setting.key,
            requiresRestart: setting.flags.contains(.requiresRestart),
            read: { account in
                return setting.value(for: account)
            },
            write: { value, account in
                setting.set(value, for: account)
            },
            isDefaultValue: { account in
                return setting.isDefault(for: account)
            },
            resetValue: { account in
                setting.reset(for: account)
            }
        )
    }

    public func value(in context: VGMenuContext) -> Value {
        return self.read(context.accountID)
    }

    /// Writes through the registry; the menu rebuilds from `VGSettingsStore.shared.revision`.
    public func set(_ value: Value, in context: VGMenuContext) {
        if self.requiresRestart {
            let current = self.read(context.accountID)
            VGMenuRestartTracker.shared.noteBeforeChange(key: self.key, launchValue: current)
        }
        self.write(value, context.accountID)
    }

    public func isDefault(in context: VGMenuContext) -> Bool {
        return self.isDefaultValue(context.accountID)
    }

    public func reset(in context: VGMenuContext) {
        if self.requiresRestart {
            let current = self.read(context.accountID)
            VGMenuRestartTracker.shared.noteBeforeChange(key: self.key, launchValue: current)
        }
        self.resetValue(context.accountID)
    }

    func isPendingRestart(in context: VGMenuContext) -> Bool {
        guard self.requiresRestart else {
            return false
        }
        return VGMenuRestartTracker.shared.differsFromLaunch(key: self.key, current: self.read(context.accountID))
    }
}

/// Type-erased view of a binding, used for the navbar reset button, «Нужен перезапуск» and duplicate checks.
struct VGMenuAnyBinding {
    let key: String
    let isDefault: (VGMenuContext) -> Bool
    let reset: (VGMenuContext) -> Void
    let isPendingRestart: (VGMenuContext) -> Bool

    init<Value>(_ binding: VGMenuBinding<Value>) {
        self.key = binding.key
        self.isDefault = { context in
            return binding.isDefault(in: context)
        }
        self.reset = { context in
            binding.reset(in: context)
        }
        self.isPendingRestart = { context in
            return binding.isPendingRestart(in: context)
        }
    }
}

public enum VGMenuRowKind {
    case toggle(VGMenuBinding<Bool>)
    /// ≤ 6 options → action sheet, more → a list screen. The current value is shown in accent color.
    case choice(VGMenuBinding<String>, options: [VGMenuChoiceOption])
    /// Ticks update only the previews of the screen; the setting is written on release.
    case slider(VGMenuBinding<Double>, range: ClosedRange<Double>, step: Double, format: (Double) -> String)
    /// «Кнопка с подписью»: icon + title + grey subtitle, no chevron.
    case tab(VGMenuTabID)
    case action((VGMenuContext) -> Void)
    /// Master switch with an «N/M» counter; children must be `.toggle` rows.
    case expandableGroup(master: VGMenuBinding<Bool>, children: [VGMenuRow])
    /// The same block without a master switch (2026-10-27): the title, a summary on the right made by
    /// `summary` from the visible children (not called, and nothing shown, while none is on), a
    /// chevron; a tap opens the children in place. Children must be `.toggle` rows.
    case expandableList(children: [VGMenuRow], summary: (VGMenuGroupCount) -> String)
    case preview(VGMenuPreview)
    /// Escape hatch: build any list item. Use `context.sectionId` and `context.itemListPresentationData`.
    case custom((VGMenuContext) -> ListViewItem)
    /// Discrete slider with a label above every tick (2…6 options).
    case discreteChoice(VGMenuBinding<String>, options: [VGMenuChoiceOption])
    /// N cards with a picture, one selected.
    case cards(VGMenuBinding<String>, options: [VGMenuCardOption])
}

public struct VGMenuRow {
    /// Globally unique, "<feature>.<row>". Also the search target and the highlight tag.
    public let id: String
    public let section: VGMenuSectionID
    /// Sparse, step 100. The position on screen is `order`, never array arithmetic.
    public let order: Int
    /// VGStrings accessor, evaluated at display time.
    public let title: () -> String
    /// Grey subtitle; text examples «привет → ПРИВЕТ» go here.
    public let subtitle: (() -> String)?
    public let icon: VGMenuIcon?
    public let kind: VGMenuRowKind
    public let isVisible: ((VGMenuContext) -> Bool)?
    public let searchKeywords: () -> [String]
    /// Accent label on the right of `.tab` / `.action` rows. Must reflect the feature's own state.
    public let label: ((VGMenuContext) -> String?)?
    public let isEnabled: ((VGMenuContext) -> Bool)?
    /// Red action row (resets, deletions). Only meaningful for `.action`.
    public let isDestructive: Bool

    public init(
        id: String,
        section: VGMenuSectionID,
        order: Int,
        title: @escaping () -> String,
        subtitle: (() -> String)? = nil,
        icon: VGMenuIcon? = nil,
        kind: VGMenuRowKind,
        isVisible: ((VGMenuContext) -> Bool)? = nil,
        searchKeywords: @escaping () -> [String] = { [] },
        label: ((VGMenuContext) -> String?)? = nil,
        isEnabled: ((VGMenuContext) -> Bool)? = nil,
        isDestructive: Bool = false
    ) {
        self.id = id
        self.section = section
        self.order = order
        self.title = title
        self.subtitle = subtitle
        self.icon = icon
        self.kind = kind
        self.isVisible = isVisible
        self.searchKeywords = searchKeywords
        self.label = label
        self.isEnabled = isEnabled
        self.isDestructive = isDestructive
    }

    /// The children of an expandable row (with or without a master switch); nil for any other row.
    var groupChildren: [VGMenuRow]? {
        switch self.kind {
        case let .expandableGroup(_, children):
            return children
        case let .expandableList(children, _):
            return children
        default:
            return nil
        }
    }

    var isToggle: Bool {
        if case .toggle = self.kind {
            return true
        } else {
            return false
        }
    }

    var anyBindings: [VGMenuAnyBinding] {
        switch self.kind {
        case let .toggle(binding):
            return [VGMenuAnyBinding(binding)]
        case let .choice(binding, _):
            return [VGMenuAnyBinding(binding)]
        case let .slider(binding, _, _, _):
            return [VGMenuAnyBinding(binding)]
        case let .discreteChoice(binding, _):
            return [VGMenuAnyBinding(binding)]
        case let .cards(binding, _):
            return [VGMenuAnyBinding(binding)]
        case let .expandableGroup(master, children):
            var result = [VGMenuAnyBinding(master)]
            for child in children {
                result.append(contentsOf: child.anyBindings)
            }
            return result
        case let .expandableList(children, _):
            var result: [VGMenuAnyBinding] = []
            for child in children {
                result.append(contentsOf: child.anyBindings)
            }
            return result
        case .tab, .action, .preview, .custom:
            return []
        }
    }
}

/// Segment of a tab screen with parallel views («Чаты / Папки / Типы чатов»), shown in the navbar.
public struct VGMenuSegment {
    public let id: String
    public let title: () -> String

    public init(id: String, title: @escaping () -> String) {
        self.id = id
        self.title = title
    }
}

/// Header of a sub-screen: an emoji or a bundled animated sticker over a short text.
public struct VGMenuTopView {
    public enum Content: Equatable {
        case emoji(String)
        /// Name of a bundled `.tgs` (as `AnimatedStickerNodeLocalFileSource(name:)` expects).
        case animation(String)
    }

    public let content: Content
    public let text: () -> String

    public init(content: Content, text: @escaping () -> String) {
        self.content = content
        self.text = text
    }
}

public struct VGMenuTabDescriptor {
    public let id: VGMenuTabID
    /// The screen this tab is opened from (a category, or a tab for deeper feature tabs).
    public let parent: VGMenuScreenID
    public let title: () -> String
    public let topView: VGMenuTopView?
    public let segments: [VGMenuSegment]
    /// Optional fully custom screen (history lists, editors). `nil` = generated from sections.
    public let makeScreen: ((VGMenuContext) -> ViewController)?
    public let searchKeywords: () -> [String]

    public init(
        id: VGMenuTabID,
        parent: VGMenuScreenID,
        title: @escaping () -> String,
        topView: VGMenuTopView? = nil,
        segments: [VGMenuSegment] = [],
        makeScreen: ((VGMenuContext) -> ViewController)? = nil,
        searchKeywords: @escaping () -> [String] = { [] }
    ) {
        self.id = id
        self.parent = parent
        self.title = title
        self.topView = topView
        self.segments = segments
        self.makeScreen = makeScreen
        self.searchKeywords = searchKeywords
    }
}

public struct VGMenuSectionDescriptor {
    public let id: VGMenuSectionID
    public let screen: VGMenuScreenID
    /// Sparse, step 100.
    public let order: Int
    /// `nil` = shown in every segment of the screen.
    public let segment: String?
    public let header: (() -> String)?
    public let footer: ((VGMenuContext) -> String?)?
    public let isVisible: ((VGMenuContext) -> Bool)?

    public init(
        id: VGMenuSectionID,
        screen: VGMenuScreenID,
        order: Int,
        segment: String? = nil,
        header: (() -> String)? = nil,
        footer: ((VGMenuContext) -> String?)? = nil,
        isVisible: ((VGMenuContext) -> Bool)? = nil
    ) {
        self.id = id
        self.screen = screen
        self.order = order
        self.segment = segment
        self.header = header
        self.footer = footer
        self.isVisible = isVisible
    }
}
