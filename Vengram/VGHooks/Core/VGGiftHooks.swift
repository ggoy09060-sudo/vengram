// Compiled into TelegramCore (filegroup //Vengram/VGHooks:TelegramCoreHookSources).
// Profile gifts: features may add local-only gifts to a profile's list (fake gifts on the
// user's own profile) and handle actions on them without the network.

import Foundation
import Postbox
import SwiftSignalKit
import VGCore

public struct VGProfileGiftsQuery {
    public let account: Account
    public let peerId: PeerId
    public let collectionId: Int32?
}

public enum VGProfileGiftAction {
    case setSavedToProfile(Bool)
    case setPinnedToTop(Bool)
}

public enum VGGiftHooks {
    /// Transformer of the state a profile's gift list publishes (called on every state push).
    public static let profileGifts = VGHookPoint<(inout ProfileGiftsContext.State, VGProfileGiftsQuery) -> Void>("gifts.profileGifts")

    /// Policy: `true` = the feature handled the action for this gift locally; upstream does not
    /// call the network and re-publishes the state.
    public static let localGiftAction = VGHookPoint<(StarGiftReference, VGProfileGiftAction, VGProfileGiftsQuery) -> Bool>("gifts.localGiftAction")

    /// Policy (any `true`): the profile has local-only gifts, so its «Gifts» tab is shown although
    /// the server counts none (own profile, PeerInfoData). Asked on every update of the profile's
    /// data, possibly off the main thread: answer from memory.
    public static let hasLocalGifts = VGHookPoint<(Account, PeerId) -> Bool>("gifts.hasLocalGifts")

    /// Policy (any `true`): the gift is local-only. It takes no slot of the server's pin limit and is
    /// never sent to the server in the pinned list. Main thread or the list's queue: answer from memory.
    public static let isLocalGift = VGHookPoint<(StarGiftReference, Account) -> Bool>("gifts.isLocalGift")

    /// Every live profile gift list (`ProfileGiftsContext`) publishes its state again, through
    /// `profileGifts` — call after local gifts were added, changed or removed. Any thread.
    public static func invalidate() {
        vgProfileGiftsInvalidations.putNext(Void())
    }
}

private let vgProfileGiftsInvalidations = ValuePipe<Void>()

/// GHOST hook target: PeerInfoData — the own profile's «Gifts» tab without gifts on the server.
public func vgProfileHasLocalGifts(account: Account, peerId: PeerId) -> Bool {
    if VGGiftHooks.hasLocalGifts.isEmpty {
        return false
    }
    for handler in VGGiftHooks.hasLocalGifts.handlers {
        if handler(account, peerId) {
            return true
        }
    }
    return false
}

/// GHOST hook target: PeerInfoData — the own profile's data is published again when its local-only
/// gifts change (`VGGiftHooks.invalidate()`), so the «Gifts» tab appears with the first one and goes
/// with the last one while the profile is open. Any other profile: `signal` as is.
public func vgRepublishOnLocalGiftsChange<T>(_ signal: Signal<T, NoError>, account: Account, peerId: PeerId) -> Signal<T, NoError> {
    if VGGiftHooks.hasLocalGifts.isEmpty || peerId != account.peerId {
        return signal
    }
    let changes: Signal<Void, NoError> = .single(Void()) |> then(vgProfileGiftsInvalidations.signal())
    return combineLatest(signal, changes)
    |> map { value, _ -> T in
        return value
    }
}

/// GHOST hook target: the pin limit of a profile's gift list (GiftsListView, PeerInfoGiftsPaneNode)
/// — `true` = a local-only gift (no server pin slot).
public func vgIsLocalProfileGift(_ reference: StarGiftReference?, account: Account) -> Bool {
    guard let reference, !VGGiftHooks.isLocalGift.isEmpty else {
        return false
    }
    for handler in VGGiftHooks.isLocalGift.handlers {
        if handler(reference, account) {
            return true
        }
    }
    return false
}

