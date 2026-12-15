import Foundation
import UIKit
import Display
import SwiftSignalKit
import TelegramCore
import TelegramPresentationData
import AccountContext
import ItemListUI
import PresentationDataUtils
import VGCore
import VGSettingsUI

/// The zone's menu: «Медиа и звонки › Звонки / Загрузки и качество» and the «Субтитры к видео»
/// section of «Сообщения › Перевод». Section orders on the skeleton tabs start at 300 (100 and 200
/// are the skeleton's preview and main sections); masks in calls (W3-2) use 800+. «Лента» and the
/// music status were removed by the owner on 2026-10-27 (with their tab «Лента и музыка»).
enum VGCallsMediaMenu {
    static let recordingsTab = VGMenuTabID("calls.recordings")
    static let soundsTab = VGMenuTabID("calls.sounds")

    static func register() {
        VGCallsMediaMenu.registerCalls()
        VGCallsMediaMenu.registerDownloads()
        VGCallsMediaMenu.registerSubtitles()
    }

    private static func toggle(_ id: String, section: VGMenuSectionID, order: Int, setting: VGSetting<Bool>, title: @escaping () -> String, subtitle: (() -> String)? = nil, isVisible: ((VGMenuContext) -> Bool)? = nil, keywords: @escaping () -> [String] = { [] }) -> VGMenuRow {
        return VGMenuRow(id: id, section: section, order: order, title: title, subtitle: subtitle, kind: .toggle(.global(setting)), isVisible: isVisible, searchKeywords: keywords)
    }

    // MARK: Calls

