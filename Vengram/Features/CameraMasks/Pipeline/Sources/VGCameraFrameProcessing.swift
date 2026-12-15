import Foundation
import UIKit
import CoreMedia
import CoreVideo
import ImageIO
import VGCore

public enum VGCameraFacing: Equatable {
    case front
    case back
}

/// What a processor knows about a captured frame.
public struct VGCameraFrameInfo {
    public let facing: VGCameraFacing
    public let timestamp: CMTime
    /// Turns the buffer upright the way the user sees it (front camera: mirrored, like a selfie).
    public let orientation: CGImagePropertyOrientation

    public init(facing: VGCameraFacing, timestamp: CMTime, orientation: CGImagePropertyOrientation) {
        self.facing = facing
        self.timestamp = timestamp
        self.orientation = orientation
    }

    /// `quarterTurns` clockwise turns that make the buffer upright, then an optional horizontal flip.
    public static func orientation(quarterTurns: Int, mirrored: Bool) -> CGImagePropertyOrientation {
        switch ((quarterTurns % 4) + 4) % 4 {
        case 1:
            return mirrored ? .leftMirrored : .right
        case 2:
            return mirrored ? .downMirrored : .down
        case 3:
            return mirrored ? .rightMirrored : .left
        default:
            return mirrored ? .upMirrored : .up
        }
    }
}

/// One frame processor for every camera pipeline (CameraNeo, the legacy camera, calls): a frame in,
/// a frame of the same size and pixel format out. It runs once per frame, before the frame reaches
/// both the recorder and the live preview, so a mask is never rendered twice.
public protocol VGCameraFrameProcessor: AnyObject {
    /// Capture queue, every frame of the camera the user sees. Returns a new buffer of the same
    /// width, height and pixel format, or nil to keep the frame untouched (no mask selected, an
    /// unsupported format, a mask that is still being prepared).
    func process(_ pixelBuffer: CVPixelBuffer, info: VGCameraFrameInfo) -> CVPixelBuffer?
}

/// What the round-video camera screen tells a feature that extends it.
public struct VGRoundVideoCameraContext {
    public let accountId: VGAccountID
    /// Presents a UIKit controller (menus) over the camera screen.
    public let present: (UIViewController) -> Void

    public init(accountId: VGAccountID, present: @escaping (UIViewController) -> Void) {
        self.accountId = accountId
        self.present = present
    }
}

public struct VGRoundVideoCameraLayout: Equatable {
    public let containerSize: CGSize
    /// The preview circle in the container's coordinates.
    public let previewFrame: CGRect
    /// A recorded clip is shown instead of the camera: controls are hidden.
    public let isShowingResult: Bool
    public let isRecording: Bool
    public let isFrontCamera: Bool
    public let safeInsets: UIEdgeInsets

    public init(containerSize: CGSize, previewFrame: CGRect, isShowingResult: Bool, isRecording: Bool, isFrontCamera: Bool, safeInsets: UIEdgeInsets) {
        self.containerSize = containerSize
        self.previewFrame = previewFrame
        self.isShowingResult = isShowingResult
        self.isRecording = isRecording
        self.isFrontCamera = isFrontCamera
        self.safeInsets = safeInsets
    }
}

/// A feature's part of the round-video camera screen (masks). Created once per screen, only when
/// the feature is on; everything heavy inside is created lazily.
public protocol VGRoundVideoCameraExtension: AnyObject {
    /// Passed to the camera through `Camera.Configuration.frameProcessor`.
    var frameProcessor: VGCameraFrameProcessor? { get }
    /// Lives inside the preview circle above the camera preview and shows the processed frames
    /// while they differ from the raw camera. The screen sizes it to the circle.
    var previewOverlayView: UIView? { get }
    /// Lives above the screen's content and lays itself out in `update(layout:animated:)`.
    var controlsView: UIView? { get }
    /// Vertical band the controls occupy (container coordinates), for the zoom slider to avoid.
    var occupiedFrame: CGRect? { get }
    func update(layout: VGRoundVideoCameraLayout, animated: Bool)
    /// The screen is going away: stop everything, drop caches.
    func invalidate()
}

/// Format of the PCM a round-video audio stage receives.
public struct VGRoundVideoAudioFormat {
    public let sampleRate: Double
    public let channelCount: Int
    public let accountId: VGAccountID?

    public init(sampleRate: Double, channelCount: Int, accountId: VGAccountID?) {
        self.sampleRate = sampleRate
        self.channelCount = channelCount
        self.accountId = accountId
    }
}

/// A PCM effect applied to the audio track of a recorded round video (the voice changer, W3-1).
/// Created for one pass over one clip; `process` is called with consecutive chunks.
public protocol VGRoundVideoAudioStage: AnyObject {
    /// Interleaved Float32 samples in −1…1, processed in place. The frame count never changes:
    /// a round video keeps the length of its picture (pitch and timbre only, no tempo).
    func process(_ samples: UnsafeMutablePointer<Float>, frameCount: Int)
    /// The stage could not do its work (it silenced the samples instead): the clip must not be sent.
    var hasFailed: Bool { get }
}

public extension VGRoundVideoAudioStage {
    var hasFailed: Bool {
        return false
    }
}

public enum VGCameraHooks {
    /// Asked once per round-video camera screen, on the main thread. The first non-nil answer wins.
    public static let roundVideoCamera = VGHookPoint<(VGRoundVideoCameraContext) -> VGRoundVideoCameraExtension?>("camera.roundVideoCamera")

    /// Asked for every pass over a recorded clip's audio (background queue). Return nil when the
    /// effect is off or would not change the sound; every non-nil stage is applied in `order`.
    public static let roundVideoAudioStage = VGHookPoint<(VGRoundVideoAudioFormat) -> VGRoundVideoAudioStage?>("camera.roundVideoAudioStage")

    public static func makeRoundVideoCameraExtension(context: VGRoundVideoCameraContext) -> VGRoundVideoCameraExtension? {
        if VGCameraHooks.roundVideoCamera.isEmpty {
            return nil
        }
        for handler in VGCameraHooks.roundVideoCamera.handlers {
            if let result = handler(context) {
                return result
            }
        }
        return nil
    }

    static func makeAudioStages(format: VGRoundVideoAudioFormat) -> [VGRoundVideoAudioStage] {
        if VGCameraHooks.roundVideoAudioStage.isEmpty {
            return []
        }
        var result: [VGRoundVideoAudioStage] = []
        for handler in VGCameraHooks.roundVideoAudioStage.handlers {
            if let stage = handler(format) {
                result.append(stage)
            }
        }
        return result
    }

    /// True when some stage would currently process a clip (cheap: asks with a nominal format).
    static func hasActiveAudioStage(accountId: VGAccountID?) -> Bool {
        return !VGCameraHooks.makeAudioStages(format: VGRoundVideoAudioFormat(sampleRate: 48000.0, channelCount: 1, accountId: accountId)).isEmpty
    }
}
