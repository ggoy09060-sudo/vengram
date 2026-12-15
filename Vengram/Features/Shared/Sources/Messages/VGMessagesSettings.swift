import Foundation
import VGCore

// Settings of the «Сообщения» zone (W2-3). Declared here, in the light shared module, because
// upstream modules below the feature layer (TranslateUI, ChatPresentationInterfaceState, the chat
// nodes, TelegramUI) and the notification service read some of them. Each is declared once.
// Toggles default to off; `messageMenu.*` children only matter while their master is on.

public enum VGTranslationServiceKind: String {
    case telegram
    case google
    case system
}

public enum VGNotificationDeliveryMode: String {
    case standard = "default"
    case silent
    case disabled
}

public enum VGMessagesSettings {
    // MARK: Restrictions («Реклама и спойлеры»)
    public static let blockAds = VGSetting<Bool>("restrictions.blockAds", default: false)
    public static let revealSpoilers = VGSetting<Bool>("restrictions.revealSpoilers", default: false)

    // MARK: Sending («Отправка»)
    public static let wordReplacement = VGSetting<Bool>("sending.wordReplacement", default: false)
    public static let antiCaps = VGSetting<Bool>("sending.antiCaps", default: false)
    public static let hyperlinkSpoof = VGSetting<Bool>("sending.hyperlinkSpoof", default: false)
    /// The profile every outgoing text links to; per account (a peer of that account).
    public static let hyperlinkTarget = VGAccountSetting<VGPeerKey?>("sending.hyperlinkTarget", default: nil)
    public static let autoQuoteReply = VGSetting<Bool>("sending.autoQuoteReply", default: false)
    /// Sub-option of the quote: comments under channel posts are answered without a quote.
    public static let autoQuoteSkipComments = VGSetting<Bool>("sending.autoQuoteSkipComments", default: true)
    public static let anonymousStickers = VGSetting<Bool>("sending.anonymousStickers", default: false)
    public static let sendWithoutViaBot = VGSetting<Bool>("sending.sendWithoutViaBot", default: false)
    /// Sub-option: keep the bot's caption when the result is re-sent as a normal message.
    public static let keepInlineBotCaption = VGSetting<Bool>("sending.keepInlineBotCaption", default: true)
    public static let sendOnReturn = VGSetting<Bool>("sending.sendOnReturn", default: false)
    public static let hideSendAsButton = VGSetting<Bool>("sending.hideSendAsButton", default: false)

    // MARK: Translation («Перевод»)
    public static let translationService = VGSetting<String>("translation.service", default: VGTranslationServiceKind.telegram.rawValue)
    /// The user saw and accepted the notice that texts go to a third-party service.
    public static let translationThirdPartyAccepted = VGSetting<Bool>("translation.thirdPartyAccepted", default: false, flags: [.noExport])
    public static let quickTranslateButton = VGSetting<Bool>("translation.quickButton", default: false)
    public static let translateBeforeSending = VGSetting<Bool>("translation.beforeSending", default: false)
    public static let translateBeforeSendingLanguage = VGSetting<String>("translation.beforeSendingLanguage", default: "en")
    /// Outgoing language per chat (peer key → language code); per account.
    public static let outgoingLanguages = VGAccountSetting<[String: String]>("translation.outgoingLanguages", default: [:])
    public static let photoTranslation = VGSetting<Bool>("translation.photo", default: false)

    // MARK: Message menu and gestures («Меню и жесты»)
    // Defaults follow Swiftgram (W6-SGD, owner's decision 2026-10-29): its menu always has «В Избранное»,
    // «Без автора» and «Ограничить» (`contextShow…` = true), so the custom menu and these items are on;
    // Telegram's own items stay shown. Turned-off items are hidden — no «Vengram» submenu, and no
    // «Выбрать от автора» (both removed by the owner, 2026-10-29).
    public static let customMessageMenu = VGSetting<Bool>("messageMenu.custom", default: true)
    public static let menuShowReply = VGSetting<Bool>("messageMenu.reply", default: true)
    public static let menuShowPin = VGSetting<Bool>("messageMenu.pin", default: true)
    public static let menuShowReport = VGSetting<Bool>("messageMenu.report", default: true)
    public static let menuShowRestrict = VGSetting<Bool>("messageMenu.restrict", default: true)
    public static let menuShowSaveMedia = VGSetting<Bool>("messageMenu.saveMedia", default: true)
    public static let menuShowReplies = VGSetting<Bool>("messageMenu.replies", default: true)
    public static let menuSaveToCloud = VGSetting<Bool>("messageMenu.saveToCloud", default: true)
    public static let menuForwardWithoutAuthor = VGSetting<Bool>("messageMenu.forwardWithoutAuthor", default: true)
    /// Order of the menu's items by their stable ids («tg.reply», «gg.saveToCloud»…); [] = Telegram's
    /// order. Applied with the custom menu on (OWN1108-B item 12).
    public static let menuOrder = VGSetting<[String]>("messageMenu.order", default: [])
    public static let doubleTapToEdit = VGSetting<Bool>("gestures.doubleTapToEdit", default: false)
    public static let disableVideoPipSwipe = VGSetting<Bool>("gestures.disableVideoPipSwipe", default: false)

