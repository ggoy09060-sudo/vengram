import Foundation
import UIKit
import UserNotifications
import Display
import SwiftSignalKit
import TelegramCore
import TelegramPresentationData
import AccountContext
import ContextUI
import AppBundle
import VGCore
import VGHooks
import VGSettingsUI
import VGFeaturesShared

/// Two additions from AstraGram to ghost mode: the mode on a schedule, and an alert when a chosen
/// person comes online.
enum VGGhostExtrasSettings {
    static let scheduleEnabled = VGSetting<Bool>("ghostMode.schedule.enabled", default: false)
    static let scheduleStart = VGSetting<String>("ghostMode.schedule.start", default: "23:00")
    static let scheduleEnd = VGSetting<String>("ghostMode.schedule.end", default: "08:00")
    /// Per account: the schedule turned the mode on and has to turn it off when the window closes.
    static let scheduleApplied = VGAccountSetting<Bool>("ghostMode.schedule.applied", default: false, flags: [.noExport])
    /// People (`PeerId.toInt64()`) whose coming online is announced with a local notification.
    static let onlineAlertPeers = VGAccountSetting<[Int64]>("ghostMode.onlineAlerts", default: [])

    static func declare() {
        let _ = VGGhostExtrasSettings.scheduleEnabled
        let _ = VGGhostExtrasSettings.scheduleStart
        let _ = VGGhostExtrasSettings.scheduleEnd
        let _ = VGGhostExtrasSettings.scheduleApplied
        let _ = VGGhostExtrasSettings.onlineAlertPeers
    }
}

// MARK: - Schedule

/// Ghost mode is on between the start and the end time and off after. A change made by hand inside the
/// window stays until the window ends: the schedule acts only when the window opens and when it closes.
enum VGGhostSchedule {
    private static var timer: Foundation.Timer?

    static func register() {
        VGLifecycleHooks.rootControllersDidLoad.register({ _, _ in
            VGGhostSchedule.start()
        })
        VGLifecycleHooks.applicationDidBecomeActive.register({
            VGGhostSchedule.start()
        })
        VGLifecycleHooks.applicationDidEnterBackground.register({
            VGGhostSchedule.timer?.invalidate()
            VGGhostSchedule.timer = nil
        })
    }

    static func minutes(_ value: String) -> Int {
        let parts = value.split(separator: ":")
        guard parts.count == 2, let hours = Int(parts[0]), let minutes = Int(parts[1]) else {
            return 0
        }
        return (hours % 24) * 60 + minutes % 60
    }

    static func isInWindow(now: Date, start: Int, end: Int) -> Bool {
        if start == end {
            return false
        }
        let components = Calendar.current.dateComponents([.hour, .minute], from: now)
        let minute = (components.hour ?? 0) * 60 + (components.minute ?? 0)
        if start < end {
            return minute >= start && minute < end
        }
        // The window crosses midnight.
        return minute >= start || minute < end
    }

    static func check() {
        let enabled = VGGhostExtrasSettings.scheduleEnabled.value
        let inWindow = enabled && VGGhostSchedule.isInWindow(now: Date(), start: VGGhostSchedule.minutes(VGGhostExtrasSettings.scheduleStart.value), end: VGGhostSchedule.minutes(VGGhostExtrasSettings.scheduleEnd.value))
        for account in VGSettingsStore.shared.registeredAccounts {
            let applied = VGGhostExtrasSettings.scheduleApplied.value(for: account)
            if inWindow && !applied {
                VGGhostExtrasSettings.scheduleApplied.set(true, for: account)
                VGGhostSettings.isEnabled.set(true, for: account)
            } else if !inWindow && applied {
                VGGhostExtrasSettings.scheduleApplied.set(false, for: account)
                if enabled {
                    VGGhostSettings.isEnabled.set(false, for: account)
                }
            }
        }
    }

