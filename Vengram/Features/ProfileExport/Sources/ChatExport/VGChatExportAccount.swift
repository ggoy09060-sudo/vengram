import Foundation
import SwiftSignalKit
import Postbox
import TelegramCore
import AccountContext
import VGCore

// The account part of a full export: personal information, profile photos, contacts, frequent
// contacts, sessions, web sessions, own stories, and the list of chats (main list and archive, all
// of them — the chat lists are loaded to the end first, there is no 5000 limit).

struct VGChatExportAccountData {
    var peer: EnginePeer?
    var about: String?
    var contacts: [EnginePeer] = []
    var frequent: [EnginePeer] = []
    var sessions: [RecentAccountSession] = []
    var webSessions: [WebAuthorization] = []
    var webSessionPeers: [EnginePeer.Id: EnginePeer] = [:]
    var photos: [TelegramPeerPhoto] = []
    var stories: [EngineStoryItem] = []
}

enum VGChatExportAccount {
    static let sectionTimeout: Double = 60.0
    static let storyLimit = 3000

    /// Every chat of the main list and the archive. The views stay open until both lists have no
    /// holes left (the account's chat list hole manager loads them), or until nothing has changed
    /// for a minute.
    static func chatPeers(postbox: Postbox, queue: Queue) -> Signal<[Peer], NoError> {
        let groups: [PeerGroupId] = [.root, Namespaces.PeerGroup.archive]
        let views = combineLatest(groups.map { groupId -> Signal<Int, NoError> in
            return postbox.tailChatListView(groupId: groupId, count: 100000, summaryComponents: ChatListEntrySummaryComponents())
            |> map { view, _ -> Int in
                return view.entries.count
            }
        })
        let holesLeft = views
        |> mapToSignal { _ -> Signal<Bool, NoError> in
            return postbox.transaction { transaction -> Bool in
                for groupId in groups {
                    if !transaction.allChatListHoles(groupId: groupId).isEmpty {
                        return true
                    }
                }
                return false
            }
        }
        let loaded = holesLeft
        |> filter { !$0 }
        |> take(1)
        |> timeout(VGChatExportAccount.sectionTimeout * 5.0, queue: queue, alternate: .single(true))
        return loaded
        |> mapToSignal { _ -> Signal<[Peer], NoError> in
            return postbox.transaction { transaction -> [Peer] in
                var result: [Peer] = []
                var seen = Set<PeerId>()
                for groupId in groups {
                    for peer in transaction.getChatListPeers(groupId: groupId, filterPredicate: nil, additionalFilter: nil) {
                        if seen.insert(peer.id).inserted {
                            result.append(peer)
                        }
                    }
                }
                return result
            }
        }
    }

    static func collect(context: AccountContext, queue: Queue) -> Signal<VGChatExportAccountData, NoError> {
        let engine = context.engine
        let accountPeerId = context.account.peerId

        let personal = engine.data.get(
            TelegramEngine.EngineData.Item.Peer.Peer(id: accountPeerId),
            TelegramEngine.EngineData.Item.Peer.AboutText(id: accountPeerId)
        )
        let contacts = engine.data.get(TelegramEngine.EngineData.Item.Contacts.List(includePresences: false))
        |> map { list -> [EnginePeer] in
            return list.peers
        }
        let frequent = engine.data.get(TelegramEngine.EngineData.Item.Contacts.Top())
        |> mapToSignal { ids -> Signal<[EnginePeer], NoError> in
            return engine.data.get(EngineDataMap(ids.map(TelegramEngine.EngineData.Item.Peer.Peer.init(id:))))
            |> map { peers -> [EnginePeer] in
                return ids.compactMap { peers[$0] ?? nil }
            }
        }
        let sessionsContext = engine.privacy.activeSessions()
        let sessions = sessionsContext.state
        |> filter { !$0.isLoadingMore }
        |> take(1)
        |> map { state -> [RecentAccountSession] in
            let _ = sessionsContext
            return state.sessions
        }
        |> timeout(VGChatExportAccount.sectionTimeout, queue: queue, alternate: .single([]))
        let webSessionsContext = engine.privacy.webSessions()
        let webSessions = webSessionsContext.state
        |> filter { !$0.isLoadingMore }
        |> take(1)
        |> map { state -> ([WebAuthorization], [EnginePeer.Id: EnginePeer]) in
            let _ = webSessionsContext
            return (state.sessions, state.peers)
        }
        |> timeout(VGChatExportAccount.sectionTimeout, queue: queue, alternate: .single(([], [:])))
        let photos = engine.peers.requestPeerPhotos(peerId: accountPeerId)
        |> take(1)
        |> timeout(VGChatExportAccount.sectionTimeout, queue: queue, alternate: .single([]))
        let stories = VGChatExportAccount.ownStories(context: context, queue: queue)

        return combineLatest(personal, contacts, frequent, sessions, webSessions, photos, stories)
        |> take(1)
        |> map { personal, contacts, frequent, sessions, webSessions, photos, stories -> VGChatExportAccountData in
            var data = VGChatExportAccountData()
            data.peer = personal.0
            data.about = personal.1.knownValue ?? nil
            data.contacts = contacts
            data.frequent = frequent
            data.sessions = sessions
            data.webSessions = webSessions.0
            data.webSessionPeers = webSessions.1
            data.photos = photos
            data.stories = stories
            return data
        }
    }

