import Foundation
import UIKit
import UniformTypeIdentifiers
import Display
import SwiftSignalKit
import TelegramCore
import TelegramPresentationData
import AccountContext
import ItemListUI
import PresentationDataUtils
import VGCore

// W1-3's own rows: «Настройки Vengram» (language, export / import with a diff / reset) and
// «О приложении» (version, links, license). Data operations are VGCore's (W1-1); this is the UI.

private let vgSourceCodeUrl = "https://github.com/ichmagmaus111/vengram"
// Vengram runs no servers of its own: the privacy row opens the source repository.
private let vgPrivacyPolicyUrl = "https://github.com/ggoy09060-sudo/vengram"
private let vgImportMaximumFileSize = 4 * 1024 * 1024

func vgRegisterBuiltInRows() {
    // Language: "" follows Telegram, otherwise one of the languages that have Vengram strings.
    VGMenuRegistry.register(VGMenuRow(
        id: "menu.language",
        section: .vengramSettingsLanguage,
        order: 100,
        title: { VGStrings.Menu.Settings.language },
        icon: .bundle("Chat/Context Menu/Translate"),
        kind: .choice(.global(VGLocalization.languageOverride), options: vgLanguageOptions())
    ))
    VGMenuRegistry.register(VGMenuRow(
        id: "menu.telegramLanguage",
        section: .vengramSettingsLanguage,
        order: 200,
        title: { VGStrings.Menu.Settings.telegramLanguage },
        icon: .bundle("Chat/Context Menu/Globe"),
        kind: .action({ menuContext in
            if let controller = VGSettingsUIEnvironment.shared.makeTelegramLanguageController?(menuContext.context) {
                menuContext.push(controller)
            }
        }),
        isVisible: { _ in
            return VGSettingsUIEnvironment.shared.makeTelegramLanguageController != nil
        }
    ))

    VGMenuRegistry.register(VGMenuRow(
        id: "menu.export",
        section: .vengramSettingsData,
        order: 100,
        title: { VGStrings.Menu.Settings.exportSettings },
        subtitle: { VGStrings.Menu.Settings.exportInfo },
        icon: .bundle("Chat/Context Menu/Share"),
        kind: .action({ menuContext in
            vgExportSettings(menuContext: menuContext)
        })
    ))
    VGMenuRegistry.register(VGMenuRow(
        id: "menu.import",
        section: .vengramSettingsData,
        order: 200,
        title: { VGStrings.Menu.Settings.importSettings },
        subtitle: { VGStrings.Menu.Settings.importInfo },
        icon: .bundle("Chat/Context Menu/Download"),
        kind: .action({ menuContext in
            vgPickSettingsFile(menuContext: menuContext)
        })
    ))
    VGMenuRegistry.register(VGMenuRow(
        id: "menu.reset",
        section: .vengramSettingsData,
        order: 300,
        title: { VGStrings.Menu.Settings.reset },
        kind: .action({ menuContext in
            vgConfirmResetAll(menuContext: menuContext)
        }),
        isDestructive: true
    ))

    VGMenuRegistry.register(VGMenuRow(
        id: "menu.about.version",
        section: .aboutInfo,
        order: 100,
        title: { VGStrings.Menu.About.version },
        icon: .ghost,
        kind: .action({ menuContext in
            UIPasteboard.general.string = vgAppVersionString()
            menuContext.presentToast(VGStrings.Menu.About.versionCopied)
        }),
        label: { _ in
            return vgAppVersionString()
        }
    ))
    for (index, link) in vgMenuLinks.enumerated() {
        let id = link.id
        let url = link.url
        let username = link.username
        VGMenuRegistry.register(VGMenuRow(
            id: "menu.about.\(id)",
            section: .aboutLinks,
            order: (index + 1) * 100,
            title: {
                return vgMenuLinkTitle(id)
            },
            icon: link.icon,
            kind: .action({ menuContext in
                menuContext.openTelegramLink(url)
            }),
            label: { _ in
                return username
            }
        ))
    }
    VGMenuRegistry.register(VGMenuRow(
        id: "menu.about.privacy",
        section: .aboutLinks,
        order: 900,
        title: { VGStrings.Menu.About.privacyPolicy },
        icon: .bundle("Chat/Context Menu/Info"),
        kind: .action({ menuContext in
            menuContext.context.sharedContext.applicationBindings.openUrl(vgPrivacyPolicyUrl)
        })
    ))
    VGMenuRegistry.register(VGMenuRow(
        id: "menu.about.source",
        section: .aboutLicense,
        order: 100,
        title: { VGStrings.Menu.About.sourceCode },
        icon: .bundle("Chat/Context Menu/Browser"),
        kind: .action({ menuContext in
            menuContext.context.sharedContext.applicationBindings.openUrl(vgSourceCodeUrl)
        })
    ))
}

/// Vengram's languages (owner's decision: en, ru, uk, ar). Names are resolved at display time,
/// so registering the row at launch does not parse every string table.
private let vgMenuLanguageCodes = ["en", "ru", "uk", "ar"]

