// Compiled into TelegramCore (filegroup //Vengram/VGHooks:TelegramCoreHookSources).
// Server-imposed restrictions that features may relax on this device: copy protection,
// platform restriction texts (bots/channels), the right to write to a chat, the screenshot
// notice in secret chats. Each predicate is answered once at the source, so every screen that
// asks the same question gets the same answer (no copies of the check in the UI).
// The answers are read on hot paths (cells): handlers must read in-memory snapshots only.

import Foundation
import Postbox
import VGCore

public enum VGCopyProtectionSubject {
    /// `Peer.isCopyProtectionEnabled` (groups and channels).
    case peer(Peer)
    /// `Message.isCopyProtected()`.
    case message(Message)
    /// `TelegramEngine.EngineData.Item.Peer.CopyProtectionEnabled` (incl. private chats).
    case peerData(PeerId)
}

public enum VGRestrictionHooks {
    /// Policy: `false` lifts copy protection for the subject (forward, save, copy, screenshots
    /// of protected content); `true` forces it; nil = upstream.
    public static let copyProtection = VGHookPoint<(VGCopyProtectionSubject) -> Bool?>("restrictions.copyProtection")

    /// Policy: `false` ignores the peer's platform restriction ("This bot is unavailable…").
    public static let peerRestriction = VGHookPoint<(Peer) -> Bool?>("restrictions.peerRestriction")

    /// Policy for `canSendMessagesToPeer`: `true` lets the input panel open (e.g. the channel
    /// creator's local mode), `false` blocks it.
    public static let canSendMessages = VGHookPoint<(EnginePeer) -> Bool?>("restrictions.canSendMessages")

    /// Policy: `false` = do not tell the other side of a secret chat about a screenshot.
    public static let reportScreenshot = VGHookPoint<(PeerId) -> Bool?>("restrictions.reportScreenshot")

    /// Policy: `false` = do not tell the sender about a screenshot of this self-destructing media
    /// (view once / timer media in its own viewer, cloud and secret chats). Asked after
    /// `reportScreenshot`, through `shouldReportScreenshot(peerId:message:)`.
    public static let reportMediaScreenshot = VGHookPoint<(Message) -> Bool?>("restrictions.reportMediaScreenshot")

    /// Policy: `false` = this self-destructing media (view once, or a timer of a minute or less on a
    /// photo, video or voice) is shown as ordinary media: `Message.containsSecretMedia` is false and
    /// `minAutoremoveOrClearTimeout` nil, so the bubble has no blur, it opens in the regular gallery
    /// and the menus offer what they offer for any media. Asked only for such messages
    /// (`vgRawContainsSecretMedia`), on hot paths (cells); nil = upstream. TelegramCore's own
    /// read/consume logic always uses the raw values (`vgRawContainsSecretMedia`,
    /// `vgRawMinAutoremoveOrClearTimeout`); a handler must use them too.
    public static let secretMediaDisplay = VGHookPoint<(Message) -> Bool?>("restrictions.secretMediaDisplay")

    /// Policy: `false` ignores a message's platform restriction (`RestrictedContentMessageAttribute`).
    /// Asked by `RestrictedContentMessageAttribute.platformText` (PlatformRestrictionMatching), which
    /// every reader of the restriction text goes through — the bubble, copy, previews, sharing — and
    /// so by `EngineRawMessage.restrictionReason` too. The message is nil where only the attribute is
    /// at hand (`platformText`).
    public static let messageRestriction = VGHookPoint<(Message?) -> Bool?>("restrictions.messageRestriction")

    /// For call sites outside TelegramCore (PlatformRestrictionMatching).
    public static func messageRestrictionApplies(_ message: Message?) -> Bool {
        if VGRestrictionHooks.messageRestriction.isEmpty {
            return true
        }
        for handler in VGRestrictionHooks.messageRestriction.handlers {
            if let value = handler(message) {
                return value
            }
        }
        return true
    }

    /// A chat's copy protection read from raw flags outside TelegramCore (a private chat's
    /// `CachedUserData`): the same answer `EngineData…Peer.CopyProtectionEnabled` gives (`.peerData`).
    public static func peerCopyProtectionApplies(_ upstreamValue: Bool, peerId: PeerId) -> Bool {
        if let value = vgCopyProtectionOverride(.peerData(peerId)) {
            return value
        }
        return upstreamValue
    }

    /// For the media viewers outside TelegramCore (GalleryUI): whether a screenshot of `message`
    /// (if known) in the chat `peerId` is reported to the other side.
    public static func shouldReportScreenshot(peerId: PeerId, message: Message?) -> Bool {
        if !vgShouldReportScreenshot(peerId: peerId) {
            return false
        }
        guard let message, !VGRestrictionHooks.reportMediaScreenshot.isEmpty else {
            return true
        }
        for handler in VGRestrictionHooks.reportMediaScreenshot.handlers {
            if let value = handler(message) {
                return value
            }
        }
        return true
    }
}

func vgCopyProtectionOverride(_ subject: VGCopyProtectionSubject) -> Bool? {
    if VGRestrictionHooks.copyProtection.isEmpty {
        return nil
    }
    for handler in VGRestrictionHooks.copyProtection.handlers {
        if let value = handler(subject) {
            return value
        }
    }
    return nil
}

/// `Message.containsSecretMedia` / `minAutoremoveOrClearTimeout`: a feature shows this message's
/// self-destructing media as ordinary media (`VGRestrictionHooks.secretMediaDisplay`).
/// `isSecretMedia`: `vgRawContainsSecretMedia` when the caller has it already.
func vgShowsSecretMediaAsRegular(_ message: Message, isSecretMedia: Bool? = nil) -> Bool {
    if VGRestrictionHooks.secretMediaDisplay.isEmpty {
        return false
    }
    guard isSecretMedia ?? message.vgRawContainsSecretMedia else {
        return false
    }
    for handler in VGRestrictionHooks.secretMediaDisplay.handlers {
        if let value = handler(message) {
            return !value
        }
    }
    return false
}

func vgPeerRestrictionApplies(_ peer: Peer) -> Bool {
    if VGRestrictionHooks.peerRestriction.isEmpty {
        return true
    }
    for handler in VGRestrictionHooks.peerRestriction.handlers {
        if let value = handler(peer) {
            return value
        }
    }
    return true
}

func vgCanSendMessagesOverride(_ peer: EnginePeer) -> Bool? {
    if VGRestrictionHooks.canSendMessages.isEmpty {
        return nil
    }
    for handler in VGRestrictionHooks.canSendMessages.handlers {
        if let value = handler(peer) {
            return value
        }
    }
    return nil
}

func vgShouldReportScreenshot(peerId: PeerId) -> Bool {
    if VGRestrictionHooks.reportScreenshot.isEmpty {
        return true
    }
    for handler in VGRestrictionHooks.reportScreenshot.handlers {
        if let value = handler(peerId) {
            return value
        }
    }
    return true
}