    private static func registerCalls() {
        let screen = VGMenuScreenID.tab(.mediaCalls)
        let recording = VGMenuSectionID("calls.recording")
        let microphone = VGMenuSectionID("calls.microphone")
        let callScreen = VGMenuSectionID("calls.screen")
        let sounds = VGMenuSectionID("calls.soundboard")
        let network = VGMenuSectionID("calls.network")

        VGMenuRegistry.register(section: VGMenuSectionDescriptor(id: recording, screen: screen, order: 300, header: { VGStrings.Calls.Menu.recordingHeader }, footer: { _ in VGStrings.Calls.Menu.recordingFooter }))
        VGMenuRegistry.register(section: VGMenuSectionDescriptor(id: microphone, screen: screen, order: 400, header: { VGStrings.Calls.Menu.microphoneHeader }, footer: { _ in VGStrings.Calls.Menu.silentMuteFooter }))
        VGMenuRegistry.register(section: VGMenuSectionDescriptor(id: callScreen, screen: screen, order: 500, header: { VGStrings.Calls.Menu.screenHeader }, footer: { _ in VGStrings.Calls.Menu.screenFooter }))
        VGMenuRegistry.register(section: VGMenuSectionDescriptor(id: sounds, screen: screen, order: 600, header: { VGStrings.Calls.Menu.soundboardHeader }, footer: { _ in VGStrings.Calls.Menu.soundboardFooter }))
        VGMenuRegistry.register(section: VGMenuSectionDescriptor(id: network, screen: screen, order: 700, header: { VGStrings.Calls.Menu.networkHeader }, footer: { _ in VGStrings.Calls.Menu.forceTcpFooter }))

        let isRecording: (VGMenuContext) -> Bool = { _ in
            return VGCallsMediaSettings.recordingMode.isOn
        }
        // One choice instead of «аудиозвонки» + «видеозвонки» (2026-10-27).
        VGMenuRegistry.register(VGMenuRow(id: "calls.record", section: recording, order: 100, title: { VGStrings.Calls.Menu.record }, subtitle: { VGStrings.Calls.Menu.recordInfo }, kind: .choice(.global(VGCallsMediaSettings.recordCalls), options: [
            VGMenuChoiceOption(value: VGCallRecordingMode.off.rawValue, title: { VGStrings.Calls.Menu.recordOff }),
            VGMenuChoiceOption(value: VGCallRecordingMode.audio.rawValue, title: { VGStrings.Calls.Menu.recordAudioOnly }),
            VGMenuChoiceOption(value: VGCallRecordingMode.audioAndVideo.rawValue, title: { VGStrings.Calls.Menu.recordAudioAndVideo })
        ]), searchKeywords: { [VGStrings.Calls.Menu.keywordRecording] }))
        VGMenuRegistry.register(toggle("calls.recordOwnVoice", section: recording, order: 200, setting: VGCallsMediaSettings.recordOwnVoice, title: { VGStrings.Calls.Menu.recordOwnVoice }, isVisible: isRecording))
        VGMenuRegistry.register(tab: VGMenuTabDescriptor(id: VGCallsMediaMenu.recordingsTab, parent: screen, title: { VGStrings.Calls.Recordings.title }, makeScreen: { context in
            return vgMakeCallRecordingsScreen(menuContext: context)
        }), linkIn: recording, order: 400, subtitle: { VGStrings.Calls.Menu.recordingsInfo }, icon: .bundle("Chat/Context Menu/VoiceChat"), label: { context in
            return VGStrings.Calls.Menu.recordingsCount(count: VGCallsMediaSettings.recordings.value(for: context.accountID).count)
        })

        VGMenuRegistry.register(toggle("calls.silentMute", section: microphone, order: 100, setting: VGCallsMediaSettings.silentMute, title: { VGStrings.Calls.Menu.silentMute }, subtitle: { VGStrings.Calls.Menu.silentMuteInfo }))

        VGMenuRegistry.register(toggle("calls.disableRating", section: callScreen, order: 100, setting: VGCallsMediaSettings.disableRating, title: { VGStrings.Calls.Menu.disableRating }))
        VGMenuRegistry.register(toggle("calls.statsOverlay", section: callScreen, order: 200, setting: VGCallsMediaSettings.statsOverlay, title: { VGStrings.Calls.Menu.statsOverlay }, subtitle: { VGStrings.Calls.Menu.statsOverlayInfo }))

        let soundboardOn: (VGMenuContext) -> Bool = { _ in
            return VGCallsMediaSettings.soundboard.value
        }
        VGMenuRegistry.register(toggle("calls.soundboard", section: sounds, order: 100, setting: VGCallsMediaSettings.soundboard, title: { VGStrings.Calls.Menu.soundboard }, keywords: { [VGStrings.Calls.Menu.keywordSounds] }))
        VGMenuRegistry.register(VGMenuRow(id: "calls.soundboardVolume", section: sounds, order: 200, title: { VGStrings.Calls.Menu.soundboardVolume }, kind: .slider(.global(VGCallsMediaSettings.soundboardVolume), range: 0.1 ... 1.0, step: 0.05, format: { value in
            return "\(Int((value * 100.0).rounded())) %"
        }), isVisible: soundboardOn))
        VGMenuRegistry.register(toggle("calls.soundboardDuck", section: sounds, order: 300, setting: VGCallsMediaSettings.soundboardDuck, title: { VGStrings.Calls.Menu.soundboardDuck }, subtitle: { VGStrings.Calls.Menu.soundboardDuckInfo }, isVisible: soundboardOn))
        VGMenuRegistry.register(tab: VGMenuTabDescriptor(id: VGCallsMediaMenu.soundsTab, parent: screen, title: { VGStrings.Calls.Sounds.title }, makeScreen: { context in
            return vgMakeSoundLibraryScreen(menuContext: context)
        }), linkIn: sounds, order: 400, subtitle: { VGStrings.Calls.Menu.soundsInfo }, icon: .bundle("Chat/Context Menu/AddMusic"), label: { _ in
            return VGStrings.Calls.Menu.soundsCount(count: VGCallsMediaSettings.soundboardItems.value.count)
        })

        VGMenuRegistry.register(toggle("calls.forceTcp", section: network, order: 100, setting: VGCallsMediaSettings.forceTcp, title: { VGStrings.Calls.Menu.forceTcp }))
    }

    // MARK: Downloads and quality

