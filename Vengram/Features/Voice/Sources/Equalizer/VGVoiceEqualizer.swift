import Foundation
import SwiftSignalKit
import VGCore
import VGFeaturesShared
import VGVoiceDSP

/// The playback equalizer's control side: publishes the gains to the C core (`VGAudioEqualizerSetParameters`)
/// when they change and keeps the preset and the bands consistent. The renderers (MediaPlayer, the video
/// player ChunkMediaPlayerV2 — videos and round videos stay on their upstream player) pick changes up on
/// their next block without resetting their filters, so a change does not click.
enum VGVoiceEqualizer {
    enum Preset: String, CaseIterable {
        case flat
        case bass
        case vocal
        case treble
        case custom

        var gains: [Double]? {
            switch self {
            case .flat:
                return [0.0, 0.0, 0.0, 0.0, 0.0]
            case .bass:
                return [8.0, 5.0, 0.0, -1.0, -2.0]
            case .vocal:
                return [-2.0, 0.0, 6.0, 4.0, -1.0]
            case .treble:
                return [-3.0, -1.0, 0.0, 5.0, 8.0]
            case .custom:
                return nil
            }
        }

        var title: String {
            switch self {
            case .flat:
                return VGStrings.Voice.Eq.presetFlat
            case .bass:
                return VGStrings.Voice.Eq.presetBass
            case .vocal:
                return VGStrings.Voice.Eq.presetVocal
            case .treble:
                return VGStrings.Voice.Eq.presetTreble
            case .custom:
                return VGStrings.Voice.Eq.presetCustom
            }
        }
    }

    private static var disposable: Disposable?
    private static var lastPublished: [Float]?
    private static var lastPreset: String?
    /// The bands of a newly chosen preset are being written. The revision is delivered synchronously
    /// on the main thread, so every band written re-enters `syncPresetAndBands` while the others
    /// still hold the old values: without this the first band «moved by hand» turned the preset
    /// into «Свой» at once.
    private static var isApplyingPreset = false

    static var currentGains: [Double] {
        return VGVoiceSettings.eqBands.map { $0.value }
    }

    /// Main thread, from `register()`: one subscription for the lifetime of the process.
    static func start() {
        if VGVoiceEqualizer.disposable != nil {
            return
        }
        VGVoiceEqualizer.lastPreset = VGVoiceSettings.eqPreset.value
        VGVoiceEqualizer.publish()
        VGVoiceEqualizer.disposable = (VGSettingsStore.shared.revision
        |> deliverOnMainQueue).start(next: { _ in
            if VGVoiceEqualizer.isApplyingPreset {
                // The outer pass publishes once every band is written.
                return
            }
            VGVoiceEqualizer.syncPresetAndBands()
            VGVoiceEqualizer.publish()
        })
    }

    /// A newly chosen preset sets the bands; a band moved by hand turns the preset into «Свой».
    private static func syncPresetAndBands() {
        let preset = VGVoiceSettings.eqPreset.value
        let bands = VGVoiceEqualizer.currentGains
        if preset != VGVoiceEqualizer.lastPreset {
            VGVoiceEqualizer.lastPreset = preset
            if let gains = Preset(rawValue: preset)?.gains, gains != bands {
                VGVoiceEqualizer.isApplyingPreset = true
                for (index, setting) in VGVoiceSettings.eqBands.enumerated() {
                    setting.set(gains[index])
                }
                VGVoiceEqualizer.isApplyingPreset = false
            }
        } else if let gains = Preset(rawValue: preset)?.gains, gains != bands {
            VGVoiceEqualizer.lastPreset = Preset.custom.rawValue
            VGVoiceSettings.eqPreset.set(Preset.custom.rawValue)
        }
    }

    private static func publish() {
        let enabled = VGVoiceSettings.eqEnabled.value
        let gains = VGVoiceEqualizer.currentGains.map { Float($0) }
        let audio = enabled && VGVoiceSettings.eqAudio.value
        let roundVideo = enabled && VGVoiceSettings.eqRoundVideos.value
        let video = enabled && VGVoiceSettings.eqVideos.value
        let snapshot = gains + [audio ? 1.0 : 0.0, roundVideo ? 1.0 : 0.0, video ? 1.0 : 0.0]
        if snapshot == VGVoiceEqualizer.lastPublished {
            return
        }
        VGVoiceEqualizer.lastPublished = snapshot
        gains.withUnsafeBufferPointer { buffer in
            if let base = buffer.baseAddress {
                VGAudioEqualizerSetParameters(base, audio, roundVideo, video)
            }
        }
    }

    /// For the menu preview: the gains that are in effect for a preview (nil = off).
    static func previewGains() -> [Float]? {
        guard VGVoiceSettings.eqEnabled.value else {
            return nil
        }
        let gains = VGVoiceEqualizer.currentGains.map { Float($0) }
        return gains.contains(where: { abs($0) > 0.05 }) ? gains : nil
    }

    static func bandTitle(_ index: Int) -> String {
        let frequency = VGAudioEqualizerBandFrequency(Int32(index))
        if frequency >= 1000.0 {
            let kilohertz = Double(frequency) / 1000.0
            let formatted = kilohertz.truncatingRemainder(dividingBy: 1.0) == 0.0 ? String(Int(kilohertz)) : String(format: "%.1f", kilohertz)
            return VGStrings.Voice.Eq.kilohertz(value: formatted)
        }
        return VGStrings.Voice.Eq.hertz(value: String(Int(frequency)))
    }
}
