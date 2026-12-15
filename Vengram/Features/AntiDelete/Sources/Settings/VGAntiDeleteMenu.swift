import Foundation
import UIKit
import Display
import TelegramCore
import AccountContext
import VGCore
import VGSettingsUI
import VGFeaturesShared

// Menu rows of «Сообщения › Удалённые и изменённые», the «Сообщения» preview and the bookmark rows
// in «Меню и жесты». One place per setting; titles are computed at display time.

extension VGMenuTabID {
    static let antiDeleteHistory = VGMenuTabID("antiDelete.history")
    static let antiDeleteExclusions = VGMenuTabID("antiDelete.exclusions")
    static let bookmarksAll = VGMenuTabID("bookmarks.all")
}

extension VGMenuSectionID {
    static let antiDeleteEdits = VGMenuSectionID("antiDelete.edits")
    static let antiDeleteStorage = VGMenuSectionID("antiDelete.storage")
}

enum VGAntiDeleteMenu {
    private static var capturesAnything: Bool {
        return VGAntiDeleteSettings.enabled.value || VGAntiDeleteSettings.keepOwn.value || VGAntiDeleteSettings.keepSelfDestructing.value
    }

    private static func percent(_ value: Double) -> String {
        return VGStrings.AntiDelete.Menu.percent(value: "\(Int(value.rounded()))")
    }

