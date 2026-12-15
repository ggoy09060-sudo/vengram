import Foundation
import UIKit
import Display
import TelegramCore
import AccountContext
import VGCore

/// One searchable place in the menu: a category, a tab or a row.
struct VGMenuSearchEntry {
    let id: String
    let title: String
    /// «Категория › Вкладка» (without «Vengram» and without the title itself).
    let path: [String]
    let keywords: [String]
    let icon: VGMenuIcon?
    let target: VGMenuScreenID
    let focusRowId: String?
}

/// For Telegram's own settings search (`SettingsUI/Sources/Search`): the same places as the
/// Vengram search, with breadcrumbs that start at «Vengram».
public struct VGMenuSearchItem {
    public let id: String
    public let title: String
    public let breadcrumbs: [String]
    public let keywords: [String]
    /// Opens the screen (it scrolls to the row and highlights it) through the access gates
    /// (`VGMenuAccessGates`): `push` may be called later, after the code was entered, or never.
    public let open: (AccountContext, @escaping (ViewController) -> Void) -> Void
}

public func vgSettingsSearchItems(context: AccountContext) -> [VGMenuSearchItem] {
    assert(Thread.isMainThread)
    let menuContext = vgDetachedMenuContext(context: context)
    let appName = VGStrings.Menu.title
    return vgMenuSearchIndex(menuContext: menuContext).map { entry in
        let target = entry.target
        let focusRowId = entry.focusRowId
        return VGMenuSearchItem(
            id: "vengram." + entry.id,
            title: entry.title,
            breadcrumbs: [appName] + entry.path,
            keywords: entry.keywords,
            open: { context, push in
                vgMenuWithAccess(.screen(target), path: vgMenuScreenPathIds(target), context: context, perform: {
                    guard let controller = vgMakeMenuScreen(context: context, screen: target, focusRowId: focusRowId) else {
                        return nil
                    }
                    push(controller)
                    return controller
                })
            }
        )
    }
}

/// A context for code that runs outside a menu screen (search from Telegram's settings).
func vgDetachedMenuContext(context: AccountContext) -> VGMenuContext {
    let presentationData = context.sharedContext.currentPresentationData.with { $0 }
    return VGMenuContext(context: context, presentationData: presentationData, accountPeer: nil, drafts: [:], handle: VGMenuScreenHandle(context: context))
}

private func vgMenuScreenPath(_ screen: VGMenuScreenID, depth: Int = 0) -> [String] {
    if depth > 8 {
        return []
    }
    switch screen {
    case .root:
        return []
    case let .category(category):
        return [category.title]
    case let .tab(tabId):
        guard let tab = VGMenuStorage.shared.tabs[tabId] else {
            return []
        }
        return vgMenuScreenPath(tab.parent, depth: depth + 1) + [tab.title()]
    }
}

