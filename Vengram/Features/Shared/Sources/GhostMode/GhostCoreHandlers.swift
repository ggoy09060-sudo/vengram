import Foundation
import SwiftSignalKit
import Postbox
import TelegramCore
import VGCore

/// Handlers of the TelegramCore points: what leaves the device about the user's activity. They run
/// in every process that starts Vengram (app, notification service, share), on network and
/// Postbox queues, some inside transactions: they read the settings snapshot and memory only.
enum VGGhostCoreHandlers {
    static func register() {
        VGAccountHooks.accountWillStart.register({ context in
            let account = context.id.gg
            VGGhostPeerTraits.shared.accountDidStart(account, postbox: context.postbox)
        })
        VGAccountHooks.accountWillBeRemoved.register({ id in
            let account = id.gg
            VGGhostPeerTraits.shared.accountWillBeRemoved(account)
            VGGhostPresence.shared.accountWillBeRemoved(account)
            VGGhostReadLedger.shared.accountWillBeRemoved(account)
        })

        VGPresenceHooks.onlinePresence.register({ upstream, context in
            return VGGhostPresence.shared.transformOnline(upstream, account: context.accountId.gg)
        })
        VGPresenceHooks.sendTyping.register({ request in
            return VGGhostCoreHandlers.shouldSendTyping(request)
        })
        VGPresenceHooks.sendReadReceipt.register({ request in
            return VGGhostCoreHandlers.shouldSendReadReceipt(request)
        })
        VGPresenceHooks.consumeContent.register({ request in
            return VGGhostCoreHandlers.shouldConsume(request)
        })
        // Inside the transaction that stores (or, for the share extension, Siri and the quick
        // forward, sends) the batch: the chat's peer is known, so a bot is never scheduled.
        VGOutgoingHooks.sendDelay.register({ request in
            return VGGhostCoreHandlers.sendDelay(request)
        }, order: 100)
    }

    private static func account(forAccountPeerId accountPeerId: PeerId?) -> VGAccountID? {
        guard let accountPeerId = accountPeerId, let id = VGAccountHooks.accountId(forAccountPeerId: accountPeerId) else {
            return nil
        }
        return id.gg
    }

    // MARK: «печатает»

    static func shouldSendTyping(_ request: VGTypingRequest) -> Bool? {
        guard let account = VGGhostCoreHandlers.account(forAccountPeerId: request.accountPeerId) else {
            return nil
        }
        VGGhostPeerTraits.shared.learn(request.peer, account: account)
        if !VGGhostPolicy.isEnabled(account) {
            return nil
        }
        let peerId = request.peer.id
        guard let activity = request.activity else {
            // "Stopped typing" only where a start actually went out.
            return VGGhostPresence.shared.takeActivityEnd(for: peerId, account: account) ? nil : false
        }
        if VGGhostPolicy.hides(.typing, peerId: peerId, account: account) {
            let kind = VGGhostActivityKind(activity)
            if !VGGhostPolicy.shownActivities(for: peerId, account: account).contains(kind) {
                return false
            }
        }
        if VGGhostPolicy.hides(.online, peerId: peerId, account: account) {
            // The server relays statuses only from an online account. The first status opens a short
            // online window and is not sent; the next repetition (the activity is re-sent while it
            // lasts) goes out once the account is online. No delayed send racing the presence request.
            let wasOpen = VGGhostPresence.shared.isWindowOpen(account: account)
            VGGhostPresence.shared.openWindow(account: account)
            if !wasOpen {
                return false
            }
        }
        VGGhostPresence.shared.noteActivitySent(to: peerId, account: account)
        return nil
    }

    // MARK: Read receipts

