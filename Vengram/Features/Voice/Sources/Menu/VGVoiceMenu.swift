import Foundation
import UIKit
import Display
import SwiftSignalKit
import TelegramCore
import TelegramPresentationData
import AccountContext
import PromptUI
import VGCore
import VGSettingsUI
import VGFeaturesShared

/// «Медиа и звонки › Голос». Section orders on the skeleton tab start at 300 (100 = preview, 200 = main).
enum VGVoiceMenu {
    static let customTab = VGMenuTabID("voice.custom")
    static let bandsTab = VGMenuTabID("voice.eqBands")

    static let morphSection = VGMenuSectionID("voice.morph")
    static let eqSection = VGMenuSectionID("voice.eq")
    static let transcriptionSection = VGMenuSectionID("voice.transcription")
    static let playbackSection = VGMenuSectionID("voice.playback")

    static func register() {
        VGVoiceMenu.registerPreview()
        VGVoiceMenu.registerMorph()
        VGVoiceMenu.registerCustomVoice()
        VGVoiceMenu.registerEqualizer()
        VGVoiceMenu.registerTranscription()
        VGVoiceMenu.registerPlayback()
    }

    private static func toggle(_ id: String, section: VGMenuSectionID, order: Int, setting: VGSetting<Bool>, title: @escaping () -> String, subtitle: (() -> String)? = nil, isVisible: ((VGMenuContext) -> Bool)? = nil, keywords: @escaping () -> [String] = { [] }) -> VGMenuRow {
        return VGMenuRow(id: id, section: section, order: order, title: title, subtitle: subtitle, kind: .toggle(.global(setting)), isVisible: isVisible, searchKeywords: keywords)
    }

    private static func slider(_ id: String, section: VGMenuSectionID, order: Int, setting: VGSetting<Double>, range: ClosedRange<Double>, step: Double, title: @escaping () -> String, format: @escaping (Double) -> String) -> VGMenuRow {
        return VGMenuRow(id: id, section: section, order: order, title: title, kind: .slider(.global(setting), range: range, step: step, format: format))
    }

    static func signed(_ value: Double, decimals: Bool = false) -> String {
        let rounded = decimals ? (value * 10.0).rounded() / 10.0 : value.rounded()
        let text: String
        if decimals && rounded.truncatingRemainder(dividingBy: 1.0) != 0.0 {
            text = String(format: "%.1f", abs(rounded))
        } else {
            text = String(Int(abs(rounded)))
        }
        if rounded > 0.0 {
            return "+" + text
        } else if rounded < 0.0 {
            return "−" + text
        }
        return text
    }

    static func percent(_ value: Double) -> String {
        return VGStrings.Voice.Unit.percent(value: String(Int(value.rounded())))
    }

    // MARK: Preview

    private static func registerPreview() {
        VGMenuRegistry.register(VGMenuRow(id: "voice.preview", section: .preview(of: .mediaVoice), order: 100, title: { "" }, kind: .preview(.custom(height: 138.0, make: { _ in
            return VGVoicePreviewView(frame: .zero)
        }))))
    }

    // MARK: Voice changer

