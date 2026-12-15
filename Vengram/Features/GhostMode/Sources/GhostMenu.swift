import Foundation
import UIKit
import Display
import SwiftSignalKit
import TelegramCore
import TelegramPresentationData
import AccountContext
import ItemListUI
import PresentationDataUtils
import AlertUI
import VGCore
import VGSettingsUI
import VGFeaturesShared

extension VGMenuTabID {
    static let ghostActivities = VGMenuTabID("ghostMode.activities")
}

extension VGMenuSectionID {
    static let ghostActivitiesMain = VGMenuSectionID("ghostMode.activities.main")
    static let ghostExceptionTypes = VGMenuSectionID("ghostMode.exceptions.types")
}

/// Rows of the «Приватность» category (PLAN §2.1): preview, the ghost-mode group and its rows, the
/// exceptions and send-delay tabs, «Следы»; plus «Скрыть сообщения заблокированных» in the
/// «Сообщения › Чаты» section where PLAN §2.2 puts it.
enum VGGhostMenu {
    static func register() {
        VGGhostPreview.register()
        VGGhostMenu.registerGhostSection()
        VGGhostMenu.registerActivitiesTab()
        VGGhostMenu.registerExceptionsTab()
        VGGhostMenu.registerSendDelayTab()
        VGGhostMenu.registerTraces()
        VGGhostMenu.registerChatsSection()
    }

    // MARK: Ghost mode

