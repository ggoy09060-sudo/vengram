import Foundation
import VGCore
import VGFeaturesShared

/// Old Vengram keys → `voice.*`. Same bundle id, so the old UserDefaults are still there.
/// Not carried over (owner's decisions 2026-10-21): the transcription engine switches
/// (`FontCustomization.useTelegramServerTranscription`, SG `transcriptionBackend`), the voice clone
/// (`GG.voiceClone.*` and its model files), tempo and reverse (no longer parameters: one graph that never
/// changes the length, for voice messages, round videos and calls alike).
enum VGVoiceMigrations {
    static func register() {
        VGMigrations.registerGlobal(id: "voice.v1") { legacy in
            VGVoiceMigrations.migrateMorpher(legacy)
            VGVoiceMigrations.migrateEqualizer(legacy)
            VGVoiceMigrations.migrateTranscription(legacy)
            VGVoiceMigrations.migratePlayback(legacy)
            VGVoiceMigrations.dropRemoved(legacy)
        }
    }

    private static func clamp(_ value: Double, _ range: ClosedRange<Double>) -> Double {
        return min(range.upperBound, max(range.lowerBound, value))
    }

    private static func migrateMorpher(_ legacy: VGLegacyDefaults) {
        let presetIds: [Int: String] = [1: "anonymous", 2: "female", 3: "male", 4: "child", 5: "robot", 6: "custom"]
        let enabled = legacy.bool("VoiceMorpher.isEnabled") ?? false
        if let preset = legacy.int("VoiceMorpher.selectedPreset") {
            if let id = presetIds[preset] {
                VGVoiceSettings.morphPreset.set(id)
                VGVoiceSettings.morphEnabled.set(enabled)
            } else {
                // 0 = «off», 7 = the voice clone, which is not carried over: the changer stays off rather
                // than silently using another voice.
                VGVoiceSettings.morphEnabled.set(false)
            }
        }
        if let name = legacy.string("VoiceMorpher.customName") {
            VGVoiceSettings.customName.set(name)
        }
        if let value = legacy.double("VoiceMorpher.customPitchShift") {
            VGVoiceSettings.customPitch.set(VGVoiceMigrations.clamp(value / 100.0, -12.0 ... 12.0))
        }
        if let value = legacy.double("VoiceMorpher.customFormantShift") {
            VGVoiceSettings.customTimbre.set(VGVoiceMigrations.clamp(value / 1200.0 * 100.0, -100.0 ... 100.0))
        }
        let decibels: [(String, VGSetting<Double>)] = [
            ("VoiceMorpher.customBassEQ", VGVoiceSettings.customBass),
            ("VoiceMorpher.customMidEQ", VGVoiceSettings.customMid),
            ("VoiceMorpher.customTrebleEQ", VGVoiceSettings.customTreble),
            ("VoiceMorpher.customGain", VGVoiceSettings.customGain)
        ]
        for (key, setting) in decibels {
            if let value = legacy.double(key) {
                setting.set(VGVoiceMigrations.clamp(value, -12.0 ... 12.0))
            }
        }
        let percents: [(String, VGSetting<Double>)] = [
            ("VoiceMorpher.customDistortionAmount", VGVoiceSettings.customDistortion),
            ("VoiceMorpher.customReverbAmount", VGVoiceSettings.customReverb),
            ("VoiceMorpher.customDelayAmount", VGVoiceSettings.customEcho),
            ("VoiceMorpher.customCompression", VGVoiceSettings.customCompression),
            ("VoiceMorpher.customBreathiness", VGVoiceSettings.customBreathiness),
            ("VoiceMorpher.customChorusAmount", VGVoiceSettings.customChorus),
            ("VoiceMorpher.customFlangerAmount", VGVoiceSettings.customFlanger),
            ("VoiceMorpher.customVibratoDepth", VGVoiceSettings.customVibratoDepth),
            ("VoiceMorpher.customDryWetMix", VGVoiceSettings.customWet)
        ]
        for (key, setting) in percents {
            if let value = legacy.double(key) {
                setting.set(VGVoiceMigrations.clamp(value, 0.0 ... 100.0))
            }
        }
        if let value = legacy.double("VoiceMorpher.customVibratoRate") {
            VGVoiceSettings.customVibratoRate.set(VGVoiceMigrations.clamp(value, 0.0 ... 12.0))
        }
        if let value = legacy.double("VoiceMorpher.customRingModFreq") {
            VGVoiceSettings.customRingMod.set(VGVoiceMigrations.clamp(value, 0.0 ... 1000.0))
        }
        if let value = legacy.double("VoiceMorpher.customBitcrushBits") {
            VGVoiceSettings.customBitcrush.set(VGVoiceMigrations.clamp(value, 2.0 ... 16.0))
        }
        if let value = legacy.bool("VoiceMorpher.customPhoneFilter") {
            VGVoiceSettings.customTelephone.set(value)
        }
        let keys = ["isEnabled", "selectedPreset", "customName", "customPitchShift", "customRate", "customDistortionAmount", "customReverbAmount", "customDelayAmount", "customFormantShift", "customBassEQ", "customMidEQ", "customTrebleEQ", "customCompression", "customGain", "customVibratoRate", "customVibratoDepth", "customBreathiness", "customDryWetMix", "customChorusAmount", "customRingModFreq", "customBitcrushBits", "customFlangerAmount", "customPhoneFilter", "customReverseAudio"]
        for key in keys {
            legacy.removeLegacyKey("VoiceMorpher." + key)
        }
    }