    private static func registerMorph() {
        let screen = VGMenuScreenID.tab(.mediaVoice)
        VGMenuRegistry.register(section: VGMenuSectionDescriptor(id: VGVoiceMenu.morphSection, screen: screen, order: 300, header: { VGStrings.Voice.Menu.morphHeader }, footer: { _ in
            return VGStrings.Voice.Menu.morphFooter
        }))
        let morphOn: (VGMenuContext) -> Bool = { _ in
            return VGVoiceSettings.morphEnabled.value
        }
        VGMenuRegistry.register(VGVoiceMenu.toggle("voice.morph.enabled", section: VGVoiceMenu.morphSection, order: 100, setting: VGVoiceSettings.morphEnabled, title: { VGStrings.Voice.Menu.morph }, subtitle: { VGStrings.Voice.Menu.morphInfo }, keywords: { [VGStrings.Voice.Menu.keywordMorph, VGStrings.Voice.Menu.keywordAnonymous] }))
        let presetOptions = VGVoicePresetID.allCases.map { preset in
            return VGMenuChoiceOption(value: preset.rawValue, title: { preset.title })
        }
        VGMenuRegistry.register(VGMenuRow(id: "voice.morph.preset", section: VGVoiceMenu.morphSection, order: 200, title: { VGStrings.Voice.Menu.preset }, subtitle: { VGVoicePresets.selectedPreset.subtitle }, kind: .choice(.global(VGVoiceSettings.morphPreset), options: presetOptions), searchKeywords: { [VGStrings.Voice.Menu.keywordMorph] }))
        VGMenuRegistry.register(VGVoiceMenu.toggle("voice.morph.voiceMessages", section: VGVoiceMenu.morphSection, order: 300, setting: VGVoiceSettings.morphVoiceMessages, title: { VGStrings.Voice.Menu.morphVoiceMessages }, subtitle: { VGStrings.Voice.Menu.morphVoiceMessagesInfo }, isVisible: morphOn))
        VGMenuRegistry.register(VGVoiceMenu.toggle("voice.morph.roundVideos", section: VGVoiceMenu.morphSection, order: 400, setting: VGVoiceSettings.morphRoundVideos, title: { VGStrings.Voice.Menu.morphRoundVideos }, isVisible: morphOn))
        VGMenuRegistry.register(VGVoiceMenu.toggle("voice.morph.calls", section: VGVoiceMenu.morphSection, order: 500, setting: VGVoiceSettings.morphCalls, title: { VGStrings.Voice.Menu.morphCalls }, subtitle: { VGStrings.Voice.Menu.morphCallsInfo }, isVisible: morphOn))
        VGMenuRegistry.register(tab: VGMenuTabDescriptor(id: VGVoiceMenu.customTab, parent: screen, title: { VGStrings.Voice.Custom.title }, topView: VGMenuTopView(content: .emoji("🎛"), text: { VGStrings.Voice.Custom.info }), searchKeywords: { [VGStrings.Voice.Menu.keywordMorph] }), linkIn: VGVoiceMenu.morphSection, order: 600, subtitle: { VGStrings.Voice.Menu.customInfo }, icon: .system("slider.horizontal.3"), label: { _ in
            return VGVoicePresets.selectedPreset == .custom ? VGStrings.Voice.Menu.selected : nil
        })

        // The anonymous mode (W3-2) offers the same presets; its choice overrides, nothing is rewritten.
        VGAnonymousMode.voicePresets.register({
            return VGVoicePresetID.allCases.map { preset in
                return VGAnonymousVoicePreset(id: preset.rawValue, title: { preset.title })
            }
        }, order: 100)
    }

