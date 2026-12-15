import Foundation
import SwiftSignalKit
import VGCore

/// The part of VGVoice that the extensions (notification service, share) also link: settings with
/// `.extensions`, NSE handlers, attribute declarations. Owner: W3-1.
///
/// The voice settings are declared here rather than in VGVoice because upstream modules below the
/// feature layer read them on their hot paths (TelegramUI: the recorder and the playlist; the bubble
/// nodes: word bubbles). Reading is a snapshot load (VGCore), nothing else.
public enum VGVoiceShared {
    /// Called from `VGFeaturesShared.registerForApp()` and `.registerForExtension()`; check
    /// `VGCore.environment?.process` for what only one of them needs.
    public static func register() {
        VGVoiceSettings.declare()
        VGVoiceMessageAttributes.register()
    }
}

/// Every setting of the «Голос» zone, declared once. User switches are off by default; the «where to
/// apply» switches only act under their master switch, so the master alone gives a working default.
public enum VGVoiceSettings {
    // MARK: Voice changer

    public static let morphEnabled = VGSetting<Bool>("voice.morph.enabled", default: false)
    /// Preset id: anonymous, female, male, child, robot, custom (`VGVoicePresetID`).
    public static let morphPreset = VGSetting<String>("voice.morph.preset", default: "anonymous")
    public static let morphVoiceMessages = VGSetting<Bool>("voice.morph.voiceMessages", default: true)
    public static let morphRoundVideos = VGSetting<Bool>("voice.morph.roundVideos", default: true)
    public static let morphCalls = VGSetting<Bool>("voice.morph.calls", default: false)

    // MARK: «Свой голос» (user units, see VGVoiceParams)

    public static let customName = VGSetting<String>("voice.custom.name", default: "")
    /// Semitones −12…12.
    public static let customPitch = VGSetting<Double>("voice.custom.pitch", default: 0.0)
    /// −100…100 %.
    public static let customTimbre = VGSetting<Double>("voice.custom.timbre", default: 0.0)
    /// dB −12…12.
    public static let customBass = VGSetting<Double>("voice.custom.bass", default: 0.0)
    public static let customMid = VGSetting<Double>("voice.custom.mid", default: 0.0)
    public static let customTreble = VGSetting<Double>("voice.custom.treble", default: 0.0)
    public static let customGain = VGSetting<Double>("voice.custom.gain", default: 0.0)
    /// 0…100 %.
    public static let customDistortion = VGSetting<Double>("voice.custom.distortion", default: 0.0)
    public static let customReverb = VGSetting<Double>("voice.custom.reverb", default: 0.0)
    public static let customEcho = VGSetting<Double>("voice.custom.echo", default: 0.0)
    public static let customCompression = VGSetting<Double>("voice.custom.compression", default: 0.0)
    public static let customBreathiness = VGSetting<Double>("voice.custom.breathiness", default: 0.0)
    public static let customChorus = VGSetting<Double>("voice.custom.chorus", default: 0.0)
    public static let customFlanger = VGSetting<Double>("voice.custom.flanger", default: 0.0)
    public static let customVibratoDepth = VGSetting<Double>("voice.custom.vibratoDepth", default: 0.0)
    public static let customWet = VGSetting<Double>("voice.custom.wet", default: 100.0)
    /// Hz 0…12.
    public static let customVibratoRate = VGSetting<Double>("voice.custom.vibratoRate", default: 5.0)
    /// Hz 0…1000, 0 = off.
    public static let customRingMod = VGSetting<Double>("voice.custom.ringMod", default: 0.0)
    /// Bits 2…16, 16 = off.
    public static let customBitcrush = VGSetting<Double>("voice.custom.bitcrush", default: 16.0)
    public static let customTelephone = VGSetting<Bool>("voice.custom.telephone", default: false)

    // MARK: Playback equalizer

    public static let eqEnabled = VGSetting<Bool>("voice.eq.enabled", default: false)
    /// flat, bass, vocal, treble, custom.
    public static let eqPreset = VGSetting<String>("voice.eq.preset", default: "flat")
    /// dB −12…12; 60 Hz, 230 Hz, 910 Hz, 3.6 kHz, 14 kHz.
    public static let eqBand0 = VGSetting<Double>("voice.eq.band0", default: 0.0)
    public static let eqBand1 = VGSetting<Double>("voice.eq.band1", default: 0.0)
    public static let eqBand2 = VGSetting<Double>("voice.eq.band2", default: 0.0)
    public static let eqBand3 = VGSetting<Double>("voice.eq.band3", default: 0.0)
    public static let eqBand4 = VGSetting<Double>("voice.eq.band4", default: 0.0)
    public static let eqAudio = VGSetting<Bool>("voice.eq.audio", default: true)
    public static let eqRoundVideos = VGSetting<Bool>("voice.eq.roundVideos", default: true)
    public static let eqVideos = VGSetting<Bool>("voice.eq.videos", default: true)

    public static var eqBands: [VGSetting<Double>] {
        return [VGVoiceSettings.eqBand0, VGVoiceSettings.eqBand1, VGVoiceSettings.eqBand2, VGVoiceSettings.eqBand3, VGVoiceSettings.eqBand4]
    }

    // MARK: Transcription (the engine has no setting: owner's decision 2026-10-21)

    public static let wordBubbles = VGSetting<Bool>("voice.wordBubbles", default: false)
    public static let autoTranscribe = VGSetting<Bool>("voice.autoTranscribe.enabled", default: false)
    public static let autoTranscribeRoundVideos = VGSetting<Bool>("voice.autoTranscribe.roundVideos", default: false)
    /// plain, quote, bold, italic, underline, strikethrough, monospace, spoiler.
    public static let autoTranscribeFormat = VGSetting<String>("voice.autoTranscribe.format", default: "quote")
    public static let autoTranscribeTranslate = VGSetting<Bool>("voice.autoTranscribe.translate", default: false)
    /// Language code of the translation; "" = the language of Telegram's interface.
    public static let autoTranscribeLanguage = VGSetting<String>("voice.autoTranscribe.language", default: "")