    private static func registerGhostSection() {
        let section = VGMenuSectionID.privacyGhostMode

        VGMenuRegistry.register(VGMenuRow(
            id: "ghostMode.group",
            section: section,
            order: 100,
            title: { VGStrings.GhostMode.Menu.group },
            subtitle: { VGStrings.GhostMode.Menu.groupInfo },
            kind: .expandableGroup(master: .account(VGGhostSettings.isEnabled), children: [
                VGMenuRow(id: "ghostMode.hideReadReceipts", section: section, order: 100, title: { VGStrings.GhostMode.Menu.hideReadReceipts }, subtitle: { VGStrings.GhostMode.Menu.hideReadReceiptsInfo }, kind: .toggle(.account(VGGhostSettings.hideReadReceipts)), searchKeywords: { [VGStrings.GhostMode.Menu.keywordRead] }),
                VGMenuRow(id: "ghostMode.hideStoryViews", section: section, order: 200, title: { VGStrings.GhostMode.Menu.hideStoryViews }, subtitle: { VGStrings.GhostMode.Menu.hideStoryViewsInfo }, kind: .toggle(.account(VGGhostSettings.hideStoryViews)), searchKeywords: { [VGStrings.GhostMode.Menu.keywordStories] }),
                VGMenuRow(id: "ghostMode.hideOnline", section: section, order: 300, title: { VGStrings.GhostMode.Menu.hideOnline }, subtitle: { VGStrings.GhostMode.Menu.hideOnlineInfo }, kind: .toggle(.account(VGGhostSettings.hideOnline)), searchKeywords: { [VGStrings.GhostMode.Menu.keywordOnline] }),
                VGMenuRow(id: "ghostMode.hideTyping", section: section, order: 400, title: { VGStrings.GhostMode.Menu.hideTyping }, subtitle: { VGStrings.GhostMode.Menu.hideTypingInfo }, kind: .toggle(.account(VGGhostSettings.hideTyping)), searchKeywords: { [VGStrings.GhostMode.Menu.keywordTyping] })
            ]),
            searchKeywords: { [VGStrings.GhostMode.Menu.keywordGhost] }
        ))

        VGMenuRegistry.register(VGMenuRow(
            id: "ghostMode.readOnAction",
            section: section,
            order: 300,
            title: { VGStrings.GhostMode.Menu.readOnAction },
            subtitle: { VGStrings.GhostMode.Menu.readOnActionInfo },
            kind: .toggle(.account(VGGhostSettings.readOnAction)),
            isEnabled: { context in
                return VGGhostSettings.isEnabled.value(for: context.accountID)
            }
        ))

        VGMenuRegistry.register(VGMenuRow(
            id: "ghostMode.alwaysOnline",
            section: section,
            order: 400,
            title: { VGStrings.GhostMode.Menu.alwaysOnline },
            subtitle: { VGStrings.GhostMode.Menu.alwaysOnlineInfo },
            kind: .toggle(.account(VGGhostSettings.alwaysOnline)),
            searchKeywords: { [VGStrings.GhostMode.Menu.keywordOnline] },
            // Grey while ghost mode hides "online": the switch must not look active when it is not.
            isEnabled: { context in
                return !VGGhostPolicy.isFunctionOn(.online, account: context.accountID)
            }
        ))

        VGMenuRegistry.register(VGMenuRow(
            id: "ghostMode.readLocally",
            section: section,
            order: 700,
            title: { VGStrings.GhostMode.Menu.readLocally },
            subtitle: { VGStrings.GhostMode.Menu.readLocallyInfo },
            icon: .bundle("Chat/Context Menu/ReadAll"),
            kind: .action({ context in
                VGGhostMenu.confirm(context, title: VGStrings.GhostMode.Menu.readLocallyConfirmTitle, text: VGStrings.GhostMode.Menu.readLocallyConfirmText, action: VGStrings.GhostMode.Menu.readLocally, perform: {
                    let accountContext = context.context
                    let _ = (VGGhostReadAll.readLocally(context: accountContext)
                    |> deliverOnMainQueue).start(next: { count in
                        context.presentToast(VGStrings.GhostMode.Menu.readLocallyDone(count: count))
                    })
                })
            }),
            searchKeywords: { [VGStrings.GhostMode.Menu.keywordRead] },
            label: { context in
                let count = VGGhostReadLedger.shared.localReadCount(account: context.accountID)
                return count > 0 ? "\(count)" : nil
            }
        ))

        VGMenuRegistry.register(VGMenuRow(
            id: "ghostMode.readOnServer",
            section: section,
            order: 800,
            title: { VGStrings.GhostMode.Menu.readOnServer },
            subtitle: { VGStrings.GhostMode.Menu.readOnServerInfo },
            icon: .bundle("Chat/Context Menu/MarkAsRead"),
            kind: .action({ context in
                VGGhostMenu.confirm(context, title: VGStrings.GhostMode.Menu.readOnServerConfirmTitle, text: VGStrings.GhostMode.Menu.readOnServerConfirmText, action: VGStrings.GhostMode.Menu.readOnServer, perform: {
                    let accountContext = context.context
                    let _ = (VGGhostReadAll.readOnServer(context: accountContext)
                    |> deliverOnMainQueue).start(next: { count in
                        context.presentToast(VGStrings.GhostMode.Menu.readOnServerDone(count: count))
                    })
                })
            }),
            searchKeywords: { [VGStrings.GhostMode.Menu.keywordRead] },
            label: { context in
                let pending = VGGhostReadLedger.shared.pendingKeys(account: context.accountID)
                let count = pending.kept.count + pending.local.count
                return count > 0 ? "\(count)" : nil
            }
        ))
    }

    static func confirm(_ context: VGMenuContext, title: String, text: String, action: String, perform: @escaping () -> Void) {
        let presentationData = context.presentationData
        let alert = textAlertController(context: context.context, title: title, text: text, actions: [
            TextAlertAction(type: .genericAction, title: presentationData.strings.Common_Cancel, action: {}),
            TextAlertAction(type: .defaultAction, title: action, action: perform)
        ])
        context.present(alert)
    }

    // MARK: Activity statuses

    static func activityTitle(_ kind: VGGhostActivityKind) -> String {
        switch kind {
        case .typingText:
            return VGStrings.GhostMode.Activity.typingText
        case .recordingVoice:
            return VGStrings.GhostMode.Activity.recordingVoice
        case .recordingInstantVideo:
            return VGStrings.GhostMode.Activity.recordingInstantVideo
        case .uploadingInstantVideo:
            return VGStrings.GhostMode.Activity.uploadingInstantVideo
        case .uploadingVideo:
            return VGStrings.GhostMode.Activity.uploadingVideo
        case .uploadingPhoto:
            return VGStrings.GhostMode.Activity.uploadingPhoto
        case .uploadingFile:
            return VGStrings.GhostMode.Activity.uploadingFile
        case .choosingSticker:
            return VGStrings.GhostMode.Activity.choosingSticker
        case .playingGame:
            return VGStrings.GhostMode.Activity.playingGame
        case .speakingInGroupCall:
            return VGStrings.GhostMode.Activity.speakingInGroupCall
        case .interactingWithEmoji:
            return VGStrings.GhostMode.Activity.interactingWithEmoji
        case .seeingEmojiInteraction:
            return VGStrings.GhostMode.Activity.seeingEmojiInteraction
        }
    }