    private static func registerCustomVoice() {
        let screen = VGMenuScreenID.tab(VGVoiceMenu.customTab)
        let pitch = VGMenuSectionID("voice.custom.pitch")
        let tone = VGMenuSectionID("voice.custom.tone")
        let effects = VGMenuSectionID("voice.custom.effects")
        let modulation = VGMenuSectionID("voice.custom.modulation")
        let mix = VGMenuSectionID("voice.custom.mix")
        VGMenuRegistry.register(section: VGMenuSectionDescriptor(id: .main(of: VGVoiceMenu.customTab), screen: screen, order: 200))
        VGMenuRegistry.register(section: VGMenuSectionDescriptor(id: pitch, screen: screen, order: 300, header: { VGStrings.Voice.Custom.pitchHeader }, footer: { _ in VGStrings.Voice.Custom.pitchFooter }))
        VGMenuRegistry.register(section: VGMenuSectionDescriptor(id: tone, screen: screen, order: 400, header: { VGStrings.Voice.Custom.toneHeader }))
        VGMenuRegistry.register(section: VGMenuSectionDescriptor(id: effects, screen: screen, order: 500, header: { VGStrings.Voice.Custom.effectsHeader }))
        VGMenuRegistry.register(section: VGMenuSectionDescriptor(id: modulation, screen: screen, order: 600, header: { VGStrings.Voice.Custom.modulationHeader }))
        VGMenuRegistry.register(section: VGMenuSectionDescriptor(id: mix, screen: screen, order: 700, header: { VGStrings.Voice.Custom.mixHeader }, footer: { _ in VGStrings.Voice.Custom.mixFooter }))

        VGMenuRegistry.register(VGMenuRow(id: "voice.custom.name", section: .main(of: VGVoiceMenu.customTab), order: 100, title: { VGStrings.Voice.Custom.name }, kind: .action({ context in
            context.present(promptController(context: context.context, text: VGStrings.Voice.Custom.namePrompt, value: VGVoiceSettings.customName.value, characterLimit: 32, apply: { value in
                if let value {
                    VGVoiceSettings.customName.set(value.trimmingCharacters(in: .whitespacesAndNewlines))
                }
            }))
        }), label: { _ in
            let name = VGVoiceSettings.customName.value
            return name.isEmpty ? nil : name
        }))
        VGMenuRegistry.register(VGMenuRow(id: "voice.custom.use", section: .main(of: VGVoiceMenu.customTab), order: 200, title: { VGStrings.Voice.Custom.use }, kind: .action({ _ in
            VGVoiceSettings.morphPreset.set(VGVoicePresetID.custom.rawValue)
        }), isVisible: { _ in
            return VGVoicePresets.selectedPreset != .custom
        }))

        VGMenuRegistry.register(VGVoiceMenu.slider("voice.custom.pitch", section: pitch, order: 100, setting: VGVoiceSettings.customPitch, range: -12.0 ... 12.0, step: 0.5, title: { VGStrings.Voice.Custom.pitch }, format: { value in
            return VGStrings.Voice.Unit.semitones(value: VGVoiceMenu.signed(value, decimals: true))
        }))
        VGMenuRegistry.register(VGVoiceMenu.slider("voice.custom.timbre", section: pitch, order: 200, setting: VGVoiceSettings.customTimbre, range: -100.0 ... 100.0, step: 5.0, title: { VGStrings.Voice.Custom.timbre }, format: { value in
            return VGStrings.Voice.Unit.percent(value: VGVoiceMenu.signed(value))
        }))
        VGMenuRegistry.register(VGVoiceMenu.slider("voice.custom.vibratoDepth", section: pitch, order: 300, setting: VGVoiceSettings.customVibratoDepth, range: 0.0 ... 100.0, step: 5.0, title: { VGStrings.Voice.Custom.vibratoDepth }, format: VGVoiceMenu.percent))
        VGMenuRegistry.register(VGVoiceMenu.slider("voice.custom.vibratoRate", section: pitch, order: 400, setting: VGVoiceSettings.customVibratoRate, range: 0.0 ... 12.0, step: 0.5, title: { VGStrings.Voice.Custom.vibratoRate }, format: { value in
            return VGStrings.Voice.Eq.hertz(value: VGVoiceMenu.signed(value, decimals: true))
        }))

        let decibels: (Double) -> String = { value in
            return VGStrings.Voice.Unit.decibels(value: VGVoiceMenu.signed(value))
        }
        VGMenuRegistry.register(VGVoiceMenu.slider("voice.custom.bass", section: tone, order: 100, setting: VGVoiceSettings.customBass, range: -12.0 ... 12.0, step: 1.0, title: { VGStrings.Voice.Custom.bass }, format: decibels))
        VGMenuRegistry.register(VGVoiceMenu.slider("voice.custom.mid", section: tone, order: 200, setting: VGVoiceSettings.customMid, range: -12.0 ... 12.0, step: 1.0, title: { VGStrings.Voice.Custom.mid }, format: decibels))
        VGMenuRegistry.register(VGVoiceMenu.slider("voice.custom.treble", section: tone, order: 300, setting: VGVoiceSettings.customTreble, range: -12.0 ... 12.0, step: 1.0, title: { VGStrings.Voice.Custom.treble }, format: decibels))
        VGMenuRegistry.register(VGVoiceMenu.toggle("voice.custom.telephone", section: tone, order: 400, setting: VGVoiceSettings.customTelephone, title: { VGStrings.Voice.Custom.telephone }))

        VGMenuRegistry.register(VGVoiceMenu.slider("voice.custom.distortion", section: effects, order: 100, setting: VGVoiceSettings.customDistortion, range: 0.0 ... 100.0, step: 5.0, title: { VGStrings.Voice.Custom.distortion }, format: VGVoiceMenu.percent))
        VGMenuRegistry.register(VGVoiceMenu.slider("voice.custom.reverb", section: effects, order: 200, setting: VGVoiceSettings.customReverb, range: 0.0 ... 100.0, step: 5.0, title: { VGStrings.Voice.Custom.reverb }, format: VGVoiceMenu.percent))
        VGMenuRegistry.register(VGVoiceMenu.slider("voice.custom.echo", section: effects, order: 300, setting: VGVoiceSettings.customEcho, range: 0.0 ... 100.0, step: 5.0, title: { VGStrings.Voice.Custom.echo }, format: VGVoiceMenu.percent))
        VGMenuRegistry.register(VGVoiceMenu.slider("voice.custom.breathiness", section: effects, order: 400, setting: VGVoiceSettings.customBreathiness, range: 0.0 ... 100.0, step: 5.0, title: { VGStrings.Voice.Custom.breathiness }, format: VGVoiceMenu.percent))
        VGMenuRegistry.register(VGVoiceMenu.slider("voice.custom.compression", section: effects, order: 500, setting: VGVoiceSettings.customCompression, range: 0.0 ... 100.0, step: 5.0, title: { VGStrings.Voice.Custom.compression }, format: VGVoiceMenu.percent))

        VGMenuRegistry.register(VGVoiceMenu.slider("voice.custom.chorus", section: modulation, order: 100, setting: VGVoiceSettings.customChorus, range: 0.0 ... 100.0, step: 5.0, title: { VGStrings.Voice.Custom.chorus }, format: VGVoiceMenu.percent))
        VGMenuRegistry.register(VGVoiceMenu.slider("voice.custom.flanger", section: modulation, order: 200, setting: VGVoiceSettings.customFlanger, range: 0.0 ... 100.0, step: 5.0, title: { VGStrings.Voice.Custom.flanger }, format: VGVoiceMenu.percent))
        VGMenuRegistry.register(VGVoiceMenu.slider("voice.custom.ringMod", section: modulation, order: 300, setting: VGVoiceSettings.customRingMod, range: 0.0 ... 1000.0, step: 10.0, title: { VGStrings.Voice.Custom.ringMod }, format: { value in
            return value < 1.0 ? VGStrings.Voice.Unit.off : VGStrings.Voice.Eq.hertz(value: String(Int(value.rounded())))
        }))
        VGMenuRegistry.register(VGVoiceMenu.slider("voice.custom.bitcrush", section: modulation, order: 400, setting: VGVoiceSettings.customBitcrush, range: 2.0 ... 16.0, step: 1.0, title: { VGStrings.Voice.Custom.bitcrush }, format: { value in
            return value >= 15.5 ? VGStrings.Voice.Unit.off : VGStrings.Voice.Unit.bits(value: String(Int(value.rounded())))
        }))

        VGMenuRegistry.register(VGVoiceMenu.slider("voice.custom.gain", section: mix, order: 100, setting: VGVoiceSettings.customGain, range: -12.0 ... 12.0, step: 1.0, title: { VGStrings.Voice.Custom.gain }, format: decibels))
        VGMenuRegistry.register(VGVoiceMenu.slider("voice.custom.wet", section: mix, order: 200, setting: VGVoiceSettings.customWet, range: 0.0 ... 100.0, step: 5.0, title: { VGStrings.Voice.Custom.wet }, format: VGVoiceMenu.percent))
        VGMenuRegistry.register(VGMenuRow(id: "voice.custom.reset", section: mix, order: 300, title: { VGStrings.Voice.Custom.reset }, kind: .action({ _ in
            VGVoiceMenu.resetCustomVoice()
        }), isDestructive: true))
    }