    static func register() {
        let main = VGMenuSectionID.main(of: .messagesAntiDelete)

        // MARK: Previews

        VGMenuRegistry.register(VGMenuRow(
            id: "antiDelete.categoryPreview",
            section: .messagesPreview,
            order: 100,
            title: { "" },
            kind: .preview(.miniChat(VGMiniChatConfiguration(scope: "antiDelete", height: 300.0, content: { context in
                return VGAntiDeleteMenu.previewContent(context)
            })))
        ))
        VGMenuRegistry.register(VGMenuRow(
            id: "antiDelete.preview",
            section: .preview(of: .messagesAntiDelete),
            order: 100,
            title: { "" },
            kind: .preview(.miniChat(VGMiniChatConfiguration(scope: "antiDelete", height: 300.0, content: { context in
                return VGAntiDeleteMenu.previewContent(context)
            })))
        ))

        // MARK: Deleted messages

        VGMenuRegistry.register(VGMenuRow(
            id: "antiDelete.enabled",
            section: main,
            order: 100,
            title: { VGStrings.AntiDelete.Menu.enabled },
            subtitle: { VGStrings.AntiDelete.Menu.enabledInfo },
            kind: .toggle(.global(VGAntiDeleteSettings.enabled)),
            searchKeywords: { [VGStrings.AntiDelete.Menu.keywords] }
        ))
        VGMenuRegistry.register(VGMenuRow(
            id: "antiDelete.keepOwn",
            section: main,
            order: 200,
            title: { VGStrings.AntiDelete.Menu.keepOwn },
            subtitle: { VGStrings.AntiDelete.Menu.keepOwnInfo },
            kind: .toggle(.global(VGAntiDeleteSettings.keepOwn))
        ))
        // Vengram: no «keep self-destructing media» row (it overrides the sender's choice).
        VGMenuRegistry.register(VGMenuRow(
            id: "antiDelete.secretChats",
            section: main,
            order: 400,
            title: { VGStrings.AntiDelete.Menu.secretChats },
            subtitle: { VGStrings.AntiDelete.Menu.secretChatsInfo },
            kind: .toggle(.global(VGAntiDeleteSettings.secretChats)),
            isVisible: { _ in VGAntiDeleteMenu.capturesAnything || VGAntiDeleteSettings.editHistory.value }
        ))
        VGMenuRegistry.register(VGMenuRow(
            id: "antiDelete.keepMedia",
            section: main,
            order: 500,
            title: { VGStrings.AntiDelete.Menu.keepMedia },
            subtitle: { VGStrings.AntiDelete.Menu.keepMediaInfo },
            kind: .toggle(.global(VGAntiDeleteSettings.keepMedia)),
            isVisible: { _ in VGAntiDeleteMenu.capturesAnything }
        ))
        VGMenuRegistry.register(VGMenuRow(
            id: "antiDelete.transparency",
            section: main,
            order: 600,
            title: { VGStrings.AntiDelete.Menu.transparency },
            kind: .slider(.global(VGAntiDeleteSettings.transparency), range: VGAntiDeleteSettings.transparencyRange, step: 5.0, format: { value in
                return VGAntiDeleteMenu.percent(value)
            })
        ))
        // A reply to a deleted message needs no setting: it always goes as AyuGram's pseudo-reply
        // (an ordinary message with the quote on top) — the preview and «Сохранять удалённые» say so.

        // MARK: Edits and local edits — one section (owner, 2026-10-27: «сожмём вкладку»)

        VGMenuRegistry.register(section: VGMenuSectionDescriptor(id: .antiDeleteEdits, screen: .tab(.messagesAntiDelete), order: 300, header: { VGStrings.AntiDelete.Menu.editsHeader }, footer: { _ in VGStrings.AntiDelete.Menu.editsFooter }))
        VGMenuRegistry.register(VGMenuRow(
            id: "antiDelete.editHistory",
            section: .antiDeleteEdits,
            order: 100,
            title: { VGStrings.AntiDelete.Menu.editHistory },
            subtitle: { VGStrings.AntiDelete.Menu.editHistoryInfo },
            kind: .toggle(.global(VGAntiDeleteSettings.editHistory)),
            searchKeywords: { [VGStrings.AntiDelete.Menu.editKeywords] }
        ))
        VGMenuRegistry.register(VGMenuRow(
            id: "antiDelete.editHistoryInline",
            section: .antiDeleteEdits,
            order: 200,
            title: { VGStrings.AntiDelete.Menu.editHistoryInline },
            subtitle: { VGStrings.AntiDelete.Menu.editHistoryInlineInfo },
            kind: .toggle(.global(VGAntiDeleteSettings.editHistoryInline)),
            isVisible: { _ in VGAntiDeleteSettings.editHistory.value }
        ))
        VGMenuRegistry.register(VGMenuRow(
            id: "antiDelete.versionsTransparency",
            section: .antiDeleteEdits,
            order: 300,
            title: { VGStrings.AntiDelete.Menu.versionsTransparency },
            kind: .slider(.global(VGAntiDeleteSettings.versionsTransparency), range: VGAntiDeleteSettings.transparencyRange, step: 5.0, format: { value in
                return VGAntiDeleteMenu.percent(value)
            }),
            isVisible: { _ in VGAntiDeleteSettings.editHistory.value && VGAntiDeleteSettings.editHistoryInline.value }
        ))

        VGMenuRegistry.register(VGMenuRow(
            id: "antiDelete.localEdit",
            section: .antiDeleteEdits,
            order: 500,
            title: { VGStrings.AntiDelete.Menu.localEdit },
            subtitle: { VGStrings.AntiDelete.Menu.localEditInfo },
            kind: .toggle(.global(VGAntiDeleteSettings.localEdit))
        ))

        // MARK: Storage

        VGMenuRegistry.register(section: VGMenuSectionDescriptor(id: .antiDeleteStorage, screen: .tab(.messagesAntiDelete), order: 600, header: { VGStrings.AntiDelete.Menu.storageHeader }, footer: { _ in VGStrings.AntiDelete.Menu.autoClearFooter }))
        VGMenuRegistry.register(
            tab: VGMenuTabDescriptor(
                id: .antiDeleteHistory,
                parent: .tab(.messagesAntiDelete),
                title: { VGStrings.AntiDelete.History.title },
                makeScreen: { context in
                    return vgMakeAntiDeleteHistoryController(context: context.context, kind: .deleted)
                },
                searchKeywords: { [VGStrings.AntiDelete.Menu.historyKeywords] }
            ),
            linkIn: .antiDeleteStorage,
            order: 100,
            subtitle: { VGStrings.AntiDelete.Menu.historyInfo },
            icon: .bundle("Chat/Context Menu/Time"),
            label: { context in
                let deleted = VGAntiDeleteAccounts.shared.summary(account: context.context.account.id, kind: .deleted).totalCount
                let edited = VGAntiDeleteAccounts.shared.summary(account: context.context.account.id, kind: .edited).totalCount
                if deleted + edited == 0 {
                    return nil
                }
                return "\(deleted + edited)"
            }
        )
        VGMenuRegistry.register(
            tab: VGMenuTabDescriptor(
                id: .antiDeleteExclusions,
                parent: .tab(.messagesAntiDelete),
                title: { VGStrings.AntiDelete.Exclusions.title },
                makeScreen: { context in
                    return vgMakeAntiDeleteExclusionsController(context: context.context)
                },
                searchKeywords: { [VGStrings.AntiDelete.Menu.exclusionsKeywords] }
            ),
            linkIn: .antiDeleteStorage,
            order: 200,
            subtitle: { VGStrings.AntiDelete.Menu.exclusionsInfo },
            icon: .bundle("Chat/Context Menu/Ban"),
            label: { context in
                let account = context.accountID
                var count = VGAntiDeleteSettings.excludedPeers.value(for: account).count + VGAntiDeleteSettings.excludedFolders.value(for: account).count
                for setting in [VGAntiDeleteSettings.excludeGroups, VGAntiDeleteSettings.excludeBots, VGAntiDeleteSettings.excludeChannels] where setting.value {
                    count += 1
                }
                return count == 0 ? nil : "\(count)"
            }
        )
        VGMenuRegistry.register(VGMenuRow(
            id: "antiDelete.autoClear",
            section: .antiDeleteStorage,
            order: 300,
            title: { VGStrings.AntiDelete.Menu.autoClear },
            icon: .bundle("Chat/Context Menu/Timer"),
            kind: .choice(.global(VGAntiDeleteSettings.autoClear), options: VGAntiDeleteRetention.allCases.map { retention in
                return VGMenuChoiceOption(value: retention.rawValue, title: { VGAntiDeleteMenu.retentionTitle(retention) })
            })
        ))

        // MARK: Bookmarks («Меню и жесты»)

        let gestures = VGMenuSectionID.main(of: .messagesMenuGestures)
        VGMenuRegistry.register(VGMenuRow(
            id: "bookmarks.enabled",
            section: gestures,
            order: 800,
            title: { VGStrings.Bookmarks.Menu.enabled },
            subtitle: { VGStrings.Bookmarks.Menu.enabledInfo },
            icon: .bundle("Chat/Context Menu/Tag"),
            kind: .toggle(.global(VGBookmarkSettings.enabled)),
            searchKeywords: { [VGStrings.Bookmarks.Menu.keywords] }
        ))
        VGMenuRegistry.register(
            tab: VGMenuTabDescriptor(
                id: .bookmarksAll,
                parent: .tab(.messagesMenuGestures),
                title: { VGStrings.Bookmarks.All.title },
                makeScreen: { context in
                    return vgMakeBookmarksController(context: context.context, peerId: nil)
                },
                searchKeywords: { [VGStrings.Bookmarks.Menu.keywords] }
            ),
            linkIn: gestures,
            order: 900,
            subtitle: { VGStrings.Bookmarks.Menu.allInfo },
            icon: .bundle("Chat/Context Menu/ReadingList")
        )
    }

