import Foundation
import UIKit
import Display
import AppBundle
import SwiftSignalKit
import Postbox
import TelegramCore
import AccountContext
import LocalizedPeerData
import ContextUI
import ItemListUI
import VGCore
import VGHooks
import VGSettingsUI

// Screens of the export: what to include (the choice is remembered), the progress with "Cancel",
// the result ("Save to Files", "Share ZIP", "Done" — the temporary tree is deleted
// after it was saved), and the list of exports left unfinished. Entry points: «…» of a profile and
// Messages › Chat export.

enum VGChatExportMenu {
    static let infoSection = VGMenuSectionID("messages.export.info")

    static func register() {
        VGMenuRegistry.register(VGMenuRow(
            id: "chatExport.chat",
            section: .main(of: .messagesExport),
            order: 100,
            title: { VGStrings.ChatExport.Menu.chat },
            subtitle: { VGStrings.ChatExport.Menu.chatInfo },
            icon: .bundle("Chat/Context Menu/Message"),
            kind: .action({ context in
                vgChatExportPickChat(context: context.context, push: { controller in
                    context.push(controller)
                })
            }),
            searchKeywords: { [VGStrings.ChatExport.Menu.keywords] }
        ))
        VGMenuRegistry.register(VGMenuRow(
            id: "chatExport.account",
            section: .main(of: .messagesExport),
            order: 200,
            title: { VGStrings.ChatExport.Menu.account },
            subtitle: { VGStrings.ChatExport.Menu.accountInfo },
            icon: .bundle("Chat/Context Menu/Archive"),
            kind: .action({ context in
                context.push(vgMakeChatExportSetupScreen(context: context.context, mode: .account, title: VGStrings.ChatExport.Setup.accountTitle))
            }),
            searchKeywords: { [VGStrings.ChatExport.Menu.keywords] }
        ))
        VGMenuRegistry.register(section: VGMenuSectionDescriptor(
            id: VGChatExportMenu.infoSection,
            screen: .tab(.messagesExport),
            order: 300,
            footer: { _ in VGStrings.ChatExport.Menu.footer }
        ))
        VGMenuRegistry.register(VGMenuRow(
            id: "chatExport.jobs",
            section: VGChatExportMenu.infoSection,
            order: 100,
            title: { VGStrings.ChatExport.Menu.jobs },
            subtitle: { VGStrings.ChatExport.Menu.jobsInfo },
            icon: .bundle("Chat/Context Menu/Download"),
            kind: .action({ context in
                if VGChatExportManager.shared.current != nil {
                    // The screen of the current export offers «Save to Files» and «Share ZIP» once it
                    // is done: the same check as before an export starts.
                    VGChatExportAuth.authenticate(reason: VGStrings.ChatExport.Jobs.authReason, completion: { success in
                        if success {
                            context.push(vgMakeChatExportProgressScreen(context: context.context))
                        }
                    })
                } else {
                    context.push(vgMakeChatExportJobsScreen(context: context.context))
                }
            }),
            searchKeywords: { [VGStrings.ChatExport.Menu.keywords] }
        ))

        VGPeerInfoHooks.menuItems.register({ peerInfo in
            if peerInfo.isSettings {
                return []
            }
            let context = peerInfo.context
            let peer = peerInfo.chatPeer ?? peerInfo.peer
            weak let controller = peerInfo.controller
            return [.action(ContextMenuActionItem(text: VGStrings.ChatExport.Menu.profileItem, icon: { theme in
                return generateTintedImage(image: UIImage(bundleImageName: "Chat/Context Menu/Download"), color: theme.contextMenu.primaryColor)
            }, action: { contextController, _ in
                contextController?.dismiss(completion: nil)
                let presentationData = context.sharedContext.currentPresentationData.with { $0 }
                let title = peer.displayTitle(strings: presentationData.strings, displayOrder: presentationData.nameDisplayOrder)
                controller?.push(vgMakeChatExportSetupScreen(context: context, mode: .chat(peer.id.vgKey), title: title))
            }))]
        })
    }
}

