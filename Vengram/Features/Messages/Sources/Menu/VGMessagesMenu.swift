import Foundation
import UIKit
import Display
import Postbox
import SwiftSignalKit
import TelegramCore
import TelegramPresentationData
import AccountContext
import PresentationDataUtils
import ItemListUI
import TranslateUI
import VGCore
import VGSettingsUI
import VGFeaturesShared

/// Menu rows of the zone (PLAN §2.2): «Сообщения» › «Реклама и спойлеры», «Отправка», «Перевод»,
/// «Меню и жесты» and the «Чаты» / «Уведомления» sections of the category screen.
/// Order is sparse (step 100); titles are evaluated at display time.
enum VGMessagesMenu {
    static let rulesTab = VGMenuTabID("sending.rules")
    static let keywordsTab = VGMenuTabID("chats.keywords")
    static let localCreatorTab = VGMenuTabID("chats.localCreator")
    static let exceptionsTab = VGMenuTabID("notifications.exceptions")

    static let sendingTextSection = VGMenuSectionID("sending.text")
    static let sendingRepliesSection = VGMenuSectionID("sending.replies")
    static let sendingInputSection = VGMenuSectionID("sending.input")
    static let translationServiceSection = VGMenuSectionID("translation.service")
    static let gesturesSection = VGMenuSectionID("gestures.main")
    static let notificationsSection = VGMenuSectionID("notifications.main")

    static func register() {
        VGMessagesMenu.registerRestrictions()
        VGMessagesMenu.registerSending()
        VGMessagesMenu.registerTranslation()
        VGMessagesMenu.registerMenuAndGestures()
        VGMessagesMenu.registerChats()
        VGMessagesMenu.registerNotifications()
    }

    private static func toggle(_ id: String, section: VGMenuSectionID, order: Int, setting: VGSetting<Bool>, title: @escaping () -> String, subtitle: (() -> String)? = nil, isVisible: ((VGMenuContext) -> Bool)? = nil, keywords: @escaping () -> [String] = { [] }) -> VGMenuRow {
        return VGMenuRow(id: id, section: section, order: order, title: title, subtitle: subtitle, kind: .toggle(.global(setting)), isVisible: isVisible, searchKeywords: keywords)
    }

    // MARK: Restrictions

    private static func registerRestrictions() {
        let section = VGMenuSectionID.main(of: .messagesRestrictions)
        VGMenuRegistry.register(toggle("restrictions.blockAds", section: section, order: 500, setting: VGMessagesSettings.blockAds, title: { VGStrings.Restrictions.Menu.blockAds }, subtitle: { VGStrings.Restrictions.Menu.blockAdsInfo }))
        VGMenuRegistry.register(toggle("restrictions.revealSpoilers", section: section, order: 700, setting: VGMessagesSettings.revealSpoilers, title: { VGStrings.Restrictions.Menu.revealSpoilers }, subtitle: { VGStrings.Restrictions.Menu.revealSpoilersInfo }))
    }

    // MARK: Sending