private func vgLanguageOptions() -> [VGMenuChoiceOption] {
    var options: [VGMenuChoiceOption] = [VGMenuChoiceOption(value: "", title: { VGStrings.Core.Language.followTelegram })]
    for code in vgMenuLanguageCodes {
        options.append(VGMenuChoiceOption(value: code, title: {
            return VGLocalization.shared.availableLanguages.first(where: { $0.code == code })?.nativeName ?? code
        }))
    }
    return options
}

// MARK: - Export

/// The export goes to a temporary file that is removed when the share sheet closes; the file is
/// written off the main thread.
private func vgExportSettings(menuContext: VGMenuContext) {
    let store = VGSettingsStore.shared
    let data = store.exportData(accounts: store.registeredAccounts)
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.dateFormat = "yyyy-MM-dd"
    let fileName = "vengram-settings-\(formatter.string(from: Date())).json"

    Queue.concurrentDefaultQueue().async {
        let directory = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("vengram-export", isDirectory: true)
        let fileManager = FileManager.default
        try? fileManager.removeItem(at: directory)
        try? fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = directory.appendingPathComponent(fileName)
        let written = (try? data.write(to: url, options: .atomic)) != nil
        Queue.mainQueue().async {
            guard written else {
                menuContext.presentToast(VGStrings.Menu.Settings.exportFailed)
                return
            }
            let activityController = UIActivityViewController(activityItems: [url], applicationActivities: nil)
            activityController.completionWithItemsHandler = { _, _, _, _ in
                Queue.concurrentDefaultQueue().async {
                    try? FileManager.default.removeItem(at: directory)
                }
            }
            menuContext.presentNative(activityController)
        }
    }
}

// MARK: - Import

/// `UIDocumentPickerViewController` holds its delegate weakly; this one keeps itself alive until a callback.
private final class VGDocumentPickerDelegate: NSObject, UIDocumentPickerDelegate {
    private let completion: (URL?) -> Void
    private var lifetime: VGDocumentPickerDelegate?

    init(completion: @escaping (URL?) -> Void) {
        self.completion = completion
        super.init()
        self.lifetime = self
    }

    func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
        self.completion(urls.first)
        self.lifetime = nil
    }

    func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
        self.completion(nil)
        self.lifetime = nil
    }
}

private func vgPickSettingsFile(menuContext: VGMenuContext) {
    let picker = UIDocumentPickerViewController(forOpeningContentTypes: [UTType.json, UTType.data], asCopy: true)
    picker.allowsMultipleSelection = false
    let delegate = VGDocumentPickerDelegate(completion: { url in
        guard let url else {
            return
        }
        // The picked copy lives in our tmp/Inbox: read it off the main thread and delete it right away.
        Queue.concurrentDefaultQueue().async {
            var data: Data?
            let size = (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? NSNumber)?.intValue ?? 0
            if size > 0 && size <= vgImportMaximumFileSize {
                data = try? Data(contentsOf: url)
            }
            try? FileManager.default.removeItem(at: url)
            Queue.mainQueue().async {
                vgPreviewImport(data: data, menuContext: menuContext)
            }
        }
    })
    picker.delegate = delegate
    menuContext.presentNative(picker)
}

private func vgPreviewImport(data: Data?, menuContext: VGMenuContext) {
    guard let data else {
        menuContext.presentToast(VGSettingsImportError.invalidFormat.localizedText)
        return
    }
    let diff: VGSettingsImportDiff
    do {
        diff = try VGSettingsStore.shared.importPreview(data)
    } catch let error as VGSettingsImportError {
        menuContext.presentToast(error.localizedText)
        return
    } catch {
        menuContext.presentToast(VGSettingsImportError.invalidFormat.localizedText)
        return
    }
    if diff.isEmpty {
        menuContext.presentToast(VGStrings.Menu.Settings.importNoChanges)
        return
    }
    menuContext.push(vgMakeImportDiffController(diff: diff, menuContext: menuContext))
}

/// Compact JSON of a value → what a person reads.
private func vgImportValueText(_ json: String) -> String {
    switch json {
    case "true":
        return VGStrings.Menu.Settings.valueOn
    case "false":
        return VGStrings.Menu.Settings.valueOff
    case "null", "":
        return "—"
    default:
        break
    }
    var text = json
    if text.count >= 2 && text.hasPrefix("\"") && text.hasSuffix("\"") {
        text = String(text.dropFirst().dropLast())
    }
    if text.count > 48 {
        text = String(text.prefix(47)) + "…"
    }
    return text
}

private enum VGImportDiffEntry: ItemListNodeEntry {
    case changesHeader(String)
    case change(index: Int, title: String, detail: String, scope: String?)
    case notes(String)
    case apply(String)

    var section: ItemListSectionId {
        switch self {
        case .changesHeader, .change, .notes:
            return 0
        case .apply:
            return 1
        }
    }

