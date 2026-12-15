import Foundation
import SwiftSignalKit
import TelegramCore
import AccountContext
import VGCore
import VGFeaturesShared
import VGCameraPipeline
import VGVoiceDSP

/// Owns one C voice chain. Not shared between threads: one owner processes with it.
final class VGVoiceChainBox {
    let chain: OpaquePointer

    init?(params: VGVoiceParams, maxSampleRate: UInt32) {
        var params = params
        guard let chain = VGVoiceChainCreate(&params, maxSampleRate) else {
            return nil
        }
        self.chain = chain
    }

    deinit {
        VGVoiceChainDestroy(self.chain)
    }
}

/// The voice changer inside the voice message recorder (`VGVoiceRecordingHooks.effect`): every 20 ms
/// block is changed before the waveform, the level meter and the Opus encoder see it, so the real voice
/// is never written and every way of sending gets the changed file — send at once, record → listen →
/// send, pause and continue, drafts, trimming, replies to stories, scheduled sending. Duration and
/// waveform are those of the changed sound because the recorder measures what it encodes.
final class VGVoiceRecorderEffect: VGVoiceRecordingEffect {
    /// nil: the chain could not be created (out of memory). The recorder then writes silence, never
    /// the real voice the user asked to change.
    private let box: VGVoiceChainBox?

    init(params: VGVoiceParams) {
        let box = VGVoiceChainBox(params: params, maxSampleRate: 48000)
        if let box {
            VGVoiceChainPrepare(box.chain, 48000)
        }
        self.box = box
    }

    func process(_ samples: UnsafeMutablePointer<Int16>, count: Int, sampleRate: Int) {
        guard let box = self.box else {
            samples.update(repeating: 0, count: count)
            return
        }
        VGVoiceChainProcessInt16(box.chain, samples, count, 1, UInt32(max(8000, sampleRate)))
    }
}

/// The voice changer as a round video audio stage (`VGCameraHooks.roundVideoAudioStage`, W3-2 R3). The
/// chain is created on the first block, on the pipeline's queue: the hook is also asked with a nominal
/// format just to learn whether processing is needed, and that must stay cheap.
final class VGVoiceRoundVideoStage: VGRoundVideoAudioStage {
    private let params: VGVoiceParams
    private let format: VGRoundVideoAudioFormat
    private var box: VGVoiceChainBox?
    private var failed = false

    init(params: VGVoiceParams, format: VGRoundVideoAudioFormat) {
        self.params = params
        self.format = format
    }

    var hasFailed: Bool {
        return self.failed
    }

    func process(_ samples: UnsafeMutablePointer<Float>, frameCount: Int) {
        if self.box == nil && !self.failed {
            let sampleRate = UInt32(max(8000.0, min(96000.0, self.format.sampleRate)))
            self.box = VGVoiceChainBox(params: self.params, maxSampleRate: sampleRate)
            self.failed = self.box == nil
        }
        guard let box = self.box else {
            // No chain: silence, and the processor refuses the clip (`hasFailed`).
            samples.update(repeating: 0.0, count: frameCount * max(1, self.format.channelCount))
            return
        }
        VGVoiceChainProcessFloat(box.chain, samples, frameCount, max(1, self.format.channelCount), UInt32(max(8000.0, self.format.sampleRate)))
    }
}

/// The account the UI works with now: voice messages are recorded from the primary account's chats
/// (the chat and the story reply both use it). Atomic: the recorder asks on its own queue.
final class VGVoiceAccounts {
    static let shared = VGVoiceAccounts()

    private let primaryAccount = Atomic<VGAccountID?>(value: nil)
    private(set) var contexts: [AccountRecordId: AccountContext] = [:]
    private var disposable: Disposable?
    private var isStarted = false

    var primary: VGAccountID? {
        return self.primaryAccount.with { $0 }
    }

    /// Main thread; idempotent. Called from `VGLifecycleHooks.rootControllersDidLoad`.
    func start(sharedContext: SharedAccountContext) {
        if self.isStarted {
            return
        }
        self.isStarted = true
        self.disposable = (sharedContext.activeAccountContexts
        |> deliverOnMainQueue).start(next: { [weak self] value in
            guard let self else {
                return
            }
            let _ = self.primaryAccount.swap(value.primary?.account.id.gg)
            var contexts: [AccountRecordId: AccountContext] = [:]
            for (id, context, _) in value.accounts {
                contexts[id] = context
            }
            self.contexts = contexts
        })
    }

    func context(for account: AccountRecordId) -> AccountContext? {
        return self.contexts[account]
    }
}

enum VGVoiceMorphHooks {
    static func register() {
        VGVoiceRecordingHooks.effect.register({
            guard let params = VGVoicePresets.effectiveParams(scope: .voiceMessages, account: VGVoiceAccounts.shared.primary) else {
                return nil
            }
            return VGVoiceRecorderEffect(params: params)
        }, order: 100)

        VGCameraHooks.roundVideoAudioStage.register({ format in
            guard let params = VGVoicePresets.effectiveParams(scope: .roundVideos, account: format.accountId) else {
                return nil
            }
            return VGVoiceRoundVideoStage(params: params, format: format)
        }, order: 100)
    }
}