/// Every visible place, in menu order. Rows hidden by their own condition (or living on a screen
/// that is not reachable) are left out: a result must open something that is really there.
func vgMenuSearchIndex(menuContext: VGMenuContext) -> [VGMenuSearchEntry] {
    let storage = VGMenuStorage.shared
    var result: [VGMenuSearchEntry] = []
    var visitedScreens = Set<VGMenuScreenID>()

    func visit(screen: VGMenuScreenID, depth: Int) {
        if depth > 8 || visitedScreens.contains(screen) {
            return
        }
        visitedScreens.insert(screen)
        let screenPath = vgMenuScreenPath(screen)
        var segments: [VGMenuSegment] = []
        if case let .tab(tabId) = screen, let tab = storage.tabs[tabId] {
            segments = tab.segments
        }
        for section in storage.sections(for: screen) {
            if let isVisible = section.isVisible, !isVisible(menuContext) {
                continue
            }
            // A row of a segmented tab shows its segment in the path («Исключения › Типы»).
            var path = screenPath
            if let segmentId = section.segment, let segment = segments.first(where: { $0.id == segmentId }) {
                path.append(segment.title())
            }
            for row in storage.rows(in: section.id) {
                if !vgMenuRowIsVisible(row, menuContext: menuContext) {
                    continue
                }
                switch row.kind {
                case let .tab(tabId):
                    guard let tab = storage.tabs[tabId] else {
                        continue
                    }
                    var keywords = row.searchKeywords()
                    keywords.append(contentsOf: tab.searchKeywords())
                    if let subtitle = row.subtitle?() {
                        keywords.append(subtitle)
                    }
                    result.append(VGMenuSearchEntry(id: "tab." + tabId.rawValue, title: tab.title(), path: path, keywords: keywords, icon: row.icon, target: .tab(tabId), focusRowId: nil))
                    visit(screen: .tab(tabId), depth: depth + 1)
                case .preview:
                    continue
                case let .expandableGroup(_, children), let .expandableList(children, _):
                    let title = row.title()
                    result.append(VGMenuSearchEntry(id: row.id, title: title, path: path, keywords: vgRowKeywords(row), icon: row.icon, target: screen, focusRowId: row.id))
                    for child in children {
                        if let isVisible = child.isVisible, !isVisible(menuContext) {
                            continue
                        }
                        result.append(VGMenuSearchEntry(id: child.id, title: child.title(), path: path + [title], keywords: vgRowKeywords(child), icon: row.icon, target: screen, focusRowId: child.id))
                    }
                default:
                    let title = row.title()
                    if title.isEmpty {
                        continue
                    }
                    result.append(VGMenuSearchEntry(id: row.id, title: title, path: path, keywords: vgRowKeywords(row), icon: row.icon, target: screen, focusRowId: row.id))
                }
            }
        }
    }

    for category in VGMenuCategory.allCases {
        if !vgMenuScreenHasContent(.category(category), menuContext: menuContext) {
            continue
        }
        result.append(VGMenuSearchEntry(id: "category." + category.rawValue, title: category.title, path: [], keywords: [category.subtitle], icon: category.icon, target: .category(category), focusRowId: nil))
        visit(screen: .category(category), depth: 0)
    }
    return result
}

private func vgRowKeywords(_ row: VGMenuRow) -> [String] {
    var keywords = row.searchKeywords()
    if let subtitle = row.subtitle?() {
        keywords.append(subtitle)
    }
    return keywords
}

/// Case- and diacritic-insensitive («черный» finds «Чёрный»); every word of the query must match
/// somewhere (title, keywords, path). Ranking: title prefix → title contains all → anything else.
func vgMenuSearch(query: String, menuContext: VGMenuContext) -> [VGMenuSearchEntry] {
    let words = vgFoldForSearch(query).split(whereSeparator: { $0.isWhitespace }).map(String.init).filter { !$0.isEmpty }
    if words.isEmpty {
        return []
    }
    var ranked: [(rank: Int, index: Int, entry: VGMenuSearchEntry)] = []
    for (index, entry) in vgMenuSearchIndex(menuContext: menuContext).enumerated() {
        let title = vgFoldForSearch(entry.title)
        let haystack = ([title] + entry.keywords.map(vgFoldForSearch) + entry.path.map(vgFoldForSearch)).joined(separator: " ")
        if !words.allSatisfy({ haystack.contains($0) }) {
            continue
        }
        let rank: Int
        if title.hasPrefix(words[0]) || title.contains(" " + words[0]) {
            rank = 0
        } else if words.allSatisfy({ title.contains($0) }) {
            rank = 1
        } else {
            rank = 2
        }
        ranked.append((rank: rank, index: index, entry: entry))
    }
    ranked.sort(by: { lhs, rhs in
        if lhs.rank != rhs.rank {
            return lhs.rank < rhs.rank
        }
        return lhs.index < rhs.index
    })
    return ranked.map { $0.entry }
}

func vgFoldForSearch(_ string: String) -> String {
    return string.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil).lowercased()
}