    private static func registerSending() {
        let screen = VGMenuScreenID.tab(.messagesSending)
        VGMenuRegistry.register(section: VGMenuSectionDescriptor(id: VGMessagesMenu.sendingTextSection, screen: screen, order: 300, header: { VGStrings.Sending.Menu.textHeader }, footer: { _ in VGStrings.Sending.Menu.textFooter }))
        VGMenuRegistry.register(section: VGMenuSectionDescriptor(id: VGMessagesMenu.sendingRepliesSection, screen: screen, order: 400, header: { VGStrings.Sending.Menu.repliesHeader }))
        VGMenuRegistry.register(section: VGMenuSectionDescriptor(id: VGMessagesMenu.sendingInputSection, screen: screen, order: 500, header: { VGStrings.Sending.Menu.inputHeader }))

        VGMenuRegistry.register(VGMenuRow(id: "sending.preview", section: .preview(of: .messagesSending), order: 100, title: { "" }, kind: .preview(.miniChat(VGMiniChatConfiguration(scope: "sending", height: 150.0, content: { context in
            return VGSendingPreview.content(context)
        })))))

        let text = VGMessagesMenu.sendingTextSection
        VGMenuRegistry.register(toggle("sending.wordReplacement", section: text, order: 100, setting: VGMessagesSettings.wordReplacement, title: { VGStrings.Sending.Menu.wordReplacement }, subtitle: { VGStrings.Sending.Menu.wordReplacementInfo }, keywords: { [VGStrings.Sending.Menu.keywordText] }))
        VGMenuRegistry.register(tab: VGMenuTabDescriptor(id: VGMessagesMenu.rulesTab, parent: screen, title: { VGStrings.Sending.Rules.title }, makeScreen: { context in
            return vgMakeReplacementRulesScreen(menuContext: context)
        }))
        VGMenuRegistry.register(VGMenuRow(id: "sending.rules", section: text, order: 200, title: { VGStrings.Sending.Menu.rules }, kind: .tab(VGMessagesMenu.rulesTab), isVisible: { _ in VGMessagesSettings.wordReplacement.value }, label: { _ in
            return VGStrings.Sending.Menu.rulesCount(count: VGOutgoingPipeline.replacementRules.value.count)
        }))
        VGMenuRegistry.register(toggle("sending.antiCaps", section: text, order: 300, setting: VGMessagesSettings.antiCaps, title: { VGStrings.Sending.Menu.antiCaps }, subtitle: { VGStrings.Sending.Menu.antiCapsInfo }))
        VGMenuRegistry.register(toggle("sending.hyperlink", section: text, order: 600, setting: VGMessagesSettings.hyperlinkSpoof, title: { VGStrings.Sending.Menu.hyperlink }, subtitle: { VGStrings.Sending.Menu.hyperlinkInfo }))
        VGMenuRegistry.register(VGMenuRow(id: "sending.hyperlinkTarget", section: text, order: 700, title: { VGStrings.Sending.Menu.hyperlinkTarget }, kind: .action({ context in
            VGHyperlinkTarget.edit(menuContext: context)
        }), isVisible: { _ in VGMessagesSettings.hyperlinkSpoof.value }, label: { context in
            return VGHyperlinkTarget.label(menuContext: context)
        }))

        let replies = VGMessagesMenu.sendingRepliesSection
        VGMenuRegistry.register(toggle("sending.autoQuote", section: replies, order: 100, setting: VGMessagesSettings.autoQuoteReply, title: { VGStrings.Sending.Menu.autoQuote }, subtitle: { VGStrings.Sending.Menu.autoQuoteInfo }))
        VGMenuRegistry.register(toggle("sending.autoQuoteSkipComments", section: replies, order: 200, setting: VGMessagesSettings.autoQuoteSkipComments, title: { VGStrings.Sending.Menu.autoQuoteSkipComments }, isVisible: { _ in VGMessagesSettings.autoQuoteReply.value }))
        VGMenuRegistry.register(toggle("sending.anonymousStickers", section: replies, order: 300, setting: VGMessagesSettings.anonymousStickers, title: { VGStrings.Sending.Menu.anonymousStickers }, subtitle: { VGStrings.Sending.Menu.anonymousStickersInfo }))
        VGMenuRegistry.register(toggle("sending.withoutVia", section: replies, order: 400, setting: VGMessagesSettings.sendWithoutViaBot, title: { VGStrings.Sending.Menu.withoutVia }, subtitle: { VGStrings.Sending.Menu.withoutViaInfo }))
        VGMenuRegistry.register(toggle("sending.keepCaption", section: replies, order: 500, setting: VGMessagesSettings.keepInlineBotCaption, title: { VGStrings.Sending.Menu.keepCaption }, isVisible: { _ in VGMessagesSettings.sendWithoutViaBot.value }))

        let input = VGMessagesMenu.sendingInputSection
        VGMenuRegistry.register(toggle("sending.sendOnReturn", section: input, order: 100, setting: VGMessagesSettings.sendOnReturn, title: { VGStrings.Sending.Menu.sendOnReturn }, subtitle: { VGStrings.Sending.Menu.sendOnReturnInfo }))
        VGMenuRegistry.register(toggle("sending.hideSendAs", section: input, order: 200, setting: VGMessagesSettings.hideSendAsButton, title: { VGStrings.Sending.Menu.hideSendAs }))
    }

    // MARK: Translation

