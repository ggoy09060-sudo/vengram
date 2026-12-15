// Compiled into TelegramCore (filegroup //Vengram/VGCore:TelegramCoreBridgeSources): the parts of
// VGCore that need TelegramCore / Postbox types. VGCore itself can not see them, since
// TelegramCore depends on VGCore.

import Foundation
import Postbox
import SwiftSignalKit
import VGCore

// MARK: - Canonical keys

public extension AccountRecordId {
    /// The account's Vengram key (same raw value).
    var gg: VGAccountID {
        return VGAccountID(rawValue: self.int64)
    }

    init(gg: VGAccountID) {
        self.init(rawValue: gg.rawValue)
    }
}

public extension PeerId {
    /// The whole PeerId, namespace included. Use this, never `toInt64()`, as a stored key.
    var vgKey: VGPeerKey {
        guard let key = VGPeerKey(namespace: self.namespace._internalGetInt32Value(), id: self.id._internalGetInt64Value()) else {
            preconditionFailure("PeerId namespace out of range")
        }
        return key
    }

    init(vgKey: VGPeerKey) {
        self.init(namespace: PeerId.Namespace._internalFromInt32Value(vgKey.namespace), id: PeerId.Id._internalFromInt64Value(vgKey.id))
    }
}

public extension MessageId {
    /// Peer, message namespace and id.
    var vgKey: VGMessageKey {
        return VGMessageKey(peer: self.peerId.vgKey, namespace: self.namespace, id: self.id)
    }

    init(vgKey: VGMessageKey) {
        self.init(peerId: PeerId(vgKey: vgKey.peer), namespace: vgKey.namespace, id: vgKey.id)
    }
}

// MARK: - Account lifecycle

/// GHOST hook target: call from `Account.init`, before the account's network starts. Loads the
/// account's Vengram settings (`<basePath>/vengram/settings.json`) and runs its migrations.
public func vgCoreAccountDidLoad(id: AccountRecordId, basePath: String) {
    #if DEBUG
    vgCoreBridgeSelfCheckOnce()
    #endif
    VGSettingsStore.shared.registerAccount(id.gg, basePath: basePath)
}

/// GHOST hook target: call right after `vgCoreAccountDidLoad`, once the account's own peer is known
/// (`Account.init`, the notification service's standalone state manager). Runs the account's
/// migrations of old data keyed by that peer (`VGMigrations.registerAccountPeer`, app only).
public func vgCoreAccountPeerDidLoad(id: AccountRecordId, peerId: PeerId) {
    VGMigrations.accountPeerDidLoad(id.gg, peer: peerId.vgKey)
}

/// GHOST hook target: call when the account is logged out / removed.
public func vgCoreAccountWillBeRemoved(id: AccountRecordId) {
    VGSettingsStore.shared.unregisterAccount(id.gg)
}

// MARK: - Proxy for VGNetwork

/// The SOCKS5 proxy for Vengram's own requests, or nil (MTProxy and WEB proxies can not carry
/// a `URLSession` request).
public func vgProxy(from server: ProxyServerSettings?) -> VGProxy? {
    guard let server = server else {
        return nil
    }
    switch server.connection {
    case let .socks5(username, password):
        return .socks5(host: server.host, port: Int(server.port), username: username, password: password)
    case .mtp, .web:
        return nil
    }
}

private struct VGProxyBridgeState {
    let proxy: VGProxy?
    let isDirectConnectionAllowed: Bool
}

private let vgProxyBridgeState = Atomic<VGProxyBridgeState>(value: VGProxyBridgeState(proxy: nil, isDirectConnectionAllowed: true))
private let vgProxyBridgeAttached = Atomic<Bool>(value: false)
private let vgProxyBridgeDisposable = MetaDisposable()

/// GHOST hook target: call once after the `AccountManager` is created (app and extensions).
/// Keeps `VGNetwork.shared` on the user's active proxy: SOCKS5 is used, any other active proxy
/// blocks direct requests. Later calls do nothing.
public func vgCoreAttachProxySettings(accountManager: AccountManager<TelegramAccountManagerTypes>) {
    if vgProxyBridgeAttached.swap(true) {
        return
    }
    VGNetwork.shared.proxyProvider = {
        return vgProxyBridgeState.with { state in
            return state.proxy
        }
    }
    VGNetwork.shared.isDirectConnectionAllowedProvider = {
        return vgProxyBridgeState.with { state in
            return state.isDirectConnectionAllowed
        }
    }
    vgProxyBridgeDisposable.set((accountManager.sharedData(keys: [SharedDataKeys.proxySettings])
    |> map { sharedData -> ProxyServerSettings? in
        return sharedData.entries[SharedDataKeys.proxySettings]?.get(ProxySettings.self)?.effectiveActiveServer
    }
    |> distinctUntilChanged).start(next: { server in
        let state = VGProxyBridgeState(proxy: vgProxy(from: server), isDirectConnectionAllowed: server == nil)
        let _ = vgProxyBridgeState.swap(state)
    }))
}

// MARK: - Debug self-check

#if DEBUG
private let vgCoreBridgeSelfChecked = Atomic<Bool>(value: false)

/// VGLegacyKeys mirrors the bit layout of `PeerId(Int64)`; make sure it still does.
private func vgCoreBridgeSelfCheckOnce() {
    if vgCoreBridgeSelfChecked.swap(true) {
        return
    }
    let samples: [PeerId] = [
        PeerId(namespace: Namespaces.Peer.CloudUser, id: PeerId.Id._internalFromInt64Value(777000)),
        PeerId(namespace: Namespaces.Peer.CloudGroup, id: PeerId.Id._internalFromInt64Value(123456789)),
        PeerId(namespace: Namespaces.Peer.CloudChannel, id: PeerId.Id._internalFromInt64Value(1234567890123)),
        PeerId(namespace: Namespaces.Peer.SecretChat, id: PeerId.Id._internalFromInt64Value(-5)),
        PeerId(namespace: Namespaces.Peer.CloudUser, id: PeerId.Id._internalFromInt64Value(5000000000))
    ]
    for peerId in samples {
        assert(VGLegacyKeys.peerKey(fromLegacyInt64: peerId.toInt64()) == peerId.vgKey, "VGLegacyKeys diverged from PeerId(Int64)")
        assert(VGLegacyKeys.legacyInt64(of: peerId.vgKey) == peerId.toInt64(), "VGLegacyKeys diverged from PeerId.toInt64()")
        assert(PeerId(vgKey: peerId.vgKey) == peerId, "PeerId(vgKey:) does not round-trip")
    }
}
#endif
