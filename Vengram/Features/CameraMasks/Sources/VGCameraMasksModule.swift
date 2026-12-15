import Foundation
import TelegramCore
import AccountContext
import VGCore
import VGHooks
import VGCameraPipeline
import VGCallCameraHooks
import VGCallsMediaHooks
import VGFeaturesShared

/// Entry point of the VGCameraMasks feature module. Owner: W3-2.
public enum VGCameraMasksModule {
    /// Declares settings, menu rows, hook handlers and migrations. Called once on the main
    /// thread from `VGFeatures.registerAll()`, before `VGHookRegistry.freeze()`.
    public static func register() {
        assert(Thread.isMainThread)
        VGCameraPipelineSettings.declare()
        VGMaskSettings.declare()
        VGVirtualCameraSettings.declare()
        VGCameraMasksMigrations.register()

        // Round videos: the masks button, panel and processor exist only while masks are on (or
        // the anonymous mode of this account is). Otherwise the camera screen is upstream's.
        VGCameraHooks.roundVideoCamera.register({ context in
            guard VGMaskEngine.isActive(for: context.accountId) else {
                return nil
            }
            return VGRoundVideoMasksExtension(accountId: context.accountId)
        }, order: 100)

        // Calls: one processor in the capturer's frame hook (returns at once while masks are off),
        // the virtual camera's capturer, and two buttons in the call screen's column.
        VGCallMasks.install()
        VGCallCameraHooks.cameraCapturer.register({
            return VGVirtualCameraFeeder.makeCapturer()
        }, order: 100)
        VGCallCameraHooks.cameraSwitch.register({ capturer, isFront in
            return VGVirtualCameraFeeder.switchCamera(capturer: capturer, isFront: isFront)
        }, order: 100)
        VGCallsMediaHooks.overlayItems.register({ screen in
            let accountId = screen.context.account.id.gg
            VGCallMasks.shared.currentAccount = accountId
            // Only the buttons of features that are on: with both off the call screen gets no overlay.
            var items: [VGCallOverlayItem] = []
            if VGMaskSettings.inCalls.value || VGAnonymousMode.isActive.value(for: accountId) {
                items.append(VGCallMasksOverlayItem(accountId: accountId))
            }
            if VGVirtualCameraSettings.enabled.value {
                items.append(VGVirtualCameraOverlayItem(call: screen.call, groupCall: screen.groupCall))
            }
            return items
        }, order: 200)

        // Outgoing media: the photo watermark and «video as a round video».
        VGPhotoWatermarkHandler.register()
        VGRoundVideoImportHandler.register()

        // Telegram's size limit of a round video, known before any round video is encoded (the
        // gallery ones too, which never open the round camera); the camera re-reads it.
        VGLifecycleHooks.rootControllersDidLoad.register({ context, _ in
            VGRoundVideoServerLimits.update(encoding: context.getAppConfigValue("round_video_encoding") as? [String: Any])
            // The calls' account and own video for masks and the virtual camera, also without a call screen.
            VGCameraCallsMonitor.shared.start(sharedContext: context.sharedContext)
        }, order: 300)

        VGCameraMasksMenu.register()

        // Files of the old app (own masks, virtual camera media): moved once, off the launch
        // thread; each is a single existence check when there is nothing to move.
        VGMaskStore.migrateLegacyMasksIfNeeded()
        VGVirtualCameraLibrary.migrateLegacyFilesIfNeeded()
    }
}