    /// Checks now and every 30 seconds while the app is in front.
    static func start() {
        VGGhostSchedule.check()
        if VGGhostSchedule.timer != nil {
            return
        }
        VGGhostSchedule.timer = Foundation.Timer.scheduledTimer(withTimeInterval: 30.0, repeats: true, block: { _ in
            VGGhostSchedule.check()
        })
    }

    /// Every half hour of the day, for the two choice rows.
    static func timeOptions() -> [VGMenuChoiceOption] {
        var options: [VGMenuChoiceOption] = []
        for index in 0 ..< 48 {
            let value = String(format: "%02d:%02d", index / 2, (index % 2) * 30)
            options.append(VGMenuChoiceOption(value: value, title: { value }))
        }
        return options
    }

    static func registerMenu() {
        let section = VGMenuSectionID.privacyGhostMode
        VGMenuRegistry.register(VGMenuRow(id: "ghostMode.schedule", section: section, order: 500, title: { VGStrings.GhostMode.Schedule.toggle }, subtitle: { VGStrings.GhostMode.Schedule.toggleInfo }, kind: .toggle(.global(VGGhostExtrasSettings.scheduleEnabled)), searchKeywords: { [VGStrings.GhostMode.Schedule.keywords] }))
        VGMenuRegistry.register(VGMenuRow(id: "ghostMode.scheduleStart", section: section, order: 510, title: { VGStrings.GhostMode.Schedule.start }, kind: .choice(.global(VGGhostExtrasSettings.scheduleStart), options: VGGhostSchedule.timeOptions()), isVisible: { _ in VGGhostExtrasSettings.scheduleEnabled.value }))
        VGMenuRegistry.register(VGMenuRow(id: "ghostMode.scheduleEnd", section: section, order: 520, title: { VGStrings.GhostMode.Schedule.end }, kind: .choice(.global(VGGhostExtrasSettings.scheduleEnd), options: VGGhostSchedule.timeOptions()), isVisible: { _ in VGGhostExtrasSettings.scheduleEnabled.value }))
        VGMenuRegistry.register(VGMenuRow(id: "ghostMode.onlineAlerts", section: section, order: 600, title: { VGStrings.GhostMode.OnlineAlerts.row }, subtitle: { VGStrings.GhostMode.OnlineAlerts.rowInfo }, kind: .action({ menuContext in
            menuContext.presentToast(VGStrings.GhostMode.OnlineAlerts.rowInfo)
        }), searchKeywords: { [VGStrings.GhostMode.OnlineAlerts.keywords] }, label: { context in
            let count = VGGhostExtrasSettings.onlineAlertPeers.value(for: context.accountID).count
            return count == 0 ? "" : "\(count)"
        }))
    }
}

// MARK: - Online alerts

/// A local notification when one of the chosen people comes online. It uses only the presence Telegram
/// itself sends: someone who hides their last seen from you never shows as online and is never reported.
final class VGOnlineAlerts {
    static let shared = VGOnlineAlerts()

    private var disposables: [VGAccountID: Disposable] = [:]
    private var accounts: [VGAccountID: ObjectIdentifier] = [:]
    /// Whether each watched person was online at the last update, per account.
    private var wasOnline: [VGAccountID: [EnginePeer.Id: Bool]] = [:]

    static func register() {
        VGLifecycleHooks.rootControllersDidLoad.register({ context, _ in
            VGOnlineAlerts.shared.start(context: context)
        })
        VGLifecycleHooks.applicationDidBecomeActive.register({
            for context in VGGhostAccounts.shared.contexts {
                VGOnlineAlerts.shared.start(context: context)
            }
        })
        VGPeerInfoHooks.menuItems.register({ info in
            return VGOnlineAlerts.profileItems(info)
        }, order: 150)
    }