    private static func migrateEqualizer(_ legacy: VGLegacyDefaults) {
        // The preset first, then the bands: choosing a preset rewrites the bands with its own gains
        // (VGVoiceEqualizer), so bands written before it were lost. Written after it, bands that
        // differ from the preset turn it into «Свой», as moving a band by hand does.
        if let preset = legacy.string("GG.eq.preset"), ["flat", "bass", "vocal", "treble", "custom"].contains(preset) {
            VGVoiceSettings.eqPreset.set(preset)
        }
        var hasGain = false
        for (index, setting) in VGVoiceSettings.eqBands.enumerated() {
            let key = "GG.eq.band.\(index)"
            if let value = legacy.double(key) {
                let clamped = VGVoiceMigrations.clamp(value, -12.0 ... 12.0)
                setting.set(clamped)
                hasGain = hasGain || abs(clamped) > 0.05
            }
            legacy.removeLegacyKey(key)
        }
        let audio = legacy.bool("GG.eq.voice")
        let round = legacy.bool("GG.eq.videoCircle")
        let video = legacy.bool("GG.eq.video")
        if audio != nil || round != nil || video != nil {
            VGVoiceSettings.eqAudio.set(audio ?? false)
            VGVoiceSettings.eqRoundVideos.set(round ?? false)
            VGVoiceSettings.eqVideos.set(video ?? false)
            // The old equalizer was «on» when some band had gain and some kind of media was ticked.
            VGVoiceSettings.eqEnabled.set(hasGain && ((audio ?? false) || (round ?? false) || (video ?? false)))
        }
        for key in ["GG.eq.voice", "GG.eq.videoCircle", "GG.eq.video", "GG.eq.preset"] {
            legacy.removeLegacyKey(key)
        }
    }

    private static func migrateTranscription(_ legacy: VGLegacyDefaults) {
        if let value = legacy.bool("MiscSettings.autoTranscribeOwnVoice") {
            VGVoiceSettings.autoTranscribe.set(value)
        }
        if let value = legacy.string("MiscSettings.voiceTranscriptionFormat"), let format = VGTranscriptionFormat(rawValue: value) {
            VGVoiceSettings.autoTranscribeFormat.set(format.rawValue)
        }
        if let value = legacy.bool("MiscSettings.autoTranscribeTranslate") {
            VGVoiceSettings.autoTranscribeTranslate.set(value)
        }
        if let value = legacy.string("MiscSettings.autoTranscribeTargetLanguage") {
            VGVoiceSettings.autoTranscribeLanguage.set(value)
        }
        for key in ["MiscSettings.autoTranscribeOwnVoice", "MiscSettings.voiceTranscriptionFormat", "MiscSettings.autoTranscribeTranslate", "MiscSettings.autoTranscribeTargetLanguage"] {
            legacy.removeLegacyKey(key)
        }
    }

    private static func migratePlayback(_ legacy: VGLegacyDefaults) {
        if let value = legacy.bool("disableNextVoiceAutoPlay") {
            VGVoiceSettings.disableAutoplay.set(value)
            legacy.removeLegacyKey("disableNextVoiceAutoPlay")
        }
        if let value = legacy.bool("forceBuiltInMic") {
            VGVoiceSettings.builtInMicrophone.set(value)
            legacy.removeLegacyKey("forceBuiltInMic")
        }
    }

    /// Keys and files of what is not carried over. The clone models were hundreds of megabytes in
    /// `Documents/voices`, in the iCloud backup: they are removed once, off the main thread.
    private static func dropRemoved(_ legacy: VGLegacyDefaults) {
        for key in ["FontCustomization.useTelegramServerTranscription", "transcriptionBackend", "GG.voiceClone.selectedVoiceId", "GG.voiceClone.cacheDiskLimitMB", "GG.voiceClone.catalog.json", "GG.voiceClone.catalogVersion", "GG.voiceClone.fetchedAt"] {
            legacy.removeLegacyKey(key)
        }
        DispatchQueue.global(qos: .utility).async {
            guard let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else {
                return
            }
            let voices = documents.appendingPathComponent("voices", isDirectory: true)
            if FileManager.default.fileExists(atPath: voices.path) {
                try? FileManager.default.removeItem(at: voices)
            }
        }
    }
}
