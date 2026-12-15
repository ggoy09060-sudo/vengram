// Compiled into TelegramCore (filegroup //Vengram/VGHooks:TelegramCoreHookSources).
// Lets a feature answer Telegram's translation requests with another service (Google JSON
// endpoint, system translation). First provider that returns a signal wins; nil = Telegram.

import Foundation
import Postbox
import SwiftSignalKit
internal import TelegramApi
import VGCore

public struct VGTextTranslationRequest {
    public let texts: [(String, [MessageTextEntity])]
    public let toLang: String
    public let tone: TranslationTone
}

public struct VGMessagesTranslationRequest {
    public let account: Account
    public let peerId: PeerId
    public let messageIds: [MessageId]
    public let fromLang: String?
    public let toLang: String
}

public enum VGTranslationHooks {
    /// Provider for `translateText`-style requests (single text and batches): results in the
    /// order of `texts`.
    public static let translateTexts = VGHookPoint<(VGTextTranslationRequest) -> Signal<[(String, [MessageTextEntity])], TranslationError>?>("translation.translateTexts")

    /// Provider for translating stored messages of a chat (the chat translation bar). The
    /// provider stores `TranslationMessageAttribute` itself, as upstream does.
    public static let translateMessages = VGHookPoint<(VGMessagesTranslationRequest) -> Signal<Void, TranslationError>?>("translation.translateMessages")
}

func vgTranslateTexts(_ texts: [(String, [MessageTextEntity])], toLang: String, tone: TranslationTone) -> Signal<[(String, [MessageTextEntity])], TranslationError>? {
    if VGTranslationHooks.translateTexts.isEmpty {
        return nil
    }
    let request = VGTextTranslationRequest(texts: texts, toLang: toLang, tone: tone)
    for handler in VGTranslationHooks.translateTexts.handlers {
        if let signal = handler(request) {
            return signal
        }
    }
    return nil
}

func vgTranslateText(_ text: String, entities: [MessageTextEntity], toLang: String, tone: TranslationTone) -> Signal<(String, [MessageTextEntity])?, TranslationError>? {
    guard let signal = vgTranslateTexts([(text, entities)], toLang: toLang, tone: tone) else {
        return nil
    }
    return signal
    |> map { results -> (String, [MessageTextEntity])? in
        return results.first
    }
}

func vgTranslateMessages(account: Account, peerId: PeerId, messageIds: [MessageId], fromLang: String?, toLang: String) -> Signal<Void, TranslationError>? {
    if VGTranslationHooks.translateMessages.isEmpty {
        return nil
    }
    let request = VGMessagesTranslationRequest(account: account, peerId: peerId, messageIds: messageIds, fromLang: fromLang, toLang: toLang)
    for handler in VGTranslationHooks.translateMessages.handlers {
        if let signal = handler(request) {
            // Providers translate plain messages only. Rich ones (an InstantPage body) go to Telegram,
            // the way upstream sends them; a failure there does not fail the plain ones.
            return combineLatest(signal, vgTranslateRichMessagesByTelegram(account: account, peerId: peerId, messageIds: messageIds, toLang: toLang))
            |> map { _ -> Void in
                return Void()
            }
        }
    }
    return nil
}

private struct VGRichTranslationKey: Hashable {
    let account: AccountRecordId
    let messageId: MessageId
    let toLang: String
}

/// Rich messages Telegram refused to translate (no Premium, limits): the chat asks for every message
/// without a translation on each history update, so they are not asked again until the next launch.
private let vgRefusedRichTranslations = Atomic<Set<VGRichTranslationKey>>(value: Set())

private func vgTranslateRichMessagesByTelegram(account: Account, peerId: PeerId, messageIds: [MessageId], toLang: String) -> Signal<Void, TranslationError> {
    let accountId = account.id
    return account.postbox.transaction { transaction -> (Api.InputPeer?, [MessageId]) in
        var ids: [MessageId] = []
        for id in messageIds {
            if let message = transaction.getMessage(id), message.attributes.contains(where: { $0 is RichTextMessageAttribute }) {
                ids.append(id)
            }
        }
        if ids.isEmpty {
            return (nil, [])
        }
        return (transaction.getPeer(peerId).flatMap(apiInputPeer), ids)
    }
    |> castError(TranslationError.self)
    |> mapToSignal { (inputPeer, ids) -> Signal<Void, TranslationError> in
        let refused = vgRefusedRichTranslations.with { $0 }
        let pending = ids.filter { id in
            return !refused.contains(VGRichTranslationKey(account: accountId, messageId: id, toLang: toLang))
        }
        guard let inputPeer, !pending.isEmpty else {
            return .single(Void())
        }
        return _internal_translateRichMessages(account: account, inputPeer: inputPeer, messageIds: pending, toLang: toLang)
        |> map { _ -> Void in
            return Void()
        }
        |> `catch` { _ -> Signal<Void, TranslationError> in
            let _ = vgRefusedRichTranslations.modify { current in
                var current = current
                for id in pending {
                    current.insert(VGRichTranslationKey(account: accountId, messageId: id, toLang: toLang))
                }
                return current
            }
            return .single(Void())
        }
    }
}

/// GHOST hook target: `_internal_composeAIMessage`. A plain translation (no style, no emojification,
/// text with entities) — the translate screen of a message — goes to the chosen service instead of
/// Telegram's AI; anything only Telegram can do stays upstream's. nil = upstream.
func vgComposeAITranslation(text: ComposedRichMessage, mode: TelegramComposeAIMessageMode) -> Signal<TelegramAIComposeMessageResult, TelegramAIComposeMessageError>? {
    guard case let .translate(toLanguage, emojify, style) = mode, !emojify, case .neutral = style else {
        return nil
    }
    guard case let .plain(plainText, entities) = text else {
        return nil
    }
    guard let signal = vgTranslateText(plainText, entities: entities, toLang: toLanguage, tone: .neutral) else {
        return nil
    }
    return signal
    |> mapError { _ -> TelegramAIComposeMessageError in
        return .generic
    }
    |> map { result -> TelegramAIComposeMessageResult in
        let value = result ?? (plainText, entities)
        return TelegramAIComposeMessageResult(text: .plain(text: value.0, entities: value.1), diffRanges: [])
    }
}