    private func start(context: AccountContext) {
        let account = context.account.id.gg
        if self.accounts[account] == ObjectIdentifier(context.account) {
            return
        }
        self.accounts[account] = ObjectIdentifier(context.account)
        self.disposables[account]?.dispose()
        self.wasOnline[account] = [:]

        let presences = VGGhostExtrasSettings.onlineAlertPeers.signal(for: account)
        |> map { ids -> [EnginePeer.Id] in
            return ids.map { EnginePeer.Id($0) }
        }
        |> distinctUntilChanged
        |> mapToSignal { ids -> Signal<[EnginePeer.Id: (EnginePeer.Presence?, EnginePeer?)], NoError> in
            if ids.isEmpty {
                return .single([:])
            }
            return context.engine.data.subscribe(
                EngineDataMap(ids.map(TelegramEngine.EngineData.Item.Peer.Presence.init(id:))),
                EngineDataMap(ids.map(TelegramEngine.EngineData.Item.Peer.Peer.init(id:)))
            )
            |> map { presences, peers -> [EnginePeer.Id: (EnginePeer.Presence?, EnginePeer?)] in
                var result: [EnginePeer.Id: (EnginePeer.Presence?, EnginePeer?)] = [:]
                for id in ids {
                    result[id] = (presences[id] ?? nil, peers[id] ?? nil)
                }
                return result
            }
        }
        self.disposables[account] = (presences
        |> deliverOnMainQueue).start(next: { [weak self, weak context] values in
            guard let self, let context else {
                return
            }
            let now = Int32(Date().timeIntervalSince1970)
            var previous = self.wasOnline[account] ?? [:]
            for (id, value) in values {
                var online = false
                if let presence = value.0, case let .present(until) = presence.status, until > now {
                    online = true
                }
                // The first value seen only records the state: opening the app is not «came online».
                if let was = previous[id], !was, online, let peer = value.1 {
                    VGOnlineAlerts.notify(context: context, peer: peer)
                }
                previous[id] = online
            }
            self.wasOnline[account] = previous.filter { values[$0.key] != nil }
        })
    }

    private static func notify(context: AccountContext, peer: EnginePeer) {
        let presentationData = context.sharedContext.currentPresentationData.with { $0 }
        let content = UNMutableNotificationContent()
        content.title = peer.displayTitle(strings: presentationData.strings, displayOrder: presentationData.nameDisplayOrder)
        content.body = VGStrings.GhostMode.OnlineAlerts.notificationBody
        content.sound = .default
        let request = UNNotificationRequest(identifier: "vengram.online.\(peer.id.toInt64()).\(Int(Date().timeIntervalSince1970))", content: content, trigger: nil)
        UNUserNotificationCenter.current().add(request, withCompletionHandler: nil)
    }

    private static func profileItems(_ info: VGPeerInfoContext) -> [ContextMenuItem] {
        guard !info.isSettings, case let .user(user) = info.peer, user.botInfo == nil, user.id != info.context.account.peerId else {
            return []
        }
        let context = info.context
        let account = context.account.id.gg
        let key = user.id.toInt64()
        let isWatched = VGGhostExtrasSettings.onlineAlertPeers.value(for: account).contains(key)
        return [.action(ContextMenuActionItem(text: isWatched ? VGStrings.GhostMode.OnlineAlerts.stop : VGStrings.GhostMode.OnlineAlerts.start, icon: { theme in
            return generateTintedImage(image: UIImage(bundleImageName: isWatched ? "Chat/Context Menu/Muted" : "Chat/Context Menu/Unmute"), color: theme.contextMenu.primaryColor)
        }, action: { _, f in
            f(.default)
            var peers = VGGhostExtrasSettings.onlineAlertPeers.value(for: account)
            if isWatched {
                peers.removeAll(where: { $0 == key })
            } else {
                peers.append(key)
                UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound], completionHandler: { _, _ in })
            }
            VGGhostExtrasSettings.onlineAlertPeers.set(peers, for: account)
            vgGhostToast(context: context, text: isWatched ? VGStrings.GhostMode.OnlineAlerts.stopped : VGStrings.GhostMode.OnlineAlerts.started)
        }))]
    }
}
