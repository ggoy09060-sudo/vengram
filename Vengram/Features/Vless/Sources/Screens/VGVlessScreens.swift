import Foundation
import UIKit
import Display
import SwiftSignalKit
import TelegramCore
import TelegramPresentationData
import AccountContext
import AlertUI
import PresentationDataUtils
import VGCore
import VGFeaturesShared

// Screens of «VPN по подписке»: servers and subscriptions (status, choice, ping), a new
// subscription, a subscription's settings.

enum VGVlessText {
    static func status(_ status: VGVlessStatus) -> String {
        switch status {
        case .off:
            return VGStrings.Vless.Status.off
        case .notBundled:
            return VGStrings.Vless.Status.notBundled
        case .noServer:
            return VGStrings.Vless.Status.noServer
        case .starting:
            return VGStrings.Vless.Status.starting
        case let .running(serverName):
            return VGStrings.Vless.Status.running(server: serverName)
        case let .unreachable(serverName):
            return VGStrings.Vless.Status.unreachable(server: serverName)
        case let .failed(failure):
            switch failure {
            case .loadFailed:
                return VGStrings.Vless.Status.loadFailed
            case .configInvalid:
                return VGStrings.Vless.Status.configInvalid
            case .startFailed:
                return VGStrings.Vless.Status.startFailed
            }
        }
    }

    static func error(_ error: VGVlessFetchError) -> String {
        return VGVlessText.error(code: VGVlessController.errorCode(error))
    }

    static func error(code: String) -> String {
        if code.hasPrefix("http:") {
            return VGStrings.Vless.Error.http(code: String(code.dropFirst("http:".count)))
        }
        switch code {
        case "invalidURL":
            return VGStrings.Vless.Error.invalidURL
        case "tooLarge":
            return VGStrings.Vless.Error.tooLarge
        case "empty":
            return VGStrings.Vless.Error.empty
        default:
            return VGStrings.Vless.Error.network
        }
    }

    static func bytes(_ value: Int64) -> String {
        return ByteCountFormatter.string(fromByteCount: value, countStyle: .file)
    }

    static func date(_ timestamp: Double) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: VGLocalization.shared.languageCode)
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return formatter.string(from: Date(timeIntervalSince1970: timestamp))
    }

    static func interval(_ interval: VGVlessUpdateInterval) -> String {
        switch interval {
        case .provider:
            return VGStrings.Vless.Subscription.Interval.provider
        case .hours6:
            return VGStrings.Vless.Subscription.Interval.hours6
        case .hours12:
            return VGStrings.Vless.Subscription.Interval.hours12
        case .hours24:
            return VGStrings.Vless.Subscription.Interval.hours24
        case .manual:
            return VGStrings.Vless.Subscription.Interval.manual
        }
    }

    /// Usage, expiry, last refresh or its error — one info block under a subscription's header.
    static func subscriptionInfo(_ subscription: VGVlessSubscription) -> String {
        var lines: [String] = [VGStrings.Vless.Subscription.servers(count: subscription.servers.count)]
        if let usage = subscription.usage {
            let used = usage.upload + usage.download
            if usage.total > 0 {
                lines.append(VGStrings.Vless.Servers.usage(used: VGVlessText.bytes(used), total: VGVlessText.bytes(usage.total)))
            } else {
                lines.append(VGStrings.Vless.Servers.usageUnlimited(used: VGVlessText.bytes(used)))
            }
            if usage.expire > 0 {
                lines.append(VGStrings.Vless.Servers.expires(date: VGVlessText.date(Double(usage.expire))))
            }
        }
        if subscription.url == nil {
            lines.append(VGStrings.Vless.Servers.manual)
        } else if let error = subscription.lastError {
            lines.append(VGStrings.Vless.Error.lastRefresh(reason: VGVlessText.error(code: error)))
        } else if subscription.updatedAt > 0 {
            lines.append(VGStrings.Vless.Servers.updated(date: VGVlessText.date(subscription.updatedAt)))
        }
        return lines.joined(separator: "\n")
    }
}