    private static func registerDownloads() {
        let screen = VGMenuScreenID.tab(.mediaDownloads)
        let status = VGMenuSectionID("downloads.status")
        let boost = VGMenuSectionID("downloads.boost")
        let photos = VGMenuSectionID("downloads.photos")
        let gallery = VGMenuSectionID("downloads.gallery")

        VGMenuRegistry.register(VGMenuRow(id: "downloads.preview", section: .preview(of: .mediaDownloads), order: 100, title: { "" }, kind: .preview(.miniChatList(VGMiniChatListConfiguration(scope: "downloads", height: 152.0, rows: { _ in
            var rows = Array(VGPreviewChatListRow.samples().prefix(2))
            if VGCallsMediaSettings.statusInChatList.value, !rows.isEmpty {
                rows[0].text = "⬇︎ " + VGStrings.Downloads.Preview.fileName + " · 42 %"
                rows[0].isTyping = false
            }
            return rows
        })))))

        VGMenuRegistry.register(section: VGMenuSectionDescriptor(id: status, screen: screen, order: 300, header: { VGStrings.Downloads.Menu.statusHeader }, footer: { _ in VGStrings.Downloads.Menu.statusFooter }))
        VGMenuRegistry.register(section: VGMenuSectionDescriptor(id: boost, screen: screen, order: 400, header: { VGStrings.Downloads.Menu.boostHeader }, footer: { _ in VGStrings.Downloads.Menu.boostFooter }))
        VGMenuRegistry.register(section: VGMenuSectionDescriptor(id: photos, screen: screen, order: 500, header: { VGStrings.Downloads.Menu.photosHeader }, footer: { _ in VGStrings.Downloads.Menu.photosFooter }))
        VGMenuRegistry.register(section: VGMenuSectionDescriptor(id: gallery, screen: screen, order: 600, header: { VGStrings.Downloads.Menu.galleryHeader }, footer: { _ in VGStrings.Downloads.Menu.galleryFooter }))

        VGMenuRegistry.register(toggle("downloads.statusInChatList", section: status, order: 100, setting: VGCallsMediaSettings.statusInChatList, title: { VGStrings.Downloads.Menu.statusInChatList }))
        VGMenuRegistry.register(toggle("downloads.statusInChat", section: status, order: 200, setting: VGCallsMediaSettings.statusInChat, title: { VGStrings.Downloads.Menu.statusInChat }))

        // Both boosts ask once before they switch on: the server may answer with flood waits.
        VGMenuRegistry.register(VGMenuRow(id: "downloads.uploadBoost", section: boost, order: 100, title: { VGStrings.Downloads.Menu.uploadBoost }, kind: .custom({ context in
            return ItemListSwitchItem(presentationData: context.itemListPresentationData, systemStyle: .glass, title: VGStrings.Downloads.Menu.uploadBoost, value: VGCallsMediaSettings.uploadBoost.value, enableInteractiveChanges: false, maximumNumberOfLines: 2, sectionId: context.sectionId, style: .blocks, updated: { value in
                if value {
                    VGCallsMediaMenu.confirmBoost(context: context, apply: {
                        VGCallsMediaSettings.uploadBoost.set(true)
                    })
                } else {
                    VGCallsMediaSettings.uploadBoost.set(false)
                }
            })
        }), searchKeywords: { [VGStrings.Downloads.Menu.keywordSpeed] }))
        VGMenuRegistry.register(VGMenuRow(id: "downloads.downloadBoost", section: boost, order: 200, title: { VGStrings.Downloads.Menu.downloadBoost }, kind: .action({ context in
            VGCallsMediaMenu.chooseDownloadBoost(context: context)
        }), searchKeywords: { [VGStrings.Downloads.Menu.keywordSpeed] }, label: { _ in
            return VGCallsMediaMenu.downloadBoostTitle(VGDownloadBoostMode(rawValue: VGCallsMediaSettings.downloadBoost.value) ?? .off)
        }))

        var qualityOptions = [VGMenuChoiceOption(value: "", title: { VGStrings.Downloads.Menu.photoQualityDefault })]
        for value in ["60", "70", "80", "90", "100"] {
            qualityOptions.append(VGMenuChoiceOption(value: value, title: { value + " %" }))
        }
        VGMenuRegistry.register(VGMenuRow(id: "downloads.photoQuality", section: photos, order: 100, title: { VGStrings.Downloads.Menu.photoQuality }, kind: .choice(.global(VGCallsMediaSettings.photoQuality), options: qualityOptions)))
        VGMenuRegistry.register(toggle("downloads.largePhotos", section: photos, order: 200, setting: VGCallsMediaSettings.largePhotos, title: { VGStrings.Downloads.Menu.largePhotos }, subtitle: { VGStrings.Downloads.Menu.largePhotosInfo }))

        VGMenuRegistry.register(toggle("gallery.copyPhoto", section: gallery, order: 100, setting: VGCallsMediaSettings.copyPhotoItem, title: { VGStrings.Gallery.Menu.copyPhoto }))
        VGMenuRegistry.register(toggle("gallery.saveAt30fps", section: gallery, order: 300, setting: VGVideoFrameRate.enabled, title: { VGStrings.Gallery.Menu.saveAt30fps }, subtitle: { VGStrings.Gallery.Menu.saveAt30fpsInfo }, keywords: { [VGStrings.Gallery.Menu.saveAt30fpsKeywords] }))
        VGMenuRegistry.register(toggle("music.lyrics", section: gallery, order: 400, setting: VGLyrics.enabled, title: { VGStrings.Music.Lyrics.toggle }, subtitle: { VGStrings.Music.Lyrics.toggleInfo }, keywords: { [VGStrings.Music.Lyrics.keywords] }))
        VGMenuRegistry.register(toggle("gallery.airPlay", section: gallery, order: 200, setting: VGCallsMediaSettings.airPlayItem, title: { VGStrings.Gallery.Menu.airPlay }, subtitle: { VGStrings.Gallery.Menu.airPlayInfo }))
    }