    private static func registerActivitiesTab() {
        // Shown only while «Не отправлять «печатает»» is on: an empty tab has no link (no dead screen).
        VGMenuRegistry.register(
            tab: VGMenuTabDescriptor(
                id: .ghostActivities,
                parent: .category(.privacy),
                title: { VGStrings.GhostMode.Menu.activities },
                topView: VGMenuTopView(content: .emoji("✍️"), text: { VGStrings.GhostMode.Menu.activitiesInfo }),
                searchKeywords: { [VGStrings.GhostMode.Menu.keywordTyping] }
            ),
            linkIn: .privacyGhostMode,
            order: 200,
            subtitle: { VGStrings.GhostMode.Menu.activitiesInfo },
            icon: .bundle("Chat/Context Menu/Edit"),
            label: { context in
                let account = context.accountID
                var shown = 0
                for kind in VGGhostActivityKind.allCases where VGGhostSettings.shownActivity(kind).value(for: account) {
                    shown += 1
                }
                return VGStrings.GhostMode.Menu.activitiesShown(shown: "\(shown)", total: "\(VGGhostActivityKind.allCases.count)")
            }
        )
        VGMenuRegistry.register(section: VGMenuSectionDescriptor(
            id: .ghostActivitiesMain,
            screen: .tab(.ghostActivities),
            order: 200,
            header: { VGStrings.GhostMode.Menu.activitiesHeader },
            footer: { _ in VGStrings.GhostMode.Menu.activitiesFooter },
            isVisible: { context in
                return VGGhostSettings.hideTyping.value(for: context.accountID)
            }
        ))
        var order = 100
        for kind in VGGhostActivityKind.allCases {
            VGMenuRegistry.register(VGMenuRow(
                id: "ghostMode.activityShown.\(kind.rawValue)",
                section: .ghostActivitiesMain,
                order: order,
                title: { VGGhostMenu.activityTitle(kind) },
                kind: .toggle(.account(VGGhostSettings.shownActivity(kind)))
            ))
            order += 100
        }
    }

    // MARK: Exceptions

    /// PLAN §2.1: «Чаты / Папки / Типы» as a segment in the navbar of the skeleton's tab. Chats and
    /// folders are runtime rows of their sections (VGGhostExceptionRows); the types are settings.
    private static func registerExceptionsTab() {
        let tab = VGMenuTabID.privacyGhostExceptions
        VGMenuRegistry.register(segments: [
            VGMenuSegment(id: "chats", title: { VGStrings.GhostMode.Exceptions.chats }),
            VGMenuSegment(id: "folders", title: { VGStrings.GhostMode.Exceptions.folders }),
            VGMenuSegment(id: "types", title: { VGStrings.GhostMode.Exceptions.typesSegment })
        ], for: tab)

        VGMenuRegistry.register(section: VGMenuSectionDescriptor(
            id: VGGhostExceptionRows.chatsSection,
            screen: .tab(tab),
            order: 300,
            segment: "chats",
            footer: { _ in VGStrings.GhostMode.Exceptions.chatsInfo }
        ))
        VGMenuRegistry.register(VGMenuRow(
            id: "ghostMode.exceptions.add",
            section: VGGhostExceptionRows.chatsSection,
            order: 100,
            title: { VGStrings.GhostMode.Exceptions.add },
            icon: .bundle("Chat/Context Menu/AddUser"),
            kind: .action({ context in
                VGGhostExceptionRows.presentPicker(context)
            }),
            searchKeywords: { [VGStrings.GhostMode.Exceptions.chatsInfo] },
            label: { context in
                let count = VGGhostSettings.exceptions.value(for: context.accountID).count
                return count > 0 ? "\(count)" : nil
            }
        ))
        VGMenuRegistry.register(dynamicRowsIn: VGGhostExceptionRows.chatsSection, { context in
            return VGGhostExceptionRows.chatRows(context)
        })

        VGMenuRegistry.register(section: VGMenuSectionDescriptor(
            id: VGGhostExceptionRows.foldersSection,
            screen: .tab(tab),
            order: 400,
            segment: "folders",
            header: { VGStrings.GhostMode.Exceptions.foldersInfo },
            footer: { _ in VGStrings.GhostMode.Exceptions.foldersFooter }
        ))
        VGMenuRegistry.register(dynamicRowsIn: VGGhostExceptionRows.foldersSection, { context in
            return VGGhostExceptionRows.folderRows(context)
        })

        VGMenuRegistry.register(section: VGMenuSectionDescriptor(
            id: .ghostExceptionTypes,
            screen: .tab(tab),
            order: 500,
            segment: "types",
            header: { VGStrings.GhostMode.Exceptions.typesHeader },
            footer: { _ in VGStrings.GhostMode.Exceptions.typesFooter }
        ))
        VGMenuRegistry.register(VGMenuRow(id: "ghostMode.exceptAllChannels", section: .ghostExceptionTypes, order: 100, title: { VGStrings.GhostMode.Exceptions.allChannels }, kind: .toggle(.account(VGGhostSettings.exceptAllChannels))))
        VGMenuRegistry.register(VGMenuRow(id: "ghostMode.exceptAllGroups", section: .ghostExceptionTypes, order: 200, title: { VGStrings.GhostMode.Exceptions.allGroups }, kind: .toggle(.account(VGGhostSettings.exceptAllGroups))))
    }