private func vgChatExportPickChat(context: AccountContext, push: @escaping (ViewController) -> Void) {
    let picker = context.sharedContext.makePeerSelectionController(PeerSelectionControllerParams(context: context, filter: [.doNotSearchMessages], hasContactSelector: false, title: VGStrings.ChatExport.Menu.chat))
    picker.peerSelected = { [weak picker] peer, _ in
        let presentationData = context.sharedContext.currentPresentationData.with { $0 }
        let title = peer.displayTitle(strings: presentationData.strings, displayOrder: presentationData.nameDisplayOrder)
        let setup = vgMakeChatExportSetupScreen(context: context, mode: .chat(peer.id.vgKey), title: title)
        if let navigationController = picker?.navigationController as? NavigationController {
            navigationController.replaceTopController(setup, animated: true)
        } else {
            push(setup)
        }
    }
    push(picker)
}

private func vgChatExportSizeLabel(_ value: String) -> String {
    if value == "0" {
        return VGStrings.ChatExport.Setup.sizeUnlimited
    }
    return VGStrings.ChatExport.Setup.sizeMegabytes(size: value)
}

private func vgChatExportErrorText(_ code: String?) -> String {
    switch code {
    case "noSpace":
        return VGStrings.ChatExport.Progress.errorNoSpace
    case "chatNotFound":
        return VGStrings.ChatExport.Progress.errorChatNotFound
    default:
        return VGStrings.ChatExport.Progress.errorWrite
    }
}

// MARK: - Setup

func vgMakeChatExportSetupScreen(context: AccountContext, mode: VGChatExportMode, title: String) -> ViewController {
    weak var controllerRef: ItemListController?

    let model = combineLatest(queue: .mainQueue(), VGSettingsStore.shared.revision, VGLocalization.shared.languageCodeSignal)
    |> map { _, _ -> VGPEScreenModel in
        var model = VGPEScreenModel(title: VGStrings.ChatExport.Setup.title)
        let options = VGChatExportSettings.currentOptions()

        model.sections.append([
            VGPERow(id: "target", kind: .header(VGStrings.ChatExport.Setup.target)),
            VGPERow(id: "targetName", kind: .info(title))
        ])

        let toggles: [(String, String, VGSetting<Bool>)] = [
            ("photos", VGStrings.ChatExport.Setup.photos, VGChatExportSettings.photos),
            ("videos", VGStrings.ChatExport.Setup.videos, VGChatExportSettings.videos),
            ("voice", VGStrings.ChatExport.Setup.voiceMessages, VGChatExportSettings.voiceMessages),
            ("round", VGStrings.ChatExport.Setup.videoMessages, VGChatExportSettings.videoMessages),
            ("stickers", VGStrings.ChatExport.Setup.stickers, VGChatExportSettings.stickers),
            ("gifs", VGStrings.ChatExport.Setup.gifs, VGChatExportSettings.gifs),
            ("files", VGStrings.ChatExport.Setup.files, VGChatExportSettings.files)
        ]
        var mediaRows: [VGPERow] = [VGPERow(id: "mediaHeader", kind: .header(VGStrings.ChatExport.Setup.mediaHeader))]
        for (id, label, setting) in toggles {
            mediaRows.append(VGPERow(id: id, kind: .check(title: label, subtitle: nil, checked: setting.value)))
            model.tap[id] = {
                setting.set(!setting.value)
            }
        }
        if options.includesMedia {
            mediaRows.append(VGPERow(id: "size", kind: .disclosure(title: VGStrings.ChatExport.Setup.sizeLimit, label: vgChatExportSizeLabel(VGChatExportSettings.sizeLimit.value), icon: nil, enabled: true)))
            model.tap["size"] = {
                vgPEPresentActionSheet(context: context, from: controllerRef, buttons: VGChatExportSettings.sizeLimitValues.map { value in
                    return (title: vgChatExportSizeLabel(value), isDestructive: false, action: {
                        VGChatExportSettings.sizeLimit.set(value)
                    })
                })
            }
        }
        mediaRows.append(VGPERow(id: "mediaFooter", kind: .footer(VGStrings.ChatExport.Setup.mediaFooter)))
        model.sections.append(mediaRows)

        let format = VGChatExportSettings.format.value
        model.sections.append([
            VGPERow(id: "formatHeader", kind: .header(VGStrings.ChatExport.Setup.formatHeader)),
            VGPERow(id: "formatHTML", kind: .check(title: VGStrings.ChatExport.Setup.formatHtml, subtitle: nil, checked: format == "html")),
            VGPERow(id: "formatJSON", kind: .check(title: VGStrings.ChatExport.Setup.formatJson, subtitle: nil, checked: format == "json")),
            VGPERow(id: "formatBoth", kind: .check(title: VGStrings.ChatExport.Setup.formatBoth, subtitle: nil, checked: format != "html" && format != "json"))
        ])
        model.tap["formatHTML"] = {
            VGChatExportSettings.format.set("html")
        }
        model.tap["formatJSON"] = {
            VGChatExportSettings.format.set("json")
        }
        model.tap["formatBoth"] = {
            VGChatExportSettings.format.set("both")
        }

        var startFooter = VGStrings.ChatExport.Setup.startFooter
        if case .account = mode {
            startFooter = VGStrings.ChatExport.Setup.accountFooter
        }
        if let free = VGChatExportJob.freeSpace() {
            startFooter += "\n" + VGStrings.ChatExport.Setup.freeSpace(size: VGChatExportFormat.fileSize(free))
        }
        model.sections.append([
            VGPERow(id: "start", kind: .action(title: VGStrings.ChatExport.Setup.start, destructive: false, enabled: true)),
            VGPERow(id: "startFooter", kind: .footer(startFooter))
        ])
        model.tap["start"] = {
            guard let controller = controllerRef else {
                return
            }
            if VGChatExportManager.shared.isBusy {
                vgPEPresentToast(context: context, from: controller, text: VGStrings.ChatExport.Setup.alreadyRunning)
                return
            }
            if let free = VGChatExportJob.freeSpace(), free < VGChatExportJob.minimumFreeSpace {
                vgPEPresentToast(context: context, from: controller, text: VGStrings.ChatExport.Progress.errorNoSpace)
                return
            }
            VGChatExportAuth.authenticate(reason: VGStrings.ChatExport.Setup.authReason, completion: { success in
                guard success, let controller = controllerRef else {
                    return
                }
                if VGChatExportManager.shared.start(context: context, mode: mode, title: title) {
                    if let navigationController = controller.navigationController as? NavigationController {
                        navigationController.replaceTopController(vgMakeChatExportProgressScreen(context: context), animated: true)
                    }
                } else {
                    vgPEPresentToast(context: context, from: controller, text: VGStrings.ChatExport.Setup.alreadyRunning)
                }
            })
        }
        return model
    }
    let controller = vgPEMakeListController(context: context, model: model)
    controllerRef = controller
    return controller
}