    private static func registerTranslation() {
        let screen = VGMenuScreenID.tab(.messagesTranslation)
        VGMenuRegistry.register(section: VGMenuSectionDescriptor(id: VGMessagesMenu.translationServiceSection, screen: screen, order: 300, footer: { _ in VGStrings.Translation.Menu.serviceFooter }))

        // An incoming message in another language shows the quick translate button (when it is on),
        // the outgoing one the translation before sending.
        VGMenuRegistry.register(VGMenuRow(id: "translation.preview", section: .preview(of: .messagesTranslation), order: 100, title: { "" }, kind: .preview(.miniChat(VGMiniChatConfiguration(scope: "translation", height: 200.0, content: { _ in
            return VGMiniChatContent(header: nil, messages: [
                VGPreviewMessage(id: 1, isOutgoing: false, text: VGStrings.Translation.Preview.incoming, ageSeconds: 120),
                VGPreviewMessage(id: 2, isOutgoing: true, text: VGStrings.Translation.Preview.result, reply: VGPreviewReply(author: VGStrings.Translation.Preview.input, text: VGStrings.Translation.Preview.source), ageSeconds: 60)
            ])
        })))))

        VGMenuRegistry.register(VGMenuRow(id: "translation.service", section: VGMessagesMenu.translationServiceSection, order: 100, title: { VGStrings.Translation.Menu.service }, kind: .action({ context in
            VGTranslationMenu.chooseService(menuContext: context)
        }), searchKeywords: { [VGStrings.Translation.Menu.keyword] }, label: { _ in
            return VGTranslationMenu.serviceTitle(VGTranslationServiceKind(rawValue: VGMessagesSettings.translationService.value) ?? .telegram)
        }))

        let main = VGMenuSectionID.main(of: .messagesTranslation)
        VGMenuRegistry.register(toggle("translation.quickButton", section: main, order: 100, setting: VGMessagesSettings.quickTranslateButton, title: { VGStrings.Translation.Menu.quickButton }, subtitle: { VGStrings.Translation.Menu.quickButtonInfo }))
        VGMenuRegistry.register(toggle("translation.beforeSending", section: main, order: 200, setting: VGMessagesSettings.translateBeforeSending, title: { VGStrings.Translation.Menu.beforeSending }, subtitle: { VGStrings.Translation.Menu.beforeSendingInfo }))
        VGMenuRegistry.register(VGMenuRow(id: "translation.beforeSendingLanguage", section: main, order: 300, title: { VGStrings.Translation.Menu.beforeSendingLanguage }, kind: .choice(.global(VGMessagesSettings.translateBeforeSendingLanguage), options: VGTranslationMenu.languageOptions()), isVisible: { _ in VGMessagesSettings.translateBeforeSending.value }))
        VGMenuRegistry.register(toggle("translation.photo", section: main, order: 400, setting: VGMessagesSettings.photoTranslation, title: { VGStrings.Translation.Menu.photo }, subtitle: { VGStrings.Translation.Menu.photoInfo }))
        VGMenuRegistry.register(VGMenuRow(id: "translation.telegramSettings", section: main, order: 500, title: { VGStrings.Translation.Menu.telegramSettings }, subtitle: { VGStrings.Translation.Menu.telegramSettingsInfo }, kind: .action({ context in
            if let make = VGSettingsUIEnvironment.shared.makeTelegramLanguageController {
                context.push(make(context.context))
            }
        }), isVisible: { _ in VGSettingsUIEnvironment.shared.makeTelegramLanguageController != nil }))
    }

    // MARK: Menu and gestures