    // MARK: Send delay

    private static func registerSendDelayTab() {
        let main = VGMenuSectionID.main(of: .privacySendDelay)
        VGMenuRegistry.register(VGMenuRow(
            id: "sendDelay.isEnabled",
            section: main,
            order: 100,
            title: { VGStrings.GhostMode.SendDelay.toggle },
            subtitle: { VGStrings.GhostMode.SendDelay.toggleInfo },
            kind: .toggle(.account(VGGhostSettings.sendDelayEnabled))
        ))
        // One delay for text and media since 2026-10-27 (were two sliders).
        VGMenuRegistry.register(VGMenuRow(
            id: "sendDelay.seconds",
            section: main,
            order: 200,
            title: { VGStrings.GhostMode.SendDelay.delay },
            kind: .slider(.account(VGGhostSettings.sendDelaySeconds), range: VGSendDelaySeconds.range, step: 1.0, format: { value in
                return VGStrings.GhostMode.SendDelay.seconds(count: Int(value))
            }),
            isVisible: { context in
                return VGGhostSettings.sendDelayEnabled.value(for: context.accountID)
            }
        ))
    }

    // MARK: Traces

    private static func registerTraces() {
        VGMenuRegistry.register(VGMenuRow(id: "ghostMode.confirmCalls", section: .privacyTraces, order: 100, title: { VGStrings.GhostMode.Traces.confirmCalls }, subtitle: { VGStrings.GhostMode.Traces.confirmCallsInfo }, kind: .toggle(.global(VGGhostSettings.confirmCalls))))
        VGMenuRegistry.register(VGMenuRow(id: "ghostMode.warnBeforeStories", section: .privacyTraces, order: 200, title: { VGStrings.GhostMode.Traces.warnBeforeStories }, subtitle: { VGStrings.GhostMode.Traces.warnBeforeStoriesInfo }, kind: .toggle(.global(VGGhostSettings.warnBeforeStories))))
        VGMenuRegistry.register(VGMenuRow(id: "ghostMode.hidePhoneInSettings", section: .privacyTraces, order: 300, title: { VGStrings.GhostMode.Traces.hidePhone }, subtitle: { VGStrings.GhostMode.Traces.hidePhoneInfo }, kind: .toggle(.global(VGGhostSettings.hidePhoneInSettings))))
    }

    // MARK: Messages › Chats

    private static func registerChatsSection() {
        VGMenuRegistry.register(VGMenuRow(
            id: "ghostMode.hideBlockedMessages",
            section: .messagesChats,
            order: 450,
            title: { VGStrings.GhostMode.Blocked.toggle },
            subtitle: { VGStrings.GhostMode.Blocked.toggleInfo },
            kind: .toggle(.account(VGGhostSettings.hideBlockedMessages))
        ))
    }
}
