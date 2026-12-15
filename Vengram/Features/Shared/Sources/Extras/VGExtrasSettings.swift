import Foundation
import VGCore

// Settings of the Swiftgram-parity features (W5-SG). Declared in the light shared module because the
// upstream modules below the feature layer read them in their GHOST call sites (VGExtrasPolicy) and
// the notification service reads `hideAccountInNotifications`. Off = upstream behaviour.
// Defaults follow Swiftgram (owner's decision 2026-10-29, W6-SGD): what Swiftgram does always (or by a
// server flag that is on by default: `ytPip`, `qrLogin`) is on here too, the switch stays; what Swiftgram
// keeps off (`forceSystemSharing`, `hideAccountInNotifications`, the «В историю» tile shown) stays off.
public enum VGExtrasSettings {
    // MARK: Сообщения › Уведомления
    /// 4 h, 8 h and 1 day in the profile's «Уведомления» sheet, besides 1 h and 2 days.
    public static let extraMuteDurations = VGSetting<Bool>("extras.extraMuteDurations", default: true)
    /// A push never names the account it was delivered to, even with several accounts.
    public static let hideAccountInNotifications = VGSetting<Bool>("extras.hideAccountInNotifications", default: false, scope: .appGroup, flags: [.extensions])

    // MARK: Сообщения › Чаты
    /// An in-chat search the server found nothing for looks for the text inside words of the
    /// messages already on this device.
    public static let searchPartialWords = VGSetting<Bool>("extras.searchPartialWords", default: true)

    // MARK: Отправка › Ввод
    /// A long press on a mention suggestion inserts it followed by « @», so the next list opens.
    public static let mentionChain = VGSetting<Bool>("extras.mentionChain", default: true)
    /// No «Удерживайте, чтобы записать» tooltip after a tap on the microphone / camera button.
    public static let noRecordTooltip = VGSetting<Bool>("extras.noRecordTooltip", default: true)

    // MARK: Меню и жесты › Ссылки и «Поделиться»
    /// A tap on the picture of a link preview opens the picture, not the link.
    public static let linkPreviewOpensMedia = VGSetting<Bool>("extras.linkPreviewOpensMedia", default: true)
    /// «Переслать» and «Поделиться» in the menu of a long-pressed link.
    public static let linkMenuShare = VGSetting<Bool>("extras.linkMenuShare", default: true)
    /// Links in the description of a profile are tappable without Premium.
    public static let bioLinks = VGSetting<Bool>("extras.bioLinks", default: true)
    /// «Safari в приложении» and «Системный браузер» in Telegram's «Браузер» settings.
    public static let moreBrowsers = VGSetting<Bool>("extras.moreBrowsers", default: true)
    /// Every «Поделиться» opens the iOS share sheet at once (where the content may leave the app).
    public static let systemShareSheet = VGSetting<Bool>("extras.systemShareSheet", default: false)
    /// No «В историю» tile in the share sheet.
    public static let hideRepostToStory = VGSetting<Bool>("extras.hideRepostToStory", default: false)

    // MARK: Меню и жесты › Меню и выделение
    // «Данные сообщения (JSON)» was removed (owner, 2026-10-29); its stored value goes
    // (`extras.messageJson.removed.v1`).
    /// «В Избранное» and «Переслать без автора» on the selection panel.
    public static let selectionPanelButtons = VGSetting<Bool>("extras.selectionPanelButtons", default: true)

    // MARK: Сообщения › Группы и каналы
    /// «Администраторы» and «Подписчики» for every admin of a channel, «Администраторы» and
    /// «Участники» for every admin of a group (Telegram asks for the right to ban).
    public static let adminListsForAllAdmins = VGSetting<Bool>("extras.adminListsForAllAdmins", default: true)
    /// «Недавние действия» in a channel's profile and in the «…» menu of groups and channels.
    public static let recentActionsShortcut = VGSetting<Bool>("extras.recentActionsShortcut", default: true)
    /// «Администраторы» in the «…» menu of every group, for every member.
    public static let administratorsMenuItem = VGSetting<Bool>("extras.administratorsMenuItem", default: true)
    /// «Показать закреп» in the «…» menu: brings back a pinned message bar that was closed.
    public static let hiddenPinnedMenuItem = VGSetting<Bool>("extras.hiddenPinnedMenuItem", default: true)
    /// A custom restriction («Ограничить до…») picks a date and a time, not just a day.
    public static let restrictUntilTime = VGSetting<Bool>("extras.restrictUntilTime", default: true)
    /// The text of a restricted chat or message ends with its code («porn-ios»).
    public static let restrictionReasonCode = VGSetting<Bool>("extras.restrictionReasonCode", default: true)
    /// «Обсуждение» in the header of a channel with direct messages, next to «Сообщение» (upstream
    /// shows only «Сообщение» there).
    public static let discussionButton = VGSetting<Bool>("extras.discussionButton", default: true)

