// Compiled into ShareExtensionContext (filegroup //Vengram/VGHooks:ShareExtensionHookSources):
// launch of Vengram in the share extension. Accounts opened there go through `Account.init`,
// whose Core point loads their Vengram settings (VGAccountHooks).

import Foundation
import VGCore
import VGFeaturesShared

private var vgShareExtensionStarted = false

/// GHOST hook target: on the main thread, before `initializeAccountManagement()` and before any
/// account is opened. The first call starts Vengram in the process; a later one (iOS may keep the
/// process for the next share) reads the settings files again.
func vgShareExtensionDidStart(appGroupPath: String) {
    assert(Thread.isMainThread)
    if vgShareExtensionStarted {
        VGCore.reloadSettings()
        return
    }
    vgShareExtensionStarted = true
    VGCore.bootstrap(VGCoreEnvironment(appGroupPath: appGroupPath, process: .share))
    VGFeaturesShared.registerForExtension()
    vgShareExtensionRegisterPhotoHandlers()
    VGHookRegistry.freeze()
}
