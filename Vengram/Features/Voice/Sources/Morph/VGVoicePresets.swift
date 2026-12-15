import Foundation
import VGCore
import VGFeaturesShared
import VGVoiceDSP

/// The voice changer's presets. One parameter set drives the same C graph on all three paths
/// (voice messages, round videos, calls), so a preset sounds the same everywhere.
enum VGVoicePresetID: String, CaseIterable {
    case anonymous
    case female
    case male
    case child
    case robot
    case custom

    var title: String {
        switch self {
        case .anonymous:
            return VGStrings.Voice.Preset.anonymous
        case .female:
            return VGStrings.Voice.Preset.female
        case .male:
            return VGStrings.Voice.Preset.male
        case .child:
            return VGStrings.Voice.Preset.child
        case .robot:
            return VGStrings.Voice.Preset.robot
        case .custom:
            let name = VGVoiceSettings.customName.value.trimmingCharacters(in: .whitespacesAndNewlines)
            return name.isEmpty ? VGStrings.Voice.Preset.custom : name
        }
    }

    var subtitle: String {
        switch self {
        case .anonymous:
            return VGStrings.Voice.Preset.anonymousInfo
        case .female:
            return VGStrings.Voice.Preset.femaleInfo
        case .male:
            return VGStrings.Voice.Preset.maleInfo
        case .child:
            return VGStrings.Voice.Preset.childInfo
        case .robot:
            return VGStrings.Voice.Preset.robotInfo
        case .custom:
            return VGStrings.Voice.Preset.customInfo
        }
    }
}

/// Where a voice is changed. The anonymous mode (W3-2) overrides all three for its account.
enum VGVoiceScope {
    case voiceMessages
    case roundVideos
    case calls
}

enum VGVoicePresets {
    static func params(for preset: VGVoicePresetID) -> VGVoiceParams {
        var p = VGVoiceParams()
        VGVoiceParamsSetIdentity(&p)
        switch preset {
        case .anonymous:
            // Lower and darker, compressed, with breath and a slow random drift of the pitch: the drift is
            // the «hardening» against simply shifting the voice back, now in audible units.
            p.pitchSemitones = -3.5
            p.timbre = -0.35
            p.bassDb = 2.0
            p.trebleDb = -2.0
            p.distortion = 0.18
            p.reverbMix = 0.12
            p.reverbSize = 0.35
            p.jitter = 0.6
            p.breathiness = 0.15
            p.compression = 0.45
        case .female:
            p.pitchSemitones = 5.0
            p.timbre = 0.45
            p.trebleDb = 2.0
            p.reverbMix = 0.04
        case .male:
            p.pitchSemitones = -3.5
            p.timbre = -0.45
            p.bassDb = 3.0
            p.reverbMix = 0.03
        case .child:
            p.pitchSemitones = 7.0
            p.timbre = 0.65
            p.trebleDb = 3.0
            p.reverbMix = 0.05
        case .robot:
            p.ringModHz = 55.0
            p.ringModMix = 0.65
            p.distortion = 0.35
            p.bitcrushBits = 10.0
            p.telephone = 0.3
            p.reverbMix = 0.18
            p.reverbSize = 0.3
            p.echoMix = 0.12
            p.echoDelayMs = 70.0
            p.echoFeedback = 0.25
            p.compression = 0.5
        case .custom:
            p = VGVoicePresets.customParams()
        }
        return p
    }

    static func customParams() -> VGVoiceParams {
        var p = VGVoiceParams()
        VGVoiceParamsSetIdentity(&p)
        p.pitchSemitones = Float(VGVoiceSettings.customPitch.value)
        p.timbre = Float(VGVoiceSettings.customTimbre.value / 100.0)
        p.bassDb = Float(VGVoiceSettings.customBass.value)
        p.midDb = Float(VGVoiceSettings.customMid.value)
        p.trebleDb = Float(VGVoiceSettings.customTreble.value)
        p.gainDb = Float(VGVoiceSettings.customGain.value)
        p.distortion = Float(VGVoiceSettings.customDistortion.value / 100.0)
        p.reverbMix = Float(VGVoiceSettings.customReverb.value / 100.0)
        p.reverbSize = 0.5
        p.echoMix = Float(VGVoiceSettings.customEcho.value / 100.0)
        p.echoDelayMs = 180.0
        p.echoFeedback = 0.3
        p.compression = Float(VGVoiceSettings.customCompression.value / 100.0)
        p.breathiness = Float(VGVoiceSettings.customBreathiness.value / 100.0)
        p.chorus = Float(VGVoiceSettings.customChorus.value / 100.0)
        p.flanger = Float(VGVoiceSettings.customFlanger.value / 100.0)
        p.vibratoRateHz = Float(VGVoiceSettings.customVibratoRate.value)
        p.vibratoDepth = Float(VGVoiceSettings.customVibratoDepth.value / 100.0)
        p.ringModHz = Float(VGVoiceSettings.customRingMod.value)
        p.ringModMix = p.ringModHz > 0.0 ? 0.7 : 0.0
        p.bitcrushBits = Float(VGVoiceSettings.customBitcrush.value)
        p.telephone = VGVoiceSettings.customTelephone.value ? 1.0 : 0.0
        p.wet = Float(VGVoiceSettings.customWet.value / 100.0)
        return p
    }

    /// The selected preset (an unknown stored value falls back to the default, so the master switch
    /// always has something to apply — the old «on, but nothing chosen» state cannot happen).
    static var selectedPreset: VGVoicePresetID {
        return VGVoicePresetID(rawValue: VGVoiceSettings.morphPreset.value) ?? .anonymous
    }

    /// What to apply now on this path for this account, or nil (the sound stays untouched). Reads
    /// snapshots only. The anonymous mode wins over the user's own choice and needs no master switch.
    static func effectiveParams(scope: VGVoiceScope, account: VGAccountID?) -> VGVoiceParams? {
        if let account, let anonymous = VGAnonymousMode.voicePreset(for: account), let preset = VGVoicePresetID(rawValue: anonymous) {
            return VGVoicePresets.nonIdentity(VGVoicePresets.params(for: preset))
        }
        guard VGVoiceSettings.morphEnabled.value else {
            return nil
        }
        switch scope {
        case .voiceMessages:
            guard VGVoiceSettings.morphVoiceMessages.value else {
                return nil
            }
        case .roundVideos:
            guard VGVoiceSettings.morphRoundVideos.value else {
                return nil
            }
        case .calls:
            guard VGVoiceSettings.morphCalls.value else {
                return nil
            }
        }
        return VGVoicePresets.nonIdentity(VGVoicePresets.params(for: VGVoicePresets.selectedPreset))
    }

    static func nonIdentity(_ params: VGVoiceParams) -> VGVoiceParams? {
        var params = params
        return VGVoiceParamsIsIdentity(&params) ? nil : params
    }

    /// Byte image of a parameter set: equal sets need no new chain.
    static func fingerprint(_ params: VGVoiceParams?) -> Data? {
        guard var params else {
            return nil
        }
        return withUnsafeBytes(of: &params) { Data($0) }
    }
}