    /// The account's own stories (the archive holds all of them), page by page up to a limit.
    private static func ownStories(context: AccountContext, queue: Queue) -> Signal<[EngineStoryItem], NoError> {
        return Signal { subscriber in
            let listContext = PeerStoryListContext(account: context.account, peerId: context.account.peerId, isArchived: true, folderId: nil)
            var requested = 0
            let disposable = (listContext.state
            |> deliverOn(queue)).start(next: { state in
                if state.isLoading {
                    return
                }
                if state.loadMoreToken != nil && state.items.count < VGChatExportAccount.storyLimit && requested < 200 {
                    requested += 1
                    listContext.loadMore()
                    return
                }
                subscriber.putNext(state.items.map { $0.storyItem })
                subscriber.putCompletion()
            })
            return ActionDisposable {
                disposable.dispose()
                let _ = listContext
            }
        }
        |> timeout(VGChatExportAccount.sectionTimeout * 3.0, queue: queue, alternate: .single([]))
    }

    // MARK: - Writing

    private static func userName(_ peer: EnginePeer) -> (first: String, last: String) {
        if case let .user(user) = peer {
            return (user.firstName ?? "", user.lastName ?? "")
        }
        return (peer.debugDisplayTitle, "")
    }

    private static func phone(_ peer: EnginePeer) -> String? {
        if case let .user(user) = peer, let phone = user.phone, !phone.isEmpty {
            return "+" + phone
        }
        return nil
    }