/// The pinned gifts that count against the server's limit (local-only gifts do not).
public func vgServerPinnedCount(_ references: [StarGiftReference], account: Account) -> Int {
    if VGGiftHooks.isLocalGift.isEmpty {
        return references.count
    }
    return references.filter { !vgIsLocalProfileGift($0, account: account) }.count
}

/// The first gifts of a list as the pinned order takes them: up to `maxCount` that count against the
/// server's limit, local-only gifts among them without taking a slot (upstream: `prefix(maxCount)`).
public func vgPinnedPrefix(_ gifts: [ProfileGiftsContext.State.StarGift], maxCount: Int, account: Account) -> [ProfileGiftsContext.State.StarGift] {
    if VGGiftHooks.isLocalGift.isEmpty {
        return Array(gifts.prefix(maxCount))
    }
    var result: [ProfileGiftsContext.State.StarGift] = []
    var serverCount = 0
    for gift in gifts {
        if vgIsLocalProfileGift(gift.reference, account: account) {
            result.append(gift)
            continue
        }
        if serverCount >= maxCount {
            break
        }
        serverCount += 1
        result.append(gift)
    }
    return result
}

/// GHOST hook target: `ProfileGiftsContextImpl.updatePinnedToTopStarGifts` — the new pinned list's
/// local-only gifts are pinned / unpinned by the feature (`localGiftAction`), and only the others
/// go on to the server. `currentlyPinned` = the published state's pinned gifts (local ones included).
func vgSplitLocalPinnedGifts(_ references: [StarGiftReference], currentlyPinned: [StarGiftReference], account: Account, peerId: PeerId, collectionId: Int32?) -> [StarGiftReference] {
    if VGGiftHooks.isLocalGift.isEmpty || VGGiftHooks.localGiftAction.isEmpty {
        return references
    }
    var server: [StarGiftReference] = []
    let wasPinned = Set(currentlyPinned)
    for reference in references {
        if vgIsLocalProfileGift(reference, account: account) {
            if !wasPinned.contains(reference) {
                let _ = vgHandleLocalGiftAction(reference, action: .setPinnedToTop(true), account: account, peerId: peerId, collectionId: collectionId)
            }
        } else {
            server.append(reference)
        }
    }
    let kept = Set(references)
    for reference in currentlyPinned where !kept.contains(reference) && vgIsLocalProfileGift(reference, account: account) {
        let _ = vgHandleLocalGiftAction(reference, action: .setPinnedToTop(false), account: account, peerId: peerId, collectionId: collectionId)
    }
    return server
}

/// GHOST hook target: `ProfileGiftsContextImpl.init`. `republish` runs on the context's queue after
/// `VGGiftHooks.invalidate()`. Nil — nothing subscribed — while no feature transforms profile gifts.
func vgObserveProfileGiftsInvalidation(queue: Queue, _ republish: @escaping () -> Void) -> Disposable? {
    if VGGiftHooks.profileGifts.isEmpty {
        return nil
    }
    return vgProfileGiftsInvalidations.signal().start(next: { _ in
        queue.async {
            republish()
        }
    })
}

func vgTransformProfileGifts(_ state: inout ProfileGiftsContext.State, account: Account, peerId: PeerId, collectionId: Int32?) {
    if VGGiftHooks.profileGifts.isEmpty {
        return
    }
    let query = VGProfileGiftsQuery(account: account, peerId: peerId, collectionId: collectionId)
    for handler in VGGiftHooks.profileGifts.handlers {
        handler(&state, query)
    }
}

func vgHandleLocalGiftAction(_ reference: StarGiftReference, action: VGProfileGiftAction, account: Account, peerId: PeerId, collectionId: Int32?) -> Bool {
    if VGGiftHooks.localGiftAction.isEmpty {
        return false
    }
    let query = VGProfileGiftsQuery(account: account, peerId: peerId, collectionId: collectionId)
    for handler in VGGiftHooks.localGiftAction.handlers {
        if handler(reference, action, query) {
            return true
        }
    }
    return false
}
