// Compiled into ShareExtensionContext (filegroup //Vengram/VGHooks:ShareExtensionHookSources):
// photos sent from other apps through the share extension get the same size, JPEG quality and
// watermark as photos sent from the app (MEDIA-12). The settings are App Group ones
// (`VGOutgoingPhotoSettings`, `VGPhotoWatermarkSettings`); the handlers are the app's own.

import Foundation
import UIKit
import ImageCompression
import VGCore
import VGFeaturesShared
import VGCameraPipeline

/// From `vgShareExtensionDidStart`, before `VGHookRegistry.freeze()`.
func vgShareExtensionRegisterPhotoHandlers() {
    VGPhotoWatermarkSettings.declare()
    VGOutgoingImageHooks.parameters.register({ parameters in
        VGOutgoingPhotoSettings.apply(maxSide: &parameters.maxSide, jpegQuality: &parameters.jpegQuality, isHd: parameters.isHd)
    })
    VGOutgoingImageHooks.image.register({ image, _ in
        return VGPhotoWatermarkConfig.applyCurrent(to: image)
    }, order: 500)
}

/// GHOST hook target, before the shared items are read (`TGItemProviderSignals.setGGPhotoMaxPixelSize`):
/// the long side a shared photo is decoded to when Vengram changes something about it, 0 when
/// nothing changes (the item provider then compresses it itself, as upstream does).
func vgShareExtensionPhotoMaxPixelSize() -> CGFloat {
    let maxSide = VGOutgoingImageHooks.maxSide(1280.0, hd: false)
    let quality = VGOutgoingImageHooks.jpegQuality(0.52, hd: false)
    if maxSide == 1280.0 && quality == 0.52 && VGPhotoWatermarkConfig.current() == nil {
        return 0.0
    }
    return maxSide
}