    /// The JSON members before `"chats"` (no surrounding braces), with the files they refer to.
    static func jsonSections(_ data: VGChatExportAccountData, photoPaths: [String?], storyPaths: [String?], format: VGChatExportFormat) -> String {
        var parts: [String] = []
        parts.append("\"about\":\(VGChatExportJSON.string(VGStrings.ChatExport.Output.about))")
        if let peer = data.peer {
            let name = VGChatExportAccount.userName(peer)
            parts.append("\"personal_information\":" + VGChatExportJSON.object([
                ("user_id", "\(peer.id.id._internalGetInt64Value())"),
                ("first_name", VGChatExportJSON.string(name.first)),
                ("last_name", VGChatExportJSON.string(name.last)),
                ("phone_number", VGChatExportAccount.phone(peer).map(VGChatExportJSON.string)),
                ("username", peer.addressName.map { VGChatExportJSON.string("@" + $0) }),
                ("bio", data.about.map(VGChatExportJSON.string))
            ]))
        }
        var photoObjects: [String] = []
        for (index, photo) in data.photos.enumerated() {
            let path = index < photoPaths.count ? photoPaths[index] : nil
            photoObjects.append(VGChatExportJSON.object([
                ("date", VGChatExportJSON.string(format.iso(photo.date))),
                ("date_unixtime", VGChatExportJSON.string("\(photo.date)")),
                ("photo", VGChatExportJSON.string(path ?? VGChatExportJSON.notIncluded))
            ]))
        }
        parts.append("\"profile_pictures\":[" + photoObjects.joined(separator: ",") + "]")
        parts.append("\"contacts\":" + VGChatExportJSON.section(about: VGStrings.ChatExport.Output.contactsAbout, objects: data.contacts.map { peer in
            let name = VGChatExportAccount.userName(peer)
            return VGChatExportJSON.object([
                ("user_id", "\(peer.id.id._internalGetInt64Value())"),
                ("first_name", VGChatExportJSON.string(name.first)),
                ("last_name", VGChatExportJSON.string(name.last)),
                ("phone_number", VGChatExportJSON.string(VGChatExportAccount.phone(peer) ?? ""))
            ])
        }))
        parts.append("\"frequent_contacts\":" + VGChatExportJSON.section(about: VGStrings.ChatExport.Output.frequentAbout, objects: data.frequent.map { peer in
            var type = "user"
            if case let .channel(channel) = peer {
                if case .broadcast = channel.info {
                    type = "public_channel"
                } else {
                    type = "public_supergroup"
                }
            } else if case .legacyGroup = peer {
                type = "private_group"
            }
            return VGChatExportJSON.object([
                ("id", "\(peer.id.id._internalGetInt64Value())"),
                ("category", "\"people\""),
                ("type", VGChatExportJSON.string(type)),
                ("name", VGChatExportJSON.string(peer.debugDisplayTitle)),
                ("rating", "0")
            ])
        }))
        parts.append("\"sessions\":" + VGChatExportJSON.section(about: VGStrings.ChatExport.Output.sessionsAbout, objects: data.sessions.map { session in
            return VGChatExportJSON.object([
                ("last_active", VGChatExportJSON.string(format.iso(session.activityDate))),
                ("last_active_unixtime", VGChatExportJSON.string("\(session.activityDate)")),
                ("last_ip", VGChatExportJSON.string(session.ip)),
                ("last_country", VGChatExportJSON.string(session.country)),
                ("last_region", VGChatExportJSON.string(session.region)),
                ("application_name", VGChatExportJSON.string(session.appName)),
                ("application_version", VGChatExportJSON.string(session.appVersion)),
                ("device_model", VGChatExportJSON.string(session.deviceModel)),
                ("platform", VGChatExportJSON.string(session.platform)),
                ("system_version", VGChatExportJSON.string(session.systemVersion)),
                ("created", VGChatExportJSON.string(format.iso(session.creationDate))),
                ("created_unixtime", VGChatExportJSON.string("\(session.creationDate)"))
            ])
        }))
        parts.append("\"web_sessions\":" + VGChatExportJSON.section(about: VGStrings.ChatExport.Output.webSessionsAbout, objects: data.webSessions.map { session in
            let bot = data.webSessionPeers[session.botId]?.addressName.map { "@" + $0 }
            return VGChatExportJSON.object([
                ("last_active", VGChatExportJSON.string(format.iso(session.dateActive))),
                ("last_active_unixtime", VGChatExportJSON.string("\(session.dateActive)")),
                ("last_ip", VGChatExportJSON.string(session.ip)),
                ("last_region", VGChatExportJSON.string(session.region)),
                ("bot_username", bot.map(VGChatExportJSON.string)),
                ("domain_name", VGChatExportJSON.string(session.domain)),
                ("browser", VGChatExportJSON.string(session.browser)),
                ("platform", VGChatExportJSON.string(session.platform)),
                ("created", VGChatExportJSON.string(format.iso(session.dateCreated))),
                ("created_unixtime", VGChatExportJSON.string("\(session.dateCreated)"))
            ])
        }))
        var storyObjects: [String] = []
        for (index, story) in data.stories.enumerated() {
            let path = index < storyPaths.count ? storyPaths[index] : nil
            storyObjects.append(VGChatExportJSON.object([
                ("date", VGChatExportJSON.string(format.iso(story.timestamp))),
                ("date_unixtime", VGChatExportJSON.string("\(story.timestamp)")),
                ("expires", VGChatExportJSON.string(format.iso(story.expirationTimestamp))),
                ("expires_unixtime", VGChatExportJSON.string("\(story.expirationTimestamp)")),
                ("pinned", story.isPinned ? "true" : "false"),
                ("media", VGChatExportJSON.string(path ?? VGChatExportJSON.notIncluded)),
                ("text", VGChatExportJSON.string(story.text))
            ]))
        }
        parts.append("\"stories\":[" + storyObjects.joined(separator: ",") + "]")
        return parts.joined(separator: ",\n")
    }