    static func shouldSendReadReceipt(_ request: VGReadReceiptRequest) -> Bool? {
        guard let account = VGGhostCoreHandlers.account(forAccountPeerId: request.accountPeerId) else {
            return nil
        }
        let ledger = VGGhostReadLedger.shared
        let peerId = request.peerId
        switch request.kind {
        case let .history(maxId):
            let key = peerId.vgGhostKey
            if let maxId = maxId, let localMax = ledger.localReadMaxId(account: account, key: key) {
                if maxId <= localMax {
                    // «Прочитать локально»: stays on the device even without ghost mode.
                    ledger.noteKept(account: account, key: key, maxId: maxId, maxTimestamp: 0)
                    return false
                }
                ledger.dropLocalRead(account: account, key: key)
            }
            if !VGGhostPolicy.hides(.readReceipts, peerId: peerId, account: account) {
                // Only worth remembering while ghost mode is on or a kept read is now superseded.
                if VGGhostPolicy.isEnabled(account) || ledger.keptRead(account: account, key: key) != nil {
                    if let maxId = maxId {
                        ledger.noteServerRead(account: account, key: key, maxId: maxId)
                    } else {
                        ledger.noteServerReadSecret(account: account, key: key)
                    }
                }
                return nil
            }
            if let maxId = maxId {
                if let serverMax = ledger.serverReadMaxId(account: account, key: key), maxId <= serverMax {
                    // Already read on the server (an explicit «Прочитать»): nothing new to tell.
                    return false
                }
                ledger.noteKept(account: account, key: key, maxId: maxId, maxTimestamp: 0)
            } else {
                // Secret chats are read by date; the date of the newest read message is not known
                // here, the explicit read takes it from the chat when needed.
                ledger.noteKept(account: account, key: key, maxId: 0, maxTimestamp: Int32(Date().timeIntervalSince1970))
            }
            return false
        case .historyValidation:
            // A validation would replace a local-only read with the server's unread state (and with
            // the server behind, it looped forever). Keep the local state of such chats — only of
            // those: every other chat is checked against the server as usual, ghost mode or not
            // (the check is how unread counters get right after a gap in the history). Reads ghost
            // mode keeps are in the ledger (persisted), so they are covered by the first test.
            if ledger.hasKeptRead(account: account, peerId: peerId) {
                return false
            }
            if ledger.localReadMaxId(account: account, key: peerId.vgGhostKey) != nil {
                return false
            }
            return nil
        case let .thread(threadId, maxId):
            let key = peerId.vgGhostReadKey(threadId: threadId)
            if let localMax = ledger.localReadMaxId(account: account, key: key) {
                if maxId <= localMax {
                    ledger.noteKept(account: account, key: key, maxId: maxId, maxTimestamp: 0)
                    return false
                }
                ledger.dropLocalRead(account: account, key: key)
            }
            if !VGGhostPolicy.hides(.readReceipts, peerId: peerId, account: account) {
                if VGGhostPolicy.isEnabled(account) || ledger.keptRead(account: account, key: key) != nil {
                    ledger.noteServerRead(account: account, key: key, maxId: maxId)
                }
                return nil
            }
            if let serverMax = ledger.serverReadMaxId(account: account, key: key), maxId <= serverMax {
                return false
            }
            ledger.noteKept(account: account, key: key, maxId: maxId, maxTimestamp: 0)
            return false
        case .stories, .storyView:
            return VGGhostPolicy.hides(.storyViews, peerId: peerId, account: account) ? false : nil
        case .messageContents:
            return VGGhostPolicy.hides(.readReceipts, peerId: peerId, account: account) ? false : nil
        }
    }

    // MARK: Listened / opened

    /// Content is consumed on the device as usual in every chat; only the network part is kept:
    /// cloud chats through `synchronizeConsumeMessageContents`, secret chats through their own
    /// `readMessagesContent` operation — both ask `sendReadReceipt` with `.messageContents`.
    /// Here the secret chat's peer is only learned for the exception lists.
    static func shouldConsume(_ request: VGContentConsumptionRequest) -> Bool? {
        let peerId = request.message.id.peerId
        guard peerId.namespace == Namespaces.Peer.SecretChat else {
            return nil
        }
        guard let account = VGGhostCoreHandlers.account(forAccountPeerId: request.accountPeerId) else {
            return nil
        }
        if let peer = request.message.peers[peerId] {
            VGGhostPeerTraits.shared.learn(peer, account: account)
        }
        return nil
    }

    // MARK: Send delay

    static func sendDelay(_ request: VGOutgoingDelayRequest) -> Int32? {
        guard let account = VGGhostCoreHandlers.account(forAccountPeerId: request.accountPeerId) else {
            return nil
        }
        if !VGGhostSettings.sendDelayEnabled.value(for: account) {
            return nil
        }
        if let peer = request.peer {
            VGGhostPeerTraits.shared.learn(peer, account: account)
        }
        if VGSendDelayPolicy.mustSendImmediately(request.attributes) {
            return nil
        }
        // One delay for text and media since 2026-10-27.
        return VGSendDelayPolicy.scheduleTime(account: account, accountPeerId: request.accountPeerId, peerId: request.peerId, peer: request.peer, serverTime: request.serverTime)
    }
}