    // MARK: Playback and recording

    /// Do not play the next unheard voice message / round video after the current one ends.
    public static let disableAutoplay = VGSetting<Bool>("voice.disableAutoplay", default: false)
    /// Record voice messages and round videos with the built-in microphone even with a headset (SG-F3).
    public static let builtInMicrophone = VGSetting<Bool>("voice.builtInMicrophone", default: false)
    /// Mirror of the upstream `MediaInputSettings.pauseMusicOnRecording` (inverted) so the menu row
    /// redraws when Data & Storage changes it. Upstream stays the only source of truth.
    public static let keepMusicMirror = VGSetting<Bool>("voice.keepMusicMirror", default: false, flags: [.noExport])

    static func declare() {
        let _ = VGVoiceSettings.morphEnabled
        let _ = VGVoiceSettings.morphPreset
        let _ = VGVoiceSettings.morphVoiceMessages
        let _ = VGVoiceSettings.morphRoundVideos
        let _ = VGVoiceSettings.morphCalls
        let _ = VGVoiceSettings.customName
        let _ = VGVoiceSettings.customPitch
        let _ = VGVoiceSettings.customTimbre
        let _ = VGVoiceSettings.customBass
        let _ = VGVoiceSettings.customMid
        let _ = VGVoiceSettings.customTreble
        let _ = VGVoiceSettings.customGain
        let _ = VGVoiceSettings.customDistortion
        let _ = VGVoiceSettings.customReverb
        let _ = VGVoiceSettings.customEcho
        let _ = VGVoiceSettings.customCompression
        let _ = VGVoiceSettings.customBreathiness
        let _ = VGVoiceSettings.customChorus
        let _ = VGVoiceSettings.customFlanger
        let _ = VGVoiceSettings.customVibratoDepth
        let _ = VGVoiceSettings.customWet
        let _ = VGVoiceSettings.customVibratoRate
        let _ = VGVoiceSettings.customRingMod
        let _ = VGVoiceSettings.customBitcrush
        let _ = VGVoiceSettings.customTelephone
        let _ = VGVoiceSettings.eqEnabled
        let _ = VGVoiceSettings.eqPreset
        let _ = VGVoiceSettings.eqBand0
        let _ = VGVoiceSettings.eqBand1
        let _ = VGVoiceSettings.eqBand2
        let _ = VGVoiceSettings.eqBand3
        let _ = VGVoiceSettings.eqBand4
        let _ = VGVoiceSettings.eqAudio
        let _ = VGVoiceSettings.eqRoundVideos
        let _ = VGVoiceSettings.eqVideos
        let _ = VGVoiceSettings.wordBubbles
        let _ = VGVoiceSettings.autoTranscribe
        let _ = VGVoiceSettings.autoTranscribeRoundVideos
        let _ = VGVoiceSettings.autoTranscribeFormat
        let _ = VGVoiceSettings.autoTranscribeTranslate
        let _ = VGVoiceSettings.autoTranscribeLanguage
        let _ = VGVoiceSettings.disableAutoplay
        let _ = VGVoiceSettings.builtInMicrophone
        let _ = VGVoiceSettings.keepMusicMirror
    }
}

/// An effect the voice recorder runs over every captured block before the waveform and the encoder
/// see it, so the real voice is never written anywhere. Created once per recording (recorder queue).
public protocol VGVoiceRecordingEffect: AnyObject {
    /// Mono Int16 samples, processed in place; the length never changes. Recorder queue.
    func process(_ samples: UnsafeMutablePointer<Int16>, count: Int, sampleRate: Int)
}

public enum VGVoiceRecordingHooks {
    /// Provider (first non-nil wins), asked when a voice message recording starts. VGVoice.
    public static let effect = VGHookPoint<() -> VGVoiceRecordingEffect?>("voice.recordingEffect")

    /// `ManagedAudioRecorderContext.init`. Without handlers: nil, upstream behaviour.
    public static func makeEffect() -> VGVoiceRecordingEffect? {
        if VGVoiceRecordingHooks.effect.isEmpty {
            return nil
        }
        for handler in VGVoiceRecordingHooks.effect.handlers {
            if let effect = handler() {
                return effect
            }
        }
        return nil
    }

    /// Post-processing of a finished voice message recording (the Ogg Opus stream) before it is sent or
    /// previewed: the first handler that returns a signal wins; the signal answers nil to keep the
    /// recording as it is. VGVoice («Запикивать мат», after FullGram).
    public static let finishedRecording = VGHookPoint<(Data) -> Signal<Data?, NoError>?>("voice.finishedRecording")

    /// `ManagedAudioRecorder.takenRecordedData`. Without handlers: the recording itself.
    public static func processFinishedRecording(_ data: Data) -> Signal<Data?, NoError> {
        if VGVoiceRecordingHooks.finishedRecording.isEmpty {
            return .single(nil)
        }
        for handler in VGVoiceRecordingHooks.finishedRecording.handlers {
            if let signal = handler(data) {
                return signal
            }
        }
        return .single(nil)
    }

    /// `SharedMediaPlayer.setActionAtEnd`: stop after a voice message / round video instead of
    /// playing the next unheard one.
    public static var disablesNextVoiceAutoplay: Bool {
        return VGVoiceSettings.disableAutoplay.value
    }
}