    private static func registerMenuAndGestures() {
        let main = VGMenuSectionID.main(of: .messagesMenuGestures)
        // The items themselves (show / hide, order by ≡) are a screen of their own since OWN1108-B item 12:
        // the row «Пункты меню» right below is VGInterface's (it owns the reorderable list).
        VGMenuRegistry.register(toggle("messageMenu.custom", section: main, order: 100, setting: VGMessagesSettings.customMessageMenu, title: { VGStrings.MessageMenu.Menu.custom }, subtitle: { VGStrings.MessageMenu.Menu.customInfo }))

        VGMenuRegistry.register(section: VGMenuSectionDescriptor(id: VGMessagesMenu.gesturesSection, screen: .tab(.messagesMenuGestures), order: 300, header: { VGStrings.Gestures.Menu.header }))
        VGMenuRegistry.register(toggle("gestures.doubleTapToEdit", section: VGMessagesMenu.gesturesSection, order: 100, setting: VGMessagesSettings.doubleTapToEdit, title: { VGStrings.Gestures.Menu.doubleTapToEdit }, subtitle: { VGStrings.Gestures.Menu.doubleTapToEditInfo }))
        VGMenuRegistry.register(toggle("gestures.disableVideoPipSwipe", section: VGMessagesMenu.gesturesSection, order: 200, setting: VGMessagesSettings.disableVideoPipSwipe, title: { VGStrings.Gestures.Menu.disableVideoPipSwipe }, subtitle: { VGStrings.Gestures.Menu.disableVideoPipSwipeInfo }))
    }

    // MARK: Chats

    private static func registerChats() {
        let section = VGMenuSectionID.messagesChats
        VGMenuRegistry.register(toggle("chats.unlimitedSearch", section: section, order: 200, setting: VGMessagesSettings.unlimitedSearchHistory, title: { VGStrings.Chats.Menu.unlimitedSearch }, subtitle: { VGStrings.Chats.Menu.unlimitedSearchInfo }))
        VGMenuRegistry.register(toggle("chats.hideGreeting", section: section, order: 300, setting: VGMessagesSettings.hideGreetingSticker, title: { VGStrings.Chats.Menu.hideGreeting }, subtitle: { VGStrings.Chats.Menu.hideGreetingInfo }))
        VGMenuRegistry.register(toggle("chats.keywordFilter", section: section, order: 400, setting: VGMessagesSettings.keywordFilter, title: { VGStrings.Chats.Menu.keywordFilter }, subtitle: { VGStrings.Chats.Menu.keywordFilterInfo }))
        VGMenuRegistry.register(tab: VGMenuTabDescriptor(id: VGMessagesMenu.keywordsTab, parent: .category(.messages), title: { VGStrings.Chats.Keywords.title }, makeScreen: { context in
            return vgMakeKeywordsScreen(menuContext: context)
        }))
        VGMenuRegistry.register(VGMenuRow(id: "chats.keywords", section: section, order: 500, title: { VGStrings.Chats.Menu.keywords }, kind: .tab(VGMessagesMenu.keywordsTab), isVisible: { _ in VGMessagesSettings.keywordFilter.value }, label: { _ in
            return VGStrings.Chats.Menu.keywordsCount(count: VGMessagesSettings.keywords.value.count)
        }))
        VGMenuRegistry.register(toggle("chats.hideChannelButton", section: section, order: 600, setting: VGMessagesSettings.hideChannelBottomButton, title: { VGStrings.Chats.Menu.hideChannelButton }, subtitle: { VGStrings.Chats.Menu.hideChannelButtonInfo }))
        // One switch for channels and forum topics (2026-10-27).
        VGMenuRegistry.register(toggle("chats.noNext", section: section, order: 700, setting: VGMessagesSettings.disableScrollToNext, title: { VGStrings.Chats.Menu.noNext }, subtitle: { VGStrings.Chats.Menu.noNextInfo }))
        VGMenuRegistry.register(toggle("chats.noDeleteEffect", section: section, order: 900, setting: VGMessagesSettings.disableDeleteEffect, title: { VGStrings.Chats.Menu.noDeleteEffect }, subtitle: { VGStrings.Chats.Menu.noDeleteEffectInfo }))
        VGMenuRegistry.register(toggle("chats.hideRecordButton", section: section, order: 1000, setting: VGMessagesSettings.hideRecordButton, title: { VGStrings.Chats.Menu.hideRecordButton }, subtitle: { VGStrings.Chats.Menu.hideRecordButtonInfo }))
        VGMenuRegistry.register(tab: VGMenuTabDescriptor(id: VGMessagesMenu.localCreatorTab, parent: .category(.messages), title: { VGStrings.Chats.LocalCreator.title }, makeScreen: { context in
            return vgMakeLocalCreatorScreen(menuContext: context)
        }))
        VGMenuRegistry.register(VGMenuRow(id: "chats.localCreator", section: section, order: 1100, title: { VGStrings.Chats.Menu.localCreator }, subtitle: { VGStrings.Chats.Menu.localCreatorInfo }, kind: .tab(VGMessagesMenu.localCreatorTab), label: { context in
            return VGStrings.Chats.Menu.localCreatorCount(count: VGMessagesSettings.localCreatorChannels.value(for: context.accountID).count)
        }))
        // «Безлимитные закрепы» have no switch (always on, owner's decision 2026-10-22). The section
        // ends with what the user has to know about them: where they work and that the pins beyond
        // Telegram's limit stay on this device. Found by search as «закрепы».
        VGMenuRegistry.register(VGMenuRow(id: "chats.unlimitedPins", section: section, order: 10000, title: { VGStrings.Chats.Menu.unlimitedPins }, subtitle: { VGStrings.Chats.Menu.unlimitedPinsInfo }, kind: .custom({ context in
            return ItemListTextItem(presentationData: context.itemListPresentationData, text: .plain(VGStrings.Chats.Menu.unlimitedPinsInfo), sectionId: context.sectionId)
        }), searchKeywords: { [VGStrings.Chats.Menu.keywordPins] }))
    }

