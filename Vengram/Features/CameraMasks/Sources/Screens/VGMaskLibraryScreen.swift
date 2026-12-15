import Foundation
import UIKit
import Display
import SwiftSignalKit
import TelegramCore
import AccountContext
import ItemListUI
import PresentationDataUtils
import VGCore
import VGFeaturesShared

enum VGMaskLibraryTarget {
    /// The user's own choice for round videos and calls.
    case current
    /// The anonymous mode's mask.
    case anonymous
}

/// What the library screen shows: refreshed by the stores' signals, read by the content closure.
private final class VGMaskLibraryState {
    var userEntries: [VGMaskStoreEntry] = []
    var catalogEntries: [VGMaskCatalogEntry] = []
    var cacheSize: Int64?
}

/// «Маски»: pick a mask (built-in, own, from the catalog) and manage the catalog cache. Opening it
/// refreshes the catalog if it is stale (only while masks are in use); nothing else touches the
/// network, and the cache size is computed once in the background, not on every update.
func vgMakeMaskLibraryScreen(context: AccountContext, target: VGMaskLibraryTarget) -> ViewController {
    let state = VGMaskLibraryState()
    let accountId = context.account.id.gg
    let refresh = ValuePromise<Int>(0, ignoreRepeated: false)
    var refreshValue = 0
    let bump = {
        refreshValue += 1
        refresh.set(refreshValue)
    }
    let extra: Signal<Void, NoError> = combineLatest(
        VGMaskStore.shared.entries,
        VGMaskCatalog.shared.entries,
        VGMaskEngine.shared.changes.get(),
        refresh.get()
    )
    |> deliverOnMainQueue
    |> map { userEntries, catalogEntries, _, _ -> Void in
        state.userEntries = userEntries
        state.catalogEntries = catalogEntries
        return Void()
    }

    weak var controllerRef: ViewController?
    let languageCode = { VGLocalization.shared.languageCode }

    let currentSelection: () -> VGMaskSelection = {
        switch target {
        case .current:
            return VGMaskSelection(storage: VGMaskSettings.selection.value)
        case .anonymous:
            return VGMaskSelection(storage: VGAnonymousMode.mask.value)
        }
    }
    let select: (VGMaskSelection) -> Void = { selection in
        switch target {
        case .current:
            VGMaskEngine.shared.select(selection, account: accountId)
        case .anonymous:
            VGAnonymousMode.mask.set(selection.storage)
            VGMaskEngine.shared.retry(selection)
        }
    }

    let controller = vgMakeListScreen(context: context, extra: extra, content: {
        let selected = currentSelection()
        var rows: [VGListRow] = []

        rows.append(VGListRow(id: "builtin.header", section: 0, kind: .header(VGStrings.CameraMasks.Masks.builtInSection)))
        if case .current = target {
            rows.append(VGListRow(id: "none", section: 0, kind: .checkbox(title: VGStrings.CameraMasks.Masks.none, subtitle: nil, checked: selected == .none, enabled: true), action: {
                select(.none)
            }))
        }
        for id in VGBuiltInMasks.ids {
            let selection = VGMaskSelection.builtIn(id)
            rows.append(VGListRow(id: "builtin." + id, section: 0, kind: .checkbox(title: VGBuiltInMasks.glyph(id: id) + "  " + VGBuiltInMasks.title(id: id), subtitle: nil, checked: selected == selection, enabled: true), action: {
                select(selection)
            }))
        }

        rows.append(VGListRow(id: "user.header", section: 1, kind: .header(VGStrings.CameraMasks.Masks.ownSection)))
        for entry in state.userEntries {
            let selection = VGMaskSelection.user(entry.id)
            rows.append(VGListRow(id: "user." + entry.id, section: 1, kind: .checkbox(title: entry.manifest.displayName(languageCode: languageCode()), subtitle: VGStrings.CameraMasks.Studio.layers(count: entry.manifest.effects.count), checked: selected == selection, enabled: true), action: {
                select(selection)
            }))
        }
        rows.append(VGListRow(id: "user.create", section: 1, kind: .action(title: VGStrings.CameraMasks.Studio.create, destructive: false, enabled: true), action: {
            controllerRef?.push(vgMakeMaskStudioHome(context: context))
        }))

        rows.append(VGListRow(id: "catalog.header", section: 2, kind: .header(VGStrings.CameraMasks.Masks.catalogSection)))
        if !VGMaskCatalog.isAvailable {
            rows.append(VGListRow(id: "catalog.unavailable", section: 2, kind: .footer(VGStrings.CameraMasks.Masks.catalogUnavailable)))
        } else if state.catalogEntries.isEmpty {
            rows.append(VGListRow(id: "catalog.empty", section: 2, kind: .footer(VGStrings.CameraMasks.Masks.catalogEmpty)))
        } else {
            for entry in state.catalogEntries {
                let selection = VGMaskSelection.catalog(entry.id)
                rows.append(VGListRow(id: "catalog." + entry.id, section: 2, kind: .checkbox(title: entry.displayName(languageCode: languageCode()), subtitle: nil, checked: selected == selection, enabled: true), action: {
                    select(selection)
                }))
            }
        }

        if case .current = target, VGMaskCatalog.isAvailable {
            let fetchedAt = VGMaskSettings.catalogFetchedAt.value
            let fetchedLabel: String
            if fetchedAt > 0.0 {
                let formatter = DateFormatter()
                formatter.dateStyle = .short
                formatter.timeStyle = .short
                fetchedLabel = formatter.string(from: Date(timeIntervalSince1970: fetchedAt))
            } else {
                fetchedLabel = VGStrings.CameraMasks.Masks.never
            }
            rows.append(VGListRow(id: "cache.header", section: 3, kind: .header(VGStrings.CameraMasks.Masks.cacheSection)))
            rows.append(VGListRow(id: "cache.refresh", section: 3, kind: .disclosure(title: VGStrings.CameraMasks.Masks.refreshCatalog, label: fetchedLabel, icon: nil, enabled: true), action: {
                VGMaskCatalog.shared.refreshIfNeeded(force: true)
            }))
            let sizeLabel = state.cacheSize.map { ByteCountFormatter.string(fromByteCount: $0, countStyle: .file) } ?? "…"
            rows.append(VGListRow(id: "cache.size", section: 3, kind: .disclosure(title: VGStrings.CameraMasks.Masks.cacheSize, label: sizeLabel, icon: nil, enabled: true), action: {
                guard let controller = controllerRef else {
                    return
                }
                let presentationData = context.sharedContext.currentPresentationData.with { $0 }
                controller.present(textAlertController(context: context, title: VGStrings.CameraMasks.Masks.clearCacheTitle, text: VGStrings.CameraMasks.Masks.clearCacheText, actions: [
                    TextAlertAction(type: .genericAction, title: presentationData.strings.Common_Cancel, action: {}),
                    TextAlertAction(type: .destructiveAction, title: VGStrings.CameraMasks.Masks.clearCacheConfirm, action: {
                        VGMaskCatalog.shared.clearCache(completion: {
                            state.cacheSize = 0
                            bump()
                        })
                    })
                ]), in: .window(.root))
            }))
            rows.append(VGListRow(id: "cache.limit", section: 3, kind: .disclosure(title: VGStrings.CameraMasks.Masks.cacheLimit, label: VGStrings.CameraMasks.Masks.megabytes(value: VGMaskSettings.cacheLimit.value), icon: nil, enabled: true), action: {
                let sheet = UIAlertController(title: VGStrings.CameraMasks.Masks.cacheLimit, message: nil, preferredStyle: .actionSheet)
                for value in ["50", "100", "200", "400", "800", "1024"] {
                    let prefix = value == VGMaskSettings.cacheLimit.value ? "✓ " : ""
                    sheet.addAction(UIAlertAction(title: prefix + VGStrings.CameraMasks.Masks.megabytes(value: value), style: .default, handler: { _ in
                        VGMaskSettings.cacheLimit.set(value)
                    }))
                }
                sheet.addAction(UIAlertAction(title: context.sharedContext.currentPresentationData.with({ $0 }).strings.Common_Cancel, style: .cancel))
                vgPresentNative(sheet, from: controllerRef)
            }))
        }
        rows.append(VGListRow(id: "footer", section: 4, kind: .footer(VGStrings.CameraMasks.Masks.footer)))

        let title: String
        switch target {
        case .current:
            title = VGStrings.CameraMasks.Masks.title
        case .anonymous:
            title = VGStrings.CameraMasks.Anonymous.mask
        }
        return VGListScreenContent(title: title, rows: rows)
    })
    controllerRef = controller

    if VGMaskEngine.isActive(for: accountId) || target == .anonymous {
        VGMaskCatalog.shared.refreshIfNeeded()
    }
    if case .current = target {
        VGMaskCatalog.shared.cacheSize(completion: { size in
            state.cacheSize = size
            bump()
        })
    }
    return controller
}

extension VGMaskLibraryTarget: Equatable {}