    static func retentionTitle(_ retention: VGAntiDeleteRetention) -> String {
        switch retention {
        case .never:
            return VGStrings.AntiDelete.AutoClear.never
        case .day:
            return VGStrings.AntiDelete.AutoClear.day
        case .week:
            return VGStrings.AntiDelete.AutoClear.week
        case .month:
            return VGStrings.AntiDelete.AutoClear.month
        case .quarter:
            return VGStrings.AntiDelete.AutoClear.quarter
        case .year:
            return VGStrings.AntiDelete.AutoClear.year
        }
    }

    /// The «Сообщения» preview, as the chat shows it with the current switches: while deleted
    /// messages are kept, a deleted one with the current transparency and a reply to it exactly as
    /// it is sent — AyuGram's pseudo-reply, the quote on top (no author line: a one-to-one chat with
    /// that author); with them off neither exists, as in Telegram. The edited message carries the
    /// history mark only while the history is kept.
    static func previewContent(_ context: VGMenuContext) -> VGMiniChatContent {
        let keepsDeleted = VGAntiDeleteSettings.enabled.value
        let deletedText = VGStrings.AntiDelete.Preview.deletedText
        let transparency = context.displayValue(.global(VGAntiDeleteSettings.transparency))
        var messages: [VGPreviewMessage] = []
        messages.append(VGPreviewMessage(id: 1, isOutgoing: false, text: VGStrings.AntiDelete.Preview.firstText, ageSeconds: 900))
        if keepsDeleted {
            messages.append(VGPreviewMessage(id: 2, isOutgoing: false, text: deletedText, alpha: VGAntiDeleteSettings.alpha(forTransparency: transparency), mark: VGPreviewMark(statusText: VGAntiDeleteDecorations.deletedMark), ageSeconds: 840))
        }
        let historyMark: VGPreviewMark? = VGAntiDeleteSettings.editHistory.value ? VGPreviewMark(statusText: VGAntiDeleteDecorations.historyMark(versionCount: 1)) : nil
        messages.append(VGPreviewMessage(id: 3, isOutgoing: false, text: VGStrings.AntiDelete.Preview.editedText, isEdited: true, mark: historyMark, ageSeconds: 600))
        if keepsDeleted {
            messages.append(VGPreviewMessage(id: 4, isOutgoing: true, text: VGStrings.AntiDelete.Preview.replyText, quote: deletedText, ageSeconds: 300))
        }
        return VGMiniChatContent(header: VGMiniChatContent.sampleHeader(), messages: messages)
    }
}