    // MARK: Оформление
    /// «Архивировать» / «Вернуть из архива» in the menu of a long-pressed chat.
    public static let archiveInChatMenu = VGSetting<Bool>("extras.archiveInChatMenu", default: true)
    /// No Premium offers (gift, upgrade, annual price) above the chat list.
    public static let hidePremiumOffers = VGSetting<Bool>("extras.hidePremiumOffers", default: true)
    /// Community translations of Telegram (Chinese variants, Japanese, Vietnamese, Hindi, Armenian)
    /// in the language list.
    public static let extraLanguages = VGSetting<Bool>("extras.extraLanguages", default: true)

    // MARK: Медиа › Загрузки и качество
    /// YouTube videos may go to picture-in-picture even when the server turns it off.
    public static let youTubePictureInPicture = VGSetting<Bool>("extras.youTubePictureInPicture", default: true)
    /// 1 GB cache limit and «1 час» for keeping media.
    public static let extraCacheOptions = VGSetting<Bool>("extras.extraCacheOptions", default: true)

    // MARK: Безопасность
    /// «Через 5 секунд» in the passcode auto-lock menu.
    public static let autolockFiveSeconds = VGSetting<Bool>("extras.autolockFiveSeconds", default: true)
    /// IP address and api_id in the details of a session.
    public static let sessionDetails = VGSetting<Bool>("extras.sessionDetails", default: true)
    /// «Подключить устройство» (QR login) even where the server hides it.
    public static let qrLoginAlways = VGSetting<Bool>("extras.qrLoginAlways", default: true)
    /// The alert about a session ended by the server names the likely reasons.
    public static let logoutReason = VGSetting<Bool>("extras.logoutReason", default: true)
    /// «Добавить аккаунт» in Settings with a single account too (upstream shows it from two).
    public static let addAccountRow = VGSetting<Bool>("extras.addAccountRow", default: true)

    static func declare() {
        let _ = VGExtrasSettings.extraMuteDurations
        let _ = VGExtrasSettings.hideAccountInNotifications
        let _ = VGExtrasSettings.searchPartialWords
        let _ = VGExtrasSettings.mentionChain
        let _ = VGExtrasSettings.noRecordTooltip
        let _ = VGExtrasSettings.linkPreviewOpensMedia
        let _ = VGExtrasSettings.linkMenuShare
        let _ = VGExtrasSettings.bioLinks
        let _ = VGExtrasSettings.moreBrowsers
        let _ = VGExtrasSettings.systemShareSheet
        let _ = VGExtrasSettings.hideRepostToStory
        let _ = VGExtrasSettings.selectionPanelButtons
        let _ = VGExtrasSettings.adminListsForAllAdmins
        let _ = VGExtrasSettings.recentActionsShortcut
        let _ = VGExtrasSettings.administratorsMenuItem
        let _ = VGExtrasSettings.hiddenPinnedMenuItem
        let _ = VGExtrasSettings.restrictUntilTime
        let _ = VGExtrasSettings.restrictionReasonCode
        let _ = VGExtrasSettings.archiveInChatMenu
        let _ = VGExtrasSettings.hidePremiumOffers
        let _ = VGExtrasSettings.extraLanguages
        let _ = VGExtrasSettings.youTubePictureInPicture
        let _ = VGExtrasSettings.extraCacheOptions
        let _ = VGExtrasSettings.autolockFiveSeconds
        let _ = VGExtrasSettings.sessionDetails
        let _ = VGExtrasSettings.qrLoginAlways
        let _ = VGExtrasSettings.logoutReason
        let _ = VGExtrasSettings.discussionButton
        let _ = VGExtrasSettings.addAccountRow
    }
}