    /// The pages under `lists/` and the personal header of the index.
    static func htmlLists(_ data: VGChatExportAccountData, photoPaths: [String?], storyPaths: [String?], format: VGChatExportFormat) -> [String: String] {
        let prefix = "../"
        var pages: [String: String] = [:]
        pages["lists/contacts.html"] = VGChatExportHTML.listPage(title: VGStrings.ChatExport.Output.contacts, rows: data.contacts.map { peer in
            return (peer.debugDisplayTitle, [(VGStrings.ChatExport.Output.phone, VGChatExportAccount.phone(peer) ?? "")])
        }, assetPrefix: prefix)
        pages["lists/frequent.html"] = VGChatExportHTML.listPage(title: VGStrings.ChatExport.Output.frequent, rows: data.frequent.map { peer in
            return (peer.debugDisplayTitle, [(VGStrings.ChatExport.Output.username, peer.addressName.map { "@" + $0 } ?? "")])
        }, assetPrefix: prefix)
        pages["lists/sessions.html"] = VGChatExportHTML.listPage(title: VGStrings.ChatExport.Output.sessions, rows: data.sessions.map { session in
            return ("\(session.appName) \(session.appVersion)", [
                (VGStrings.ChatExport.Output.device, "\(session.deviceModel), \(session.platform) \(session.systemVersion)"),
                (VGStrings.ChatExport.Output.ip, session.ip),
                (VGStrings.ChatExport.Output.region, [session.region, session.country].filter { !$0.isEmpty }.joined(separator: ", ")),
                (VGStrings.ChatExport.Output.lastActive, format.full(session.activityDate)),
                (VGStrings.ChatExport.Output.created, format.full(session.creationDate))
            ])
        }, assetPrefix: prefix)
        pages["lists/web_sessions.html"] = VGChatExportHTML.listPage(title: VGStrings.ChatExport.Output.webSessions, rows: data.webSessions.map { session in
            return (session.domain, [
                (VGStrings.ChatExport.Output.bot, data.webSessionPeers[session.botId]?.addressName.map { "@" + $0 } ?? ""),
                (VGStrings.ChatExport.Output.browser, "\(session.browser), \(session.platform)"),
                (VGStrings.ChatExport.Output.ip, session.ip),
                (VGStrings.ChatExport.Output.region, session.region),
                (VGStrings.ChatExport.Output.lastActive, format.full(session.dateActive)),
                (VGStrings.ChatExport.Output.created, format.full(session.dateCreated))
            ])
        }, assetPrefix: prefix)
        var photoLinks: [(title: String, subtitle: String?, href: String)] = []
        for (index, photo) in data.photos.enumerated() {
            if index < photoPaths.count, let path = photoPaths[index] {
                photoLinks.append((format.full(photo.date), nil, prefix + path))
            }
        }
        pages["lists/profile_pictures.html"] = VGChatExportHTML.linksPage(title: VGStrings.ChatExport.Output.profilePictures, header: [], links: photoLinks, assetPrefix: prefix)
        var storyLinks: [(title: String, subtitle: String?, href: String)] = []
        for (index, story) in data.stories.enumerated() {
            if index < storyPaths.count, let path = storyPaths[index] {
                storyLinks.append((format.full(story.timestamp), story.text.isEmpty ? nil : story.text, prefix + path))
            }
        }
        pages["lists/stories.html"] = VGChatExportHTML.linksPage(title: VGStrings.ChatExport.Output.stories, header: [], links: storyLinks, assetPrefix: prefix)
        return pages
    }

    static func personalHeader(_ data: VGChatExportAccountData) -> [(String, String)] {
        guard let peer = data.peer else {
            return []
        }
        let name = VGChatExportAccount.userName(peer)
        return [
            (VGStrings.ChatExport.Output.name, [name.first, name.last].filter { !$0.isEmpty }.joined(separator: " ")),
            (VGStrings.ChatExport.Output.phone, VGChatExportAccount.phone(peer) ?? ""),
            (VGStrings.ChatExport.Output.username, peer.addressName.map { "@" + $0 } ?? ""),
            (VGStrings.ChatExport.Output.bio, data.about ?? "")
        ]
    }
}
