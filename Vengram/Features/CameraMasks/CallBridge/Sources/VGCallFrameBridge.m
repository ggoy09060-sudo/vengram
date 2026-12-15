#import <VGCallFrameBridge/VGCallFrameBridge.h>

#import <os/lock.h>

static os_unfair_lock vgCallFrameLock = OS_UNFAIR_LOCK_INIT;
static VGCallFrameProcessorBlock vgCallFrameProcessor = nil;

@implementation VGCallFrameBridge

+ (void)setProcessor:(VGCallFrameProcessorBlock _Nullable)processor {
    VGCallFrameProcessorBlock copied = [processor copy];
    os_unfair_lock_lock(&vgCallFrameLock);
    vgCallFrameProcessor = copied;
    os_unfair_lock_unlock(&vgCallFrameLock);
}

+ (BOOL)hasProcessor {
    os_unfair_lock_lock(&vgCallFrameLock);
    BOOL result = vgCallFrameProcessor != nil;
    os_unfair_lock_unlock(&vgCallFrameLock);
    return result;
}

+ (CVPixelBufferRef _Nullable)copyProcessedPixelBuffer:(CVPixelBufferRef)pixelBuffer isFrontCamera:(BOOL)isFrontCamera rotation:(int)rotation {
    os_unfair_lock_lock(&vgCallFrameLock);
    VGCallFrameProcessorBlock processor = vgCallFrameProcessor;
    os_unfair_lock_unlock(&vgCallFrameLock);
    if (processor == nil) {
        return NULL;
    }
    CVPixelBufferRef result = processor(pixelBuffer, isFrontCamera, rotation);
    if (result == NULL) {
        return NULL;
    }
    if (CVPixelBufferGetWidth(result) != CVPixelBufferGetWidth(pixelBuffer) || CVPixelBufferGetHeight(result) != CVPixelBufferGetHeight(pixelBuffer) || CVPixelBufferGetPixelFormatType(result) != CVPixelBufferGetPixelFormatType(pixelBuffer)) {
        CVPixelBufferRelease(result);
        return NULL;
    }
    return result;
}

@end