    private static func resetCustomVoice() {
        VGVoiceSettings.customPitch.reset()
        VGVoiceSettings.customTimbre.reset()
        VGVoiceSettings.customBass.reset()
        VGVoiceSettings.customMid.reset()
        VGVoiceSettings.customTreble.reset()
        VGVoiceSettings.customGain.reset()
        VGVoiceSettings.customDistortion.reset()
        VGVoiceSettings.customReverb.reset()
        VGVoiceSettings.customEcho.reset()
        VGVoiceSettings.customCompression.reset()
        VGVoiceSettings.customBreathiness.reset()
        VGVoiceSettings.customChorus.reset()
        VGVoiceSettings.customFlanger.reset()
        VGVoiceSettings.customVibratoDepth.reset()
        VGVoiceSettings.customVibratoRate.reset()
        VGVoiceSettings.customRingMod.reset()
        VGVoiceSettings.customBitcrush.reset()
        VGVoiceSettings.customTelephone.reset()
        VGVoiceSettings.customWet.reset()
    }

    // MARK: Equalizer

    private static func registerEqualizer() {
        let screen = VGMenuScreenID.tab(.mediaVoice)
        VGMenuRegistry.register(section: VGMenuSectionDescriptor(id: VGVoiceMenu.eqSection, screen: screen, order: 400, header: { VGStrings.Voice.Eq.header }, footer: { _ in VGStrings.Voice.Eq.footer }))
        let eqOn: (VGMenuContext) -> Bool = { _ in
            return VGVoiceSettings.eqEnabled.value
        }
        VGMenuRegistry.register(VGVoiceMenu.toggle("voice.eq.enabled", section: VGVoiceMenu.eqSection, order: 100, setting: VGVoiceSettings.eqEnabled, title: { VGStrings.Voice.Eq.enabled }, keywords: { [VGStrings.Voice.Eq.keyword] }))
        let presetOptions = VGVoiceEqualizer.Preset.allCases.map { preset in
            return VGMenuChoiceOption(value: preset.rawValue, title: { preset.title })
        }
        VGMenuRegistry.register(VGMenuRow(id: "voice.eq.preset", section: VGVoiceMenu.eqSection, order: 200, title: { VGStrings.Voice.Eq.preset }, kind: .choice(.global(VGVoiceSettings.eqPreset), options: presetOptions), isVisible: eqOn, searchKeywords: { [VGStrings.Voice.Eq.keyword] }))
        VGMenuRegistry.register(tab: VGMenuTabDescriptor(id: VGVoiceMenu.bandsTab, parent: screen, title: { VGStrings.Voice.Eq.bandsTitle }, topView: VGMenuTopView(content: .emoji("🎚"), text: { VGStrings.Voice.Eq.bandsInfo }), searchKeywords: { [VGStrings.Voice.Eq.keyword] }), linkIn: VGVoiceMenu.eqSection, order: 300, subtitle: { VGStrings.Voice.Eq.bandsSubtitle }, icon: .system("slider.vertical.3"), label: { _ in
            return VGVoiceSettings.eqEnabled.value ? VGVoiceEqualizer.Preset(rawValue: VGVoiceSettings.eqPreset.value)?.title : nil
        })
        VGMenuRegistry.register(VGVoiceMenu.toggle("voice.eq.audio", section: VGVoiceMenu.eqSection, order: 400, setting: VGVoiceSettings.eqAudio, title: { VGStrings.Voice.Eq.audio }, isVisible: eqOn))
        VGMenuRegistry.register(VGVoiceMenu.toggle("voice.eq.roundVideos", section: VGVoiceMenu.eqSection, order: 500, setting: VGVoiceSettings.eqRoundVideos, title: { VGStrings.Voice.Eq.roundVideos }, isVisible: eqOn))
        VGMenuRegistry.register(VGVoiceMenu.toggle("voice.eq.videos", section: VGVoiceMenu.eqSection, order: 600, setting: VGVoiceSettings.eqVideos, title: { VGStrings.Voice.Eq.videos }, isVisible: eqOn))

        let decibels: (Double) -> String = { value in
            return VGStrings.Voice.Unit.decibels(value: VGVoiceMenu.signed(value))
        }
        VGMenuRegistry.register(section: VGMenuSectionDescriptor(id: .main(of: VGVoiceMenu.bandsTab), screen: .tab(VGVoiceMenu.bandsTab), order: 200, footer: { _ in VGStrings.Voice.Eq.bandsFooter }))
        for (index, setting) in VGVoiceSettings.eqBands.enumerated() {
            VGMenuRegistry.register(VGVoiceMenu.slider("voice.eq.band\(index)", section: .main(of: VGVoiceMenu.bandsTab), order: 100 + index * 100, setting: setting, range: -12.0 ... 12.0, step: 1.0, title: { VGVoiceEqualizer.bandTitle(index) }, format: decibels))
        }
    }