    // MARK: Notifications

    private static func registerNotifications() {
        VGMenuRegistry.register(section: VGMenuSectionDescriptor(id: VGMessagesMenu.notificationsSection, screen: .category(.messages), order: 400, header: { VGStrings.Notifications.Menu.header }, footer: { _ in VGStrings.Notifications.Menu.footer }))
        let options = [
            VGMenuChoiceOption(value: VGNotificationDeliveryMode.standard.rawValue, title: { VGStrings.Notifications.Menu.modeStandard }),
            VGMenuChoiceOption(value: VGNotificationDeliveryMode.silent.rawValue, title: { VGStrings.Notifications.Menu.modeSilent }),
            VGMenuChoiceOption(value: VGNotificationDeliveryMode.disabled.rawValue, title: { VGStrings.Notifications.Menu.modeDisabled })
        ]
        let section = VGMessagesMenu.notificationsSection
        VGMenuRegistry.register(VGMenuRow(id: "notifications.pinned", section: section, order: 100, title: { VGStrings.Notifications.Menu.pinned }, kind: .choice(.global(VGMessagesSettings.pinnedNotifications), options: options)))
        VGMenuRegistry.register(VGMenuRow(id: "notifications.mentions", section: section, order: 200, title: { VGStrings.Notifications.Menu.mentions }, kind: .choice(.global(VGMessagesSettings.mentionNotifications), options: options)))
        VGMenuRegistry.register(tab: VGMenuTabDescriptor(id: VGMessagesMenu.exceptionsTab, parent: .category(.messages), title: { VGStrings.Notifications.Exceptions.title }, makeScreen: { context in
            return vgMakeNotificationExceptionsScreen(menuContext: context)
        }))
        VGMenuRegistry.register(VGMenuRow(id: "notifications.exceptions", section: section, order: 300, title: { VGStrings.Notifications.Menu.exceptions }, kind: .tab(VGMessagesMenu.exceptionsTab), label: { context in
            return VGStrings.Notifications.Menu.exceptionsCount(count: VGNotificationExceptions.peerKeys(accountId: context.accountID).count)
        }))
    }
}

/// «было → станет» on a real bubble: the sample text run through the enabled stages.
enum VGSendingPreview {
    static func content(_ context: VGMenuContext) -> VGMiniChatContent {
        let sample = VGStrings.Sending.Preview.sample
        let configuration = VGOutgoingPipeline.configuration(accountId: context.accountID)
        let pipelineContext = VGTextPipelineContext(isBot: false, isSavedMessages: false, isVerbatim: false)
        let result = VGOutgoingPipeline.run(VGOutgoingText(text: sample, entities: []), configuration: configuration, context: pipelineContext, hyperlinkTarget: nil)
        return VGMiniChatContent(header: nil, messages: [
            VGPreviewMessage(id: 1, isOutgoing: true, text: result.text, reply: VGPreviewReply(author: VGStrings.Sending.Preview.before, text: sample), ageSeconds: 60)
        ])
    }
}
