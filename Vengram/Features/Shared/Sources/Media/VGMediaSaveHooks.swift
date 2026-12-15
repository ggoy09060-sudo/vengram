import Foundation
import VGCore

/// Saving media to Photos (SaveToCameraRoll).
public enum VGMediaSaveHooks {
    /// A video about to be saved to Photos: the first handler that returns a URL replaces the file with
    /// that one (a new temporary file the caller removes). Called off the main thread; may take a while.
    /// VGCallsMedia («Видео выше 30 fps — в 30 fps», after TGExtra).
    public static let videoForPhotos = VGHookPoint<(URL) -> URL?>("mediaSave.videoForPhotos")

    /// nil without handlers: SaveToCameraRoll then saves exactly as upstream.
    public static func videoNormalizer() -> ((URL) -> URL?)? {
        if VGMediaSaveHooks.videoForPhotos.isEmpty {
            return nil
        }
        return { url in
            for handler in VGMediaSaveHooks.videoForPhotos.handlers {
                if let result = handler(url) {
                    return result
                }
            }
            return nil
        }
    }
}