    // MARK: Chats («Чаты»)
    // «Безлимитные закрепы» have no setting: always on (owner's decision 2026-10-22); their per-account
    // state lives in the account's Postbox (VGMessages, `VGPinnedTailStore`).
    public static let unlimitedSearchHistory = VGSetting<Bool>("chats.unlimitedSearchHistory", default: false)
    public static let hideGreetingSticker = VGSetting<Bool>("chats.hideGreetingSticker", default: false)
    public static let keywordFilter = VGSetting<Bool>("chats.keywordFilter", default: false)
    public static let keywords = VGSetting<[String]>("chats.keywords", default: [])
    public static let hideChannelBottomButton = VGSetting<Bool>("chats.hideChannelBottomButton", default: false)
    /// «Без перехода к следующему каналу и теме»: one switch since 2026-10-27 (was one per channel / topic).
    public static let disableScrollToNext = VGSetting<Bool>("chats.disableScrollToNext", default: false)
    public static let disableDeleteEffect = VGSetting<Bool>("chats.disableDeleteEffect", default: false)
    public static let hideRecordButton = VGSetting<Bool>("chats.hideRecordButton", default: false)
    /// Channels shown as if the user created them («локальный режим»); per account.
    public static let localCreatorChannels = VGAccountSetting<Set<VGPeerKey>>("chats.localCreatorChannels", default: [])

    // MARK: Notifications («Уведомления», read by the notification service)
    public static let pinnedNotifications = VGSetting<String>("notifications.pinned", default: VGNotificationDeliveryMode.standard.rawValue, scope: .appGroup, flags: [.extensions])
    public static let mentionNotifications = VGSetting<String>("notifications.mentions", default: VGNotificationDeliveryMode.standard.rawValue, scope: .appGroup, flags: [.extensions])
    /// Per chat (peer key → mode), per account.
    public static let pinnedNotificationExceptions = VGAccountSetting<[String: String]>("notifications.pinnedExceptions", default: [:], flags: [.extensions])
    public static let mentionNotificationExceptions = VGAccountSetting<[String: String]>("notifications.mentionExceptions", default: [:], flags: [.extensions])

    /// Touches every declaration so the registry knows them before export, search and migrations.
    static func declare() {
        let _ = VGMessagesSettings.blockAds
        let _ = VGMessagesSettings.revealSpoilers
        let _ = VGMessagesSettings.wordReplacement
        let _ = VGMessagesSettings.antiCaps
        let _ = VGMessagesSettings.hyperlinkSpoof
        let _ = VGMessagesSettings.hyperlinkTarget
        let _ = VGMessagesSettings.autoQuoteReply
        let _ = VGMessagesSettings.autoQuoteSkipComments
        let _ = VGMessagesSettings.anonymousStickers
        let _ = VGMessagesSettings.sendWithoutViaBot
        let _ = VGMessagesSettings.keepInlineBotCaption
        let _ = VGMessagesSettings.sendOnReturn
        let _ = VGMessagesSettings.hideSendAsButton
        let _ = VGMessagesSettings.translationService
        let _ = VGMessagesSettings.translationThirdPartyAccepted
        let _ = VGMessagesSettings.quickTranslateButton
        let _ = VGMessagesSettings.translateBeforeSending
        let _ = VGMessagesSettings.translateBeforeSendingLanguage
        let _ = VGMessagesSettings.outgoingLanguages
        let _ = VGMessagesSettings.photoTranslation
        let _ = VGMessagesSettings.customMessageMenu
        let _ = VGMessagesSettings.menuShowReply
        let _ = VGMessagesSettings.menuShowPin
        let _ = VGMessagesSettings.menuShowReport
        let _ = VGMessagesSettings.menuShowRestrict
        let _ = VGMessagesSettings.menuShowSaveMedia
        let _ = VGMessagesSettings.menuShowReplies
        let _ = VGMessagesSettings.menuSaveToCloud
        let _ = VGMessagesSettings.menuForwardWithoutAuthor
        let _ = VGMessagesSettings.menuOrder
        let _ = VGMessagesSettings.doubleTapToEdit
        let _ = VGMessagesSettings.disableVideoPipSwipe
        let _ = VGMessagesSettings.unlimitedSearchHistory
        let _ = VGMessagesSettings.hideGreetingSticker
        let _ = VGMessagesSettings.keywordFilter
        let _ = VGMessagesSettings.keywords
        let _ = VGMessagesSettings.hideChannelBottomButton
        let _ = VGMessagesSettings.disableScrollToNext
        let _ = VGMessagesSettings.disableDeleteEffect
        let _ = VGMessagesSettings.hideRecordButton
        let _ = VGMessagesSettings.localCreatorChannels
        let _ = VGMessagesSettings.pinnedNotifications
        let _ = VGMessagesSettings.mentionNotifications
        let _ = VGMessagesSettings.pinnedNotificationExceptions
        let _ = VGMessagesSettings.mentionNotificationExceptions
    }
}
