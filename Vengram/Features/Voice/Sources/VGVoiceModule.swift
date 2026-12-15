import Foundation
import AccountContext
import TelegramAudio
import VGCore
import VGHooks
import VGFeaturesShared

/// Entry point of the VGVoice feature module. Owner: W3-1.
public enum VGVoiceModule {
    /// Declares settings, menu rows, hook handlers and migrations. Called once on the main
    /// thread from `VGFeatures.registerAll()`, before `VGHookRegistry.freeze()`.
    public static func register() {
        // Settings are declared by VGVoiceShared (VGFeaturesShared): upstream modules read them.
        VGVoiceMigrations.register()
        VGVoiceMenu.register()
        // FullGram: «Запикивать мат».
        VGProfanityBleep.register()
        // TGExtra: video → voice.
        VGVideoToVoice.register()

        // The voice changer: recorder (voice messages), round video audio stage, calls.
        VGVoiceMorphHooks.register()
        // «Всегда встроенный микрофон» (SG-F3), read by ManagedAudioSession while recording.
        VGAudioSessionHooks.prefersBuiltInMicrophoneForRecording.register({
            return VGVoiceSettings.builtInMicrophone.value
        }, order: 100)
        // Auto-transcription of own voice messages and round videos.
        VGAutoTranscription.register()

        VGLifecycleHooks.rootControllersDidLoad.register({ context, _ in
            let sharedContext = context.sharedContext
            VGVoiceAccounts.shared.start(sharedContext: sharedContext)
            VGVoiceCallEffectController.shared.start(sharedContext: sharedContext)
            VGVoiceKeepMusic.shared.start(sharedContext: sharedContext)
        }, order: 300)

        // Publishes the playback equalizer's parameters (one subscription for the process).
        VGVoiceEqualizer.start()
    }
}
