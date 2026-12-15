// Compiled into IntentsExtensionLib (filegroup //Vengram/VGHooks:SiriIntentsHookSources):
// launch of Vengram in the Siri intents extension. «Mark as read» from Siri goes through
// `applyMaxReadIndexInteractively` → `VGPresenceHooks.sendReadReceipt`, whose ghost-mode handler
// lives in VGFeaturesShared; without this launch the point is empty there and Siri reads past
// ghost mode. Accounts opened by the extension go through `Account.init` (VGAccountHooks).

import Foundation
import VGCore
import VGFeaturesShared

private var vgSiriIntentsStarted = false
private let vgSiriIntentsLock = NSLock()

/// GHOST hook target: before `initializeAccountManagement()` and before any account is opened. The
/// first call starts Vengram in the process; a later one (iOS keeps the process for the next
/// request) reads the settings files again, so chat protection and ghost mode changed in the app
/// apply at once.
func vgSiriIntentsDidStart(appGroupPath: String) {
    vgSiriIntentsLock.lock()
    defer {
        vgSiriIntentsLock.unlock()
    }
    if vgSiriIntentsStarted {
        VGCore.reloadSettings()
        return
    }
    vgSiriIntentsStarted = true
    VGCore.bootstrap(VGCoreEnvironment(appGroupPath: appGroupPath, process: .intents))
    // Handlers register on the main thread (VGHookPoint contract).
    if Thread.isMainThread {
        VGFeaturesShared.registerForExtension()
    } else {
        DispatchQueue.main.sync {
            VGFeaturesShared.registerForExtension()
        }
    }
    VGHookRegistry.freeze()
}
