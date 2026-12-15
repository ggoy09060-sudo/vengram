// Compiled into TelegramCore (filegroup //Vengram/VGHooks:TelegramCoreHookSources).
// Account lifecycle points. Called from Account.swift / AccountManager.swift.

import Foundation
import Postbox
import SwiftSignalKit
import VGCore

/// What a feature learns when an account starts in this process (app or extension).
public struct VGAccountStartContext {
    public let id: AccountRecordId
    public let peerId: PeerId
    public let basePath: String
    /// True for accounts started only to finish a logout or for a short extension task.
    public let isSupplementary: Bool
    public let postbox: Postbox
    public let network: Network
}

public enum VGAccountHooks {
    /// Observer. An account's state machinery is about to start; its Vengram settings
    /// (`VGAccountSetting`) are already loaded. Runs on the thread that creates the account.
    public static let accountWillStart = VGHookPoint<(VGAccountStartContext) -> Void>("account.willStart")

    /// Observer. The account is being removed (logged out); its directory is deleted afterwards.
    public static let accountWillBeRemoved = VGHookPoint<(AccountRecordId) -> Void>("account.willBeRemoved")

    /// The record id of the account whose own peer is `accountPeerId`, once it started in this
    /// process. Lets handlers that only get an account peer id (Core points) reach
    /// account-scoped settings: `VGAccountSetting.value(for: id.gg)`.
    public static func accountId(forAccountPeerId accountPeerId: PeerId) -> AccountRecordId? {
        return vgAccountIdsByPeerId.with { $0[accountPeerId] }
    }
}

private let vgAccountIdsByPeerId = Atomic<[PeerId: AccountRecordId]>(value: [:])

/// GHOST hook target: first statement of `Account.init`, before the account's managers start.
func vgAccountWillStart(id: AccountRecordId, basePath: String, peerId: PeerId, supplementary: Bool, postbox: Postbox, network: Network) {
    // VGCore bridge (W1-1): loads <basePath>/vengram/settings.json and runs account migrations.
    vgCoreAccountDidLoad(id: id, basePath: basePath)
    // Then the migrations of old data keyed by the account's peer: before the handlers below, which
    // may already read what they moved (fake gifts).
    vgCoreAccountPeerDidLoad(id: id, peerId: peerId)
    let _ = vgAccountIdsByPeerId.modify { current in
        var current = current
        current[peerId] = id
        return current
    }
    if VGAccountHooks.accountWillStart.isEmpty {
        return
    }
    let context = VGAccountStartContext(id: id, peerId: peerId, basePath: basePath, isSupplementary: supplementary, postbox: postbox, network: network)
    for handler in VGAccountHooks.accountWillStart.handlers {
        handler(context)
    }
}

/// GHOST hook target: `standaloneStateManager` (notification service) — no `Account` object
/// exists there, so the account's settings are loaded here, before its network starts.
func vgStandaloneAccountWillStart(id: AccountRecordId, basePath: String, peerId: PeerId) {
    vgCoreAccountDidLoad(id: id, basePath: basePath)
    vgCoreAccountPeerDidLoad(id: id, peerId: peerId)
    let _ = vgAccountIdsByPeerId.modify { current in
        var current = current
        current[peerId] = id
        return current
    }
}

/// GHOST hook target: an account record is about to be removed for good (logout).
func vgAccountWillBeRemoved(id: AccountRecordId) {
    for handler in VGAccountHooks.accountWillBeRemoved.handlers {
        handler(id)
    }
    let _ = vgAccountIdsByPeerId.modify { current in
        return current.filter { $0.value != id }
    }
    vgCoreAccountWillBeRemoved(id: id)
}

/// The account peer id stored in the account's own Postbox state, for points that are called
/// without one (autoremove timers, interactive deletions without a state manager).
func vgAccountPeerId(transaction: Transaction) -> PeerId? {
    return (transaction.getState() as? AuthorizedAccountState)?.peerId
}