    // MARK: Transcription

    private static func registerTranscription() {
        let screen = VGMenuScreenID.tab(.mediaVoice)
        VGMenuRegistry.register(section: VGMenuSectionDescriptor(id: VGVoiceMenu.transcriptionSection, screen: screen, order: 500, header: { VGStrings.Voice.Transcription.header }, footer: { context in
            return context.context.isPremium ? VGStrings.Voice.Transcription.footerPremium : VGStrings.Voice.Transcription.footerApple
        }))
        let autoOn: (VGMenuContext) -> Bool = { _ in
            return VGVoiceSettings.autoTranscribe.value
        }
        VGMenuRegistry.register(VGVoiceMenu.toggle("voice.wordBubbles", section: VGVoiceMenu.transcriptionSection, order: 100, setting: VGVoiceSettings.wordBubbles, title: { VGStrings.Voice.Transcription.wordBubbles }, subtitle: { VGStrings.Voice.Transcription.wordBubblesInfo }, keywords: { [VGStrings.Voice.Transcription.keyword] }))
        VGMenuRegistry.register(VGVoiceMenu.toggle("voice.autoTranscribe.enabled", section: VGVoiceMenu.transcriptionSection, order: 200, setting: VGVoiceSettings.autoTranscribe, title: { VGStrings.Voice.AutoTranscribe.enabled }, subtitle: { VGStrings.Voice.AutoTranscribe.enabledInfo }, keywords: { [VGStrings.Voice.Transcription.keyword] }))
        VGMenuRegistry.register(VGVoiceMenu.toggle("voice.autoTranscribe.roundVideos", section: VGVoiceMenu.transcriptionSection, order: 300, setting: VGVoiceSettings.autoTranscribeRoundVideos, title: { VGStrings.Voice.AutoTranscribe.roundVideos }, isVisible: autoOn))
        let formatOptions = VGTranscriptionFormat.allCases.map { format in
            return VGMenuChoiceOption(value: format.rawValue, title: { format.title })
        }
        VGMenuRegistry.register(VGMenuRow(id: "voice.autoTranscribe.format", section: VGVoiceMenu.transcriptionSection, order: 400, title: { VGStrings.Voice.AutoTranscribe.format }, subtitle: { VGStrings.Voice.AutoTranscribe.formatExample(format: (VGTranscriptionFormat(rawValue: VGVoiceSettings.autoTranscribeFormat.value) ?? .quote).title) }, kind: .choice(.global(VGVoiceSettings.autoTranscribeFormat), options: formatOptions), isVisible: autoOn))
        VGMenuRegistry.register(VGVoiceMenu.toggle("voice.autoTranscribe.translate", section: VGVoiceMenu.transcriptionSection, order: 500, setting: VGVoiceSettings.autoTranscribeTranslate, title: { VGStrings.Voice.AutoTranscribe.translate }, isVisible: autoOn))
        var languageOptions = [VGMenuChoiceOption(value: "", title: { VGStrings.Voice.AutoTranscribe.languageTelegram })]
        for code in VGVoiceMenu.translationLanguages {
            languageOptions.append(VGMenuChoiceOption(value: code, title: { VGVoiceMenu.languageName(code) }))
        }
        VGMenuRegistry.register(VGMenuRow(id: "voice.autoTranscribe.language", section: VGVoiceMenu.transcriptionSection, order: 600, title: { VGStrings.Voice.AutoTranscribe.language }, kind: .choice(.global(VGVoiceSettings.autoTranscribeLanguage), options: languageOptions), isVisible: { _ in
            return VGVoiceSettings.autoTranscribe.value && VGVoiceSettings.autoTranscribeTranslate.value
        }))
    }

