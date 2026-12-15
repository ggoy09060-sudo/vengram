import Foundation
import Display
import SwiftSignalKit
import TelegramCore
import AccountContext
import VGCore
import VGHooks
import VGSettingsUI
import VGFeaturesShared

/// One change of a contact's profile, seen by this device (from TGExtra's «Profiles» log).
struct VGProfileChange: Codable, Equatable, VGSettingValue {
    enum Kind: String, Codable {
        case name
        case username
        case photo
    }
    var peerId: Int64
    var kind: Kind
    var old: String
    var new: String
    var date: Int32
}

/// What was last seen of each contact: name, @username, photo.
private struct VGProfileSnapshot: Codable, Equatable, VGSettingValue {
    var name: String
    var username: String
    var photo: String
}

/// «Журнал профилей»: when a contact changes their name, @username or photo, the change is written to
/// a local log. Only what Telegram shows this account is compared; nothing is fetched separately.
enum VGProfileLog {
    static let enabled = VGSetting<Bool>("profileLog.enabled", default: false)
    static let entries = VGAccountSetting<[VGProfileChange]>("profileLog.entries", default: [], flags: [.noExport])
    fileprivate static let snapshots = VGAccountSetting<[String: VGProfileSnapshot]>("profileLog.snapshots", default: [:], flags: [.noExport])
    private static var disposables: [VGAccountID: Disposable] = [:]
    static let tab = VGMenuTabID("chats.profileLog")

    static func register() {
        let _ = VGProfileLog.enabled
        let _ = VGProfileLog.entries
        let _ = VGProfileLog.snapshots
        VGLifecycleHooks.rootControllersDidLoad.register({ context, _ in
            VGProfileLog.start(context: context)
        })
        VGMenuRegistry.register(VGMenuRow(id: "chats.profileLog", section: .messagesChats, order: 1150, title: { VGStrings.Tools.ProfileLog.toggle }, subtitle: { VGStrings.Tools.ProfileLog.toggleInfo }, kind: .toggle(.global(VGProfileLog.enabled)), searchKeywords: { [VGStrings.Tools.ProfileLog.keywords] }))
        VGMenuRegistry.register(tab: VGMenuTabDescriptor(id: VGProfileLog.tab, parent: .category(.messages), title: { VGStrings.Tools.ProfileLog.title }, makeScreen: { menuContext in
            return vgMakeProfileLogScreen(menuContext: menuContext)
        }))
        VGMenuRegistry.register(VGMenuRow(id: "chats.profileLogOpen", section: .messagesChats, order: 1160, title: { VGStrings.Tools.ProfileLog.title }, kind: .tab(VGProfileLog.tab), isVisible: { _ in VGProfileLog.enabled.value }, label: { context in
            let count = VGProfileLog.entries.value(for: context.accountID).count
            return count == 0 ? "" : "\(count)"
        }))
    }

    private static func start(context: AccountContext) {
        let account = context.account.id.gg
        VGProfileLog.disposables[account]?.dispose()
        VGProfileLog.disposables[account] = (context.engine.data.subscribe(TelegramEngine.EngineData.Item.Contacts.List(includePresences: false))
        |> deliverOnMainQueue).start(next: { list in
            guard VGProfileLog.enabled.value else {
                return
            }
            VGProfileLog.compare(list.peers, account: account)
        })
    }

    private static func compare(_ peers: [EnginePeer], account: VGAccountID) {
        var snapshots = VGProfileLog.snapshots.value(for: account)
        var entries = VGProfileLog.entries.value(for: account)
        let isFirstRun = snapshots.isEmpty
        let now = Int32(Date().timeIntervalSince1970)
        var changed = false
        for peer in peers {
            guard case .user = peer else {
                continue
            }
            let key = String(peer.id.toInt64())
            let current = VGProfileSnapshot(name: peer.debugDisplayTitle, username: peer.addressName ?? "", photo: peer.smallProfileImage?.resource.id.stringRepresentation ?? "")
            if let previous = snapshots[key], previous != current, !isFirstRun {
                if previous.name != current.name {
                    entries.append(VGProfileChange(peerId: peer.id.toInt64(), kind: .name, old: previous.name, new: current.name, date: now))
                }
                if previous.username != current.username {
                    entries.append(VGProfileChange(peerId: peer.id.toInt64(), kind: .username, old: previous.username, new: current.username, date: now))
                }
                if previous.photo != current.photo {
                    entries.append(VGProfileChange(peerId: peer.id.toInt64(), kind: .photo, old: "", new: "", date: now))
                }
            }
            if snapshots[key] != current {
                snapshots[key] = current
                changed = true
            }
        }
        if changed {
            if entries.count > 500 {
                entries.removeFirst(entries.count - 500)
            }
            VGProfileLog.snapshots.set(snapshots, for: account)
            VGProfileLog.entries.set(entries, for: account)
        }
    }

    static func describe(_ entry: VGProfileChange) -> String {
        switch entry.kind {
        case .name:
            return VGStrings.Tools.ProfileLog.name(old: entry.old, new: entry.new)
        case .username:
            return VGStrings.Tools.ProfileLog.username(old: entry.old.isEmpty ? "—" : "@" + entry.old, new: entry.new.isEmpty ? "—" : "@" + entry.new)
        case .photo:
            return VGStrings.Tools.ProfileLog.photo
        }
    }
}

func vgMakeProfileLogScreen(menuContext: VGMenuContext) -> ViewController {
    let context = menuContext.context
    let account = menuContext.accountID
    let formatter = DateFormatter()
    formatter.dateStyle = .short
    formatter.timeStyle = .short
    return vgMakeEditableListScreen(context: context, content: {
        let items = VGProfileLog.entries.value(for: account).enumerated().reversed().map { index, entry -> VGEditableListItem in
            return VGEditableListItem(id: "\(index)", title: VGProfileLog.describe(entry), label: formatter.string(from: Date(timeIntervalSince1970: Double(entry.date))))
        }
        return VGEditableListContent(title: VGStrings.Tools.ProfileLog.title, addTitle: nil, emptyText: VGStrings.Tools.ProfileLog.empty, footer: VGStrings.Tools.ProfileLog.footer, items: Array(items))
    }, add: nil, select: { _ in
        vgPresentActionSheet(context: context, title: nil, actions: [
            (VGStrings.Tools.ProfileLog.clear, true, {
                VGProfileLog.entries.set([], for: account)
            })
        ], present: { menuContext.present($0) })
    })
}