// MARK: - Progress and result

private final class VGChatExportPickerDelegate: NSObject, UIDocumentPickerDelegate {
    let completed: () -> Void

    init(completed: @escaping () -> Void) {
        self.completed = completed
    }

    func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
        self.completed()
    }
}

/// Keeps the document picker's delegate alive as long as the screen.
private final class VGChatExportDelegateHolder {
    var delegate: VGChatExportPickerDelegate?
}

private func vgPEPresentNative(_ controller: UIViewController, from presenter: ViewController?) {
    guard var top = presenter?.view.window?.rootViewController else {
        return
    }
    while let presented = top.presentedViewController {
        top = presented
    }
    if let popover = controller.popoverPresentationController {
        popover.sourceView = top.view
        popover.sourceRect = CGRect(x: top.view.bounds.midX, y: top.view.bounds.midY, width: 0.0, height: 0.0)
        popover.permittedArrowDirections = []
    }
    top.present(controller, animated: true)
}

func vgMakeChatExportProgressScreen(context: AccountContext) -> ViewController {
    weak var controllerRef: ItemListController?
    let pickerDelegate = VGChatExportDelegateHolder()
    let archiving = ValuePromise<Float?>(nil, ignoreRepeated: true)
    let archiveDisposable = MetaDisposable()

    let model = combineLatest(queue: .mainQueue(), VGChatExportManager.shared.progress, archiving.get(), VGLocalization.shared.languageCodeSignal)
    |> map { progress, archiveProgress, _ -> VGPEScreenModel in
        var model = VGPEScreenModel(title: VGStrings.ChatExport.Progress.title)
        guard let progress = progress, let job = VGChatExportManager.shared.current else {
            model.sections.append([VGPERow(id: "none", kind: .info(VGStrings.ChatExport.Progress.none))])
            return model
        }
        let jobId = progress.jobId

        var status: String
        switch progress.stage {
        case .planning:
            status = VGStrings.ChatExport.Progress.planning
        case .sections:
            status = VGStrings.ChatExport.Progress.sections
        case .chats:
            status = VGStrings.ChatExport.Progress.chat(index: "\(min(progress.chatIndex + 1, progress.chatCount))", count: progress.chatCount, name: progress.chatName ?? "")
        case .finished:
            status = VGStrings.ChatExport.Progress.finished
        case .failed:
            status = VGStrings.ChatExport.Progress.failed(reason: vgChatExportErrorText(progress.errorCode))
        }
        let stats = VGStrings.ChatExport.Progress.stats(messages: "\(progress.messages)", files: "\(progress.files)", size: VGChatExportFormat.fileSize(progress.bytes))
        model.sections.append([
            VGPERow(id: "header", kind: .header(progress.title)),
            VGPERow(id: "status", kind: .info(status + "\n" + stats))
        ])

        switch progress.stage {
        case .finished:
            var rows: [VGPERow] = [
                VGPERow(id: "saveFiles", kind: .action(title: VGStrings.ChatExport.Progress.saveToFiles, destructive: false, enabled: archiveProgress == nil)),
                VGPERow(id: "shareZip", kind: .action(title: archiveProgress.map { VGStrings.ChatExport.Progress.archiving(percent: "\(Int($0 * 100.0))") } ?? VGStrings.ChatExport.Progress.shareZip, destructive: false, enabled: archiveProgress == nil)),
                VGPERow(id: "done", kind: .action(title: VGStrings.ChatExport.Progress.done, destructive: true, enabled: true))
            ]
            rows.append(VGPERow(id: "doneFooter", kind: .footer(VGStrings.ChatExport.Progress.doneFooter)))
            model.sections.append(rows)
            let finish = {
                archiveDisposable.set(nil)
                VGChatExportManager.shared.discard(jobId: jobId)
                controllerRef?.dismiss()
            }
            model.tap["saveFiles"] = {
                let picker = UIDocumentPickerViewController(forExporting: [job.resultURL], asCopy: true)
                let delegate = VGChatExportPickerDelegate(completed: finish)
                pickerDelegate.delegate = delegate
                picker.delegate = delegate
                vgPEPresentNative(picker, from: controllerRef)
            }
            model.tap["shareZip"] = {
                archiving.set(0.0)
                archiveDisposable.set((VGChatExportManager.shared.archive(folder: job.resultURL)
                |> deliverOnMainQueue).start(next: { value, url in
                    archiving.set(url == nil && value < 1.0 ? value : nil)
                    if let url = url {
                        let activity = UIActivityViewController(activityItems: [url], applicationActivities: nil)
                        activity.completionWithItemsHandler = { _, completed, _, _ in
                            if completed {
                                finish()
                            }
                        }
                        vgPEPresentNative(activity, from: controllerRef)
                    } else if value >= 1.0, let controller = controllerRef {
                        vgPEPresentToast(context: context, from: controller, text: VGStrings.ChatExport.Progress.zipFailed)
                    }
                }))
            }
            model.tap["done"] = finish
        case .failed:
            model.sections.append([
                VGPERow(id: "retry", kind: .action(title: VGStrings.ChatExport.Progress.retry, destructive: false, enabled: true)),
                VGPERow(id: "delete", kind: .action(title: VGStrings.ChatExport.Progress.delete, destructive: true, enabled: true))
            ])
            model.tap["retry"] = {
                if let free = VGChatExportJob.freeSpace(), free < VGChatExportJob.minimumFreeSpace, let controller = controllerRef {
                    vgPEPresentToast(context: context, from: controller, text: VGStrings.ChatExport.Progress.errorNoSpace)
                    return
                }
                VGChatExportManager.shared.retry()
            }
            model.tap["delete"] = {
                VGChatExportManager.shared.discard(jobId: jobId)
                controllerRef?.dismiss()
            }
        case .planning, .sections, .chats:
            model.sections.append([
                VGPERow(id: "cancel", kind: .action(title: VGStrings.ChatExport.Progress.cancel, destructive: true, enabled: true)),
                VGPERow(id: "cancelFooter", kind: .footer(VGStrings.ChatExport.Progress.runningFooter))
            ])
            model.tap["cancel"] = {
                vgPEConfirmDestructive(context: context, from: controllerRef, title: VGStrings.ChatExport.Progress.cancelTitle, text: VGStrings.ChatExport.Progress.cancelText, confirm: VGStrings.ChatExport.Progress.cancel, action: {
                    VGChatExportManager.shared.cancel()
                    controllerRef?.dismiss()
                })
            }
        }
        return model
    }
    let controller = vgPEMakeListController(context: context, model: model)
    controllerRef = controller

    // The screen does not lock while it shows a running export.
    let idleDisposable = MetaDisposable()
    controller.didAppear = { _ in
        idleDisposable.set((VGChatExportManager.shared.progress
        |> deliverOnMainQueue).start(next: { progress in
            UIApplication.shared.isIdleTimerDisabled = progress?.isRunning == true
        }))
    }
    controller.didDisappear = { _ in
        idleDisposable.set(nil)
        UIApplication.shared.isIdleTimerDisabled = false
    }
    return controller
}