    /// Language codes of the translation target (names come from the system, in Vengram's language).
    static let translationLanguages = ["en", "ru", "uk", "be", "kk", "uz", "de", "fr", "es", "it", "pt", "pl", "tr", "ar", "fa", "he", "hi", "id", "ja", "ko", "zh"]

    static func languageName(_ code: String) -> String {
        let locale = Locale(identifier: VGLocalization.shared.languageCode)
        guard let name = locale.localizedString(forLanguageCode: code) else {
            return code
        }
        return name.prefix(1).uppercased() + name.dropFirst()
    }

    // MARK: Playback and recording

    private static func registerPlayback() {
        let screen = VGMenuScreenID.tab(.mediaVoice)
        VGMenuRegistry.register(section: VGMenuSectionDescriptor(id: VGVoiceMenu.playbackSection, screen: screen, order: 600, header: { VGStrings.Voice.Playback.header }, footer: { _ in VGStrings.Voice.Playback.footer }))
        VGMenuRegistry.register(VGVoiceMenu.toggle("voice.disableAutoplay", section: VGVoiceMenu.playbackSection, order: 100, setting: VGVoiceSettings.disableAutoplay, title: { VGStrings.Voice.Playback.disableAutoplay }, subtitle: { VGStrings.Voice.Playback.disableAutoplayInfo }))
        VGMenuRegistry.register(VGVoiceMenu.toggle("voice.builtInMicrophone", section: VGVoiceMenu.playbackSection, order: 200, setting: VGVoiceSettings.builtInMicrophone, title: { VGStrings.Voice.Playback.builtInMicrophone }, subtitle: { VGStrings.Voice.Playback.builtInMicrophoneInfo }, keywords: { [VGStrings.Voice.Playback.keywordMicrophone] }))
        VGMenuRegistry.register(VGVoiceMenu.toggle("voice.keepMusic", section: VGVoiceMenu.playbackSection, order: 300, setting: VGVoiceSettings.keepMusicMirror, title: { VGStrings.Voice.Playback.keepMusic }, subtitle: { VGStrings.Voice.Playback.keepMusicInfo }))
    }
}