func vgVlessMakeServersController(context: AccountContext) -> ViewController {
    VGVlessController.shared.attach(context: context)
    weak var weakController: ViewController?
    let push: (ViewController) -> Void = { controller in
        (weakController?.navigationController as? NavigationController)?.pushViewController(controller)
    }

    let model = combineLatest(queue: .mainQueue(),
        VGVlessStore.shared.subscriptionsSignal,
        VGVlessController.shared.status,
        VGVlessController.shared.pingResults,
        VGVlessController.shared.traffic(),
        VGSettingsStore.shared.revision,
        VGLocalization.shared.languageCodeSignal
    )
    |> map { subscriptions, status, pings, traffic, _, _ -> VGVlessScreenModel in
        var model = VGVlessScreenModel(title: VGStrings.Vless.Servers.title)
        let selectedId = VGVlessSettings.selectedServer.value

        var statusRows: [VGVlessRow] = [VGVlessRow(id: "status.header", kind: .header(VGStrings.Vless.Status.title))]
        // The same switch as in the menu: this screen is also reached from Telegram's proxy screen.
        let enabled = VGVlessSettings.enabled.value
        let canSwitch = enabled || (VGXrayCore.isBundled && !selectedId.isEmpty)
        statusRows.append(VGVlessRow(id: "status.enabled", kind: .toggle(title: VGStrings.Vless.Menu.enable, value: enabled, enabled: canSwitch)))
        model.toggle["status.enabled"] = { value in
            VGVlessSettings.enabled.set(value)
        }
        var statusText = VGVlessText.status(status)
        if let traffic {
            statusText += "\n" + VGStrings.Vless.Status.traffic(up: VGVlessText.bytes(traffic.uplink), down: VGVlessText.bytes(traffic.downlink))
        }
        if !selectedId.isEmpty && VGVlessStore.shared.server(id: selectedId) == nil, case let .running(serverName) = status {
            statusText += "\n" + VGStrings.Vless.Servers.removed(server: serverName)
        }
        statusRows.append(VGVlessRow(id: "status.text", kind: .info(statusText)))
        model.sections.append(statusRows)

        var actions: [VGVlessRow] = [VGVlessRow(id: "action.add", kind: .action(title: VGStrings.Vless.Servers.add, destructive: false, enabled: true))]
        model.tap["action.add"] = {
            push(vgVlessMakeAddController(context: context))
        }
        if !subscriptions.isEmpty {
            actions.append(VGVlessRow(id: "action.ping", kind: .action(title: VGStrings.Vless.Servers.ping, destructive: false, enabled: true)))
            model.tap["action.ping"] = {
                VGVlessController.shared.pingAll()
            }
            if subscriptions.contains(where: { $0.url != nil }) {
                actions.append(VGVlessRow(id: "action.refresh", kind: .action(title: VGStrings.Vless.Servers.refreshAll, destructive: false, enabled: true)))
                model.tap["action.refresh"] = {
                    for subscription in VGVlessStore.shared.subscriptions where subscription.url != nil {
                        let _ = VGVlessController.shared.refresh(subscriptionId: subscription.id).start()
                    }
                }
            }
        } else {
            actions.append(VGVlessRow(id: "action.empty", kind: .footer(VGStrings.Vless.Servers.empty)))
        }
        model.sections.append(actions)

        for subscription in subscriptions {
            var rows: [VGVlessRow] = [VGVlessRow(id: "sub.\(subscription.id).header", kind: .header(subscription.name.isEmpty ? VGStrings.Vless.Subscription.title : subscription.name))]
            for server in subscription.servers {
                let rowId = "server.\(subscription.id).\(server.id)"
                var label = ""
                if let ping = pings[server.id] {
                    label = ping >= 0 ? VGStrings.Vless.Servers.pingMs(ms: String(ping)) : VGStrings.Vless.Servers.pingFailed
                }
                rows.append(VGVlessRow(id: rowId, kind: .check(title: server.name, label: label, checked: server.id == selectedId)))
                let serverId = server.id
                model.tap[rowId] = {
                    VGVlessSettings.selectedServer.set(serverId)
                }
            }
            let settingsId = "sub.\(subscription.id).settings"
            rows.append(VGVlessRow(id: settingsId, kind: .disclosure(title: VGStrings.Vless.Servers.settings, label: "")))
            let subscriptionId = subscription.id
            model.tap[settingsId] = {
                push(vgVlessMakeSubscriptionController(context: context, subscriptionId: subscriptionId))
            }
            rows.append(VGVlessRow(id: "sub.\(subscription.id).info", kind: .footer(VGVlessText.subscriptionInfo(subscription))))
            model.sections.append(rows)
        }
        return model
    }
    let controller = vgVlessMakeListController(context: context, model: model)
    weakController = controller
    return controller
}