    var stableId: Int {
        switch self {
        case .changesHeader:
            return 0
        case let .change(index, _, _, _):
            return 1 + index
        case .notes:
            return Int.max - 1
        case .apply:
            return Int.max
        }
    }

    static func <(lhs: VGImportDiffEntry, rhs: VGImportDiffEntry) -> Bool {
        return lhs.stableId < rhs.stableId
    }

    func item(presentationData: ItemListPresentationData, arguments: Any) -> ListViewItem {
        let apply = arguments as! () -> Void
        switch self {
        case let .changesHeader(text):
            return ItemListSectionHeaderItem(presentationData: presentationData, text: text.uppercased(), sectionId: self.section)
        case let .change(_, title, detail, scope):
            return ItemListDisclosureItem(presentationData: presentationData, systemStyle: .glass, title: title, label: scope ?? "", labelStyle: .text, additionalDetailLabel: detail, sectionId: self.section, style: .blocks, disclosureStyle: .none, action: nil)
        case let .notes(text):
            return ItemListTextItem(presentationData: presentationData, text: .plain(text), sectionId: self.section)
        case let .apply(title):
            return ItemListActionItem(presentationData: presentationData, systemStyle: .glass, title: title, kind: .generic, alignment: .center, sectionId: self.section, style: .blocks, action: {
                apply()
            })
        }
    }
}

private func vgMakeImportDiffController(diff: VGSettingsImportDiff, menuContext: VGMenuContext) -> ViewController {
    let context = menuContext.context
    var dismissImpl: (() -> Void)?
    let apply: () -> Void = {
        VGSettingsStore.shared.applyImport(diff)
        dismissImpl?()
        menuContext.presentToast(VGStrings.Menu.Settings.importDone)
    }

    let signal = combineLatest(queue: .mainQueue(), context.sharedContext.presentationData, VGLocalization.shared.languageCodeSignal)
    |> map { presentationData, _ -> (ItemListControllerState, (ItemListNodeState, () -> Void)) in
        let storage = VGMenuStorage.shared
        var entries: [VGImportDiffEntry] = [.changesHeader(VGStrings.Menu.Settings.importChanges(count: diff.changes.count))]
        for (index, change) in diff.changes.enumerated() {
            var title = change.key
            if let row = storage.row(forSettingKey: change.key) {
                title = row.title()
                // A child of «Скрыть в сообщениях» is «Время» on its own: name its group too.
                if let groupId = storage.groupByChildId[row.id], let group = storage.rowsById[groupId] {
                    title = group.title() + " › " + title
                }
            }
            let scope: String?
            switch change.scope {
            case .account:
                scope = VGStrings.Menu.Settings.scopeAccount
            case .global, .appGroup:
                scope = nil
            }
            entries.append(.change(index: index, title: title, detail: "\(vgImportValueText(change.oldValue)) → \(vgImportValueText(change.newValue))", scope: scope))
        }
        var notes: [String] = []
        if !diff.skippedKeys.isEmpty {
            notes.append(VGStrings.Menu.Settings.importSkipped(count: diff.skippedKeys.count))
        }
        if !diff.unknownKeys.isEmpty {
            notes.append(VGStrings.Menu.Settings.importUnknown(count: diff.unknownKeys.count))
        }
        if !diff.unmatchedAccounts.isEmpty {
            notes.append(VGStrings.Menu.Settings.importUnmatchedAccounts(count: diff.unmatchedAccounts.count))
        }
        if !notes.isEmpty {
            entries.append(.notes(notes.joined(separator: "\n")))
        }
        entries.append(.apply(VGStrings.Menu.Settings.importApply))

        let controllerState = ItemListControllerState(presentationData: ItemListPresentationData(presentationData), title: .text(VGStrings.Menu.Settings.importTitle), leftNavigationButton: nil, rightNavigationButton: nil, backNavigationButton: ItemListBackButton(title: presentationData.strings.Common_Back), animateChanges: false)
        let listState = ItemListNodeState(presentationData: ItemListPresentationData(presentationData), entries: entries, style: .blocks, animateChanges: false)
        return (controllerState, (listState, apply))
    }

    let controller = ItemListController(context: context, state: signal)
    dismissImpl = { [weak controller] in
        if let navigationController = controller?.navigationController as? NavigationController {
            let _ = navigationController.popViewController(animated: true)
        }
    }
    return controller
}

// MARK: - Reset

private func vgConfirmResetAll(menuContext: VGMenuContext) {
    let presentationData = menuContext.presentationData
    menuContext.present(textAlertController(context: menuContext.context, title: VGStrings.Menu.Settings.resetTitle, text: VGStrings.Menu.Settings.resetText, actions: [
        TextAlertAction(type: .genericAction, title: presentationData.strings.Common_Cancel, action: {}),
        TextAlertAction(type: .destructiveAction, title: VGStrings.Menu.Settings.resetConfirm, action: {
            let store = VGSettingsStore.shared
            store.resetAll(accounts: store.registeredAccounts)
            menuContext.presentToast(VGStrings.Menu.Settings.resetDone)
        })
    ]))
}