    private static func confirmBoost(context: VGMenuContext, apply: @escaping () -> Void) {
        let presentationData = context.presentationData
        context.present(textAlertController(context: context.context, title: VGStrings.Downloads.Boost.warningTitle, text: VGStrings.Downloads.Boost.warningText, actions: [
            TextAlertAction(type: .genericAction, title: presentationData.strings.Common_Cancel, action: {}),
            TextAlertAction(type: .defaultAction, title: VGStrings.Downloads.Boost.warningConfirm, action: {
                apply()
            })
        ]))
    }

    private static func downloadBoostTitle(_ mode: VGDownloadBoostMode) -> String {
        switch mode {
        case .off:
            return VGStrings.Downloads.Boost.off
        case .medium:
            return VGStrings.Downloads.Boost.medium
        case .maximum:
            return VGStrings.Downloads.Boost.maximum
        }
    }

    private static func chooseDownloadBoost(context: VGMenuContext) {
        let current = VGDownloadBoostMode(rawValue: VGCallsMediaSettings.downloadBoost.value) ?? .off
        var actions: [(title: String, isDestructive: Bool, action: () -> Void)] = []
        for mode in [VGDownloadBoostMode.off, .medium, .maximum] {
            let title = (mode == current ? "✓ " : "") + VGCallsMediaMenu.downloadBoostTitle(mode)
            actions.append((title, false, {
                if mode == .off || current != .off {
                    VGCallsMediaSettings.downloadBoost.set(mode.rawValue)
                } else {
                    VGCallsMediaMenu.confirmBoost(context: context, apply: {
                        VGCallsMediaSettings.downloadBoost.set(mode.rawValue)
                    })
                }
            }))
        }
        vgPresentMediaActionSheet(context: context.context, title: VGStrings.Downloads.Menu.downloadBoost, actions: actions, present: { context.present($0) })
    }

    // MARK: Subtitles

    private static func registerSubtitles() {
        let section = VGMenuSectionID("subtitles.main")
        VGMenuRegistry.register(section: VGMenuSectionDescriptor(id: section, screen: .tab(.messagesTranslation), order: 400, header: { VGStrings.Subtitles.Menu.header }, footer: { _ in VGStrings.Subtitles.Menu.footer }))
        VGMenuRegistry.register(toggle("subtitles.enabled", section: section, order: 100, setting: VGCallsMediaSettings.subtitles, title: { VGStrings.Subtitles.Menu.enabled }, subtitle: { VGStrings.Subtitles.Menu.enabledInfo }, keywords: { [VGStrings.Subtitles.Menu.keyword] }))
        VGMenuRegistry.register(toggle("subtitles.translate", section: section, order: 200, setting: VGCallsMediaSettings.subtitlesTranslate, title: { VGStrings.Subtitles.Menu.translate }, isVisible: { _ in VGCallsMediaSettings.subtitles.value }))
        var options = [VGMenuChoiceOption(value: "", title: { VGStrings.Subtitles.Menu.languageAuto })]
        for code in ["en", "ru", "uk", "be", "kk", "de", "fr", "es", "it", "pt", "pl", "tr", "ar", "fa", "he", "hi", "zh", "ja", "ko"] {
            options.append(VGMenuChoiceOption(value: code, title: {
                // Language names come from the system in the language of the interface.
                let interface = Locale(identifier: VGLocalization.shared.languageCode)
                return interface.localizedString(forLanguageCode: code) ?? code
            }))
        }
        VGMenuRegistry.register(VGMenuRow(id: "subtitles.language", section: section, order: 300, title: { VGStrings.Subtitles.Menu.language }, kind: .choice(.global(VGCallsMediaSettings.subtitlesLanguage), options: options), isVisible: { _ in VGCallsMediaSettings.subtitles.value && VGCallsMediaSettings.subtitlesTranslate.value }))
    }
}