func vgVlessMakeAddController(context: AccountContext) -> ViewController {
    weak var weakController: ViewController?
    struct State: Equatable {
        var link = ""
        var name = ""
        var loading = false
        var error: String?
    }
    let state = ValuePromise(State(), ignoreRepeated: true)
    let stateValue = Atomic(value: State())
    let update: ((inout State) -> Void) -> Void = { f in
        state.set(stateValue.modify { current in
            var current = current
            f(&current)
            return current
        })
    }
    let addDisposable = MetaDisposable()

    let model = combineLatest(queue: .mainQueue(), state.get(), VGLocalization.shared.languageCodeSignal)
    |> map { state, _ -> VGVlessScreenModel in
        var model = VGVlessScreenModel(title: VGStrings.Vless.Add.title)
        model.sections.append([
            VGVlessRow(id: "link.header", kind: .header(VGStrings.Vless.Add.linkHeader)),
            VGVlessRow(id: "link", kind: .multilineInput(text: state.link, placeholder: VGStrings.Vless.Add.linkPlaceholder)),
            VGVlessRow(id: "link.footer", kind: .footer(VGStrings.Vless.Add.linkFooter))
        ])
        model.sections.append([
            VGVlessRow(id: "name.header", kind: .header(VGStrings.Vless.Add.nameHeader)),
            VGVlessRow(id: "name", kind: .input(text: state.name, placeholder: VGStrings.Vless.Add.namePlaceholder))
        ])
        var actionRows: [VGVlessRow] = [VGVlessRow(id: "add", kind: .action(title: state.loading ? VGStrings.Vless.Add.adding : VGStrings.Vless.Add.add, destructive: false, enabled: !state.loading && !state.link.isEmpty))]
        if let error = state.error {
            actionRows.append(VGVlessRow(id: "error", kind: .footer(VGStrings.Vless.Add.failed(reason: error))))
        }
        model.sections.append(actionRows)
        model.text["link"] = { value in
            update { $0.link = value }
        }
        model.text["name"] = { value in
            update { $0.name = value }
        }
        model.tap["add"] = {
            let current = stateValue.with { $0 }
            if current.loading || current.link.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                return
            }
            update {
                $0.loading = true
                $0.error = nil
            }
            addDisposable.set((VGVlessController.shared.addSubscription(input: current.link, name: current.name)
            |> deliverOnMainQueue).start(next: { subscription in
                if VGVlessSettings.selectedServer.value.isEmpty, let first = subscription.servers.first {
                    VGVlessSettings.selectedServer.set(first.id)
                }
                weakController?.dismiss()
            }, error: { error in
                update {
                    $0.loading = false
                    $0.error = VGVlessText.error(error)
                }
            }))
        }
        return model
    }
    let controller = vgVlessMakeListController(context: context, model: model)
    controller.navigationPresentation = .modal
    weakController = controller
    return controller
}