// MARK: - Unfinished exports

func vgMakeChatExportJobsScreen(context: AccountContext) -> ViewController {
    weak var controllerRef: ItemListController?
    let format = VGChatExportFormat(languageCode: VGLocalization.shared.languageCode)

    let model = combineLatest(queue: .mainQueue(), VGChatExportManager.shared.storedJobs(accountId: context.account.id.int64), VGLocalization.shared.languageCodeSignal)
    |> map { journals, _ -> VGPEScreenModel in
        var model = VGPEScreenModel(title: VGStrings.ChatExport.Jobs.title)
        var rows: [VGPERow] = [VGPERow(id: "header", kind: .header(VGStrings.ChatExport.Jobs.header))]
        if journals.isEmpty {
            rows.append(VGPERow(id: "empty", kind: .info(VGStrings.ChatExport.Jobs.empty)))
        }
        for journal in journals {
            let id = "job" + journal.id
            let state: String
            switch journal.stage {
            case .finished:
                state = VGStrings.ChatExport.Jobs.finished
            case .failed:
                state = vgChatExportErrorText(journal.errorCode)
            case .planning, .sections, .chats:
                state = VGStrings.ChatExport.Jobs.paused(index: "\(journal.chatIndex)", count: journal.chats.count)
            }
            rows.append(VGPERow(id: id, kind: .disclosure(title: journal.title, label: format.full(journal.createdAt) + " · " + state, icon: nil, enabled: true)))
            model.tap[id] = {
                var buttons: [(title: String, isDestructive: Bool, action: () -> Void)] = []
                if journal.stage != .finished {
                    buttons.append((title: VGStrings.ChatExport.Jobs.resume, isDestructive: false, action: {
                        VGChatExportAuth.authenticate(reason: VGStrings.ChatExport.Setup.authReason, completion: { success in
                            guard success, let controller = controllerRef else {
                                return
                            }
                            if VGChatExportManager.shared.resume(context: context, journal: journal) {
                                controller.push(vgMakeChatExportProgressScreen(context: context))
                            } else {
                                vgPEPresentToast(context: context, from: controller, text: VGStrings.ChatExport.Setup.alreadyRunning)
                            }
                        })
                    }))
                } else {
                    buttons.append((title: VGStrings.ChatExport.Jobs.open, isDestructive: false, action: {
                        // A finished export can be saved or shared from its screen: Face ID first, as
                        // before it was made.
                        VGChatExportAuth.authenticate(reason: VGStrings.ChatExport.Jobs.authReason, completion: { success in
                            guard success, let controller = controllerRef else {
                                return
                            }
                            if VGChatExportManager.shared.resume(context: context, journal: journal) {
                                controller.push(vgMakeChatExportProgressScreen(context: context))
                            }
                        })
                    }))
                }
                buttons.append((title: VGStrings.ChatExport.Jobs.delete, isDestructive: true, action: {
                    VGChatExportManager.shared.discard(jobId: journal.id)
                }))
                vgPEPresentActionSheet(context: context, from: controllerRef, title: journal.title, buttons: buttons)
            }
        }
        rows.append(VGPERow(id: "footer", kind: .footer(VGStrings.ChatExport.Jobs.footer)))
        model.sections.append(rows)
        return model
    }
    let controller = vgPEMakeListController(context: context, model: model)
    controllerRef = controller
    return controller
}