func vgVlessMakeSubscriptionController(context: AccountContext, subscriptionId: String) -> ViewController {
    weak var weakController: ViewController?
    // Text edits stay in the screen until «Готово»: no write per keystroke.
    let draftName = Atomic<String?>(value: nil)
    let draftURL = Atomic<String?>(value: nil)
    let refreshDisposable = MetaDisposable()

    let model = combineLatest(queue: .mainQueue(), VGVlessStore.shared.subscriptionsSignal, VGLocalization.shared.languageCodeSignal)
    |> map { subscriptions, _ -> VGVlessScreenModel in
        var model = VGVlessScreenModel(title: VGStrings.Vless.Subscription.title)
        guard let subscription = subscriptions.first(where: { $0.id == subscriptionId }) else {
            return model
        }
        model.sections.append([
            VGVlessRow(id: "name.header", kind: .header(VGStrings.Vless.Subscription.nameHeader)),
            VGVlessRow(id: "name", kind: .input(text: draftName.with { $0 } ?? subscription.name, placeholder: VGStrings.Vless.Add.namePlaceholder))
        ])
        model.text["name"] = { value in
            let _ = draftName.swap(value)
        }
        if let url = subscription.url {
            model.sections.append([
                VGVlessRow(id: "url.header", kind: .header(VGStrings.Vless.Subscription.urlHeader)),
                VGVlessRow(id: "url", kind: .multilineInput(text: draftURL.with { $0 } ?? url, placeholder: VGStrings.Vless.Add.linkPlaceholder))
            ])
            model.text["url"] = { value in
                let _ = draftURL.swap(value)
            }
            var intervalRows: [VGVlessRow] = [VGVlessRow(id: "interval.header", kind: .header(VGStrings.Vless.Subscription.intervalHeader))]
            for interval in VGVlessUpdateInterval.allCases {
                let rowId = "interval.\(interval.rawValue)"
                intervalRows.append(VGVlessRow(id: rowId, kind: .check(title: VGVlessText.interval(interval), label: "", checked: subscription.updateInterval == interval)))
                model.tap[rowId] = {
                    VGVlessController.shared.updateSubscription(id: subscriptionId, { $0.updateInterval = interval })
                }
            }
            intervalRows.append(VGVlessRow(id: "interval.footer", kind: .footer(VGStrings.Vless.Subscription.intervalFooter)))
            model.sections.append(intervalRows)
            model.sections.append([VGVlessRow(id: "refresh", kind: .action(title: VGStrings.Vless.Subscription.refresh, destructive: false, enabled: true))])
            model.tap["refresh"] = {
                refreshDisposable.set(VGVlessController.shared.refresh(subscriptionId: subscriptionId).start())
            }
        }
        model.sections.append([
            VGVlessRow(id: "delete", kind: .action(title: VGStrings.Vless.Subscription.delete, destructive: true, enabled: true)),
            VGVlessRow(id: "info", kind: .footer(VGVlessText.subscriptionInfo(subscription)))
        ])
        let name = subscription.name
        model.tap["delete"] = {
            let presentationData = context.sharedContext.currentPresentationData.with { $0 }
            let alert = textAlertController(context: context, title: nil, text: VGStrings.Vless.Subscription.deleteConfirm(name: name), actions: [
                TextAlertAction(type: .genericAction, title: presentationData.strings.Common_Cancel, action: {}),
                TextAlertAction(type: .destructiveAction, title: VGStrings.Vless.Subscription.delete, action: {
                    VGVlessController.shared.removeSubscription(id: subscriptionId)
                    let _ = weakController?.navigationController?.popViewController(animated: true)
                })
            ])
            weakController?.present(alert, in: .window(.root))
        }
        model.rightButton = (VGStrings.Vless.Subscription.save, {
            let name = draftName.swap(nil)
            let url = draftURL.swap(nil)
            var urlChanged = false
            VGVlessController.shared.updateSubscription(id: subscriptionId, { subscription in
                if let name {
                    subscription.name = name.trimmingCharacters(in: .whitespacesAndNewlines)
                }
                if let url, subscription.url != nil {
                    let trimmed = url.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !trimmed.isEmpty && trimmed != subscription.url {
                        subscription.url = trimmed
                        subscription.lastError = nil
                        urlChanged = true
                    }
                }
            })
            if urlChanged {
                refreshDisposable.set(VGVlessController.shared.refresh(subscriptionId: subscriptionId).start())
            }
            let _ = weakController?.navigationController?.popViewController(animated: true)
        })
        return model
    }
    let controller = vgVlessMakeListController(context: context, model: model)
    weakController = controller
    return controller
}
