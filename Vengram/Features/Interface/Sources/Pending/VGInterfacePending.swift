import Foundation
import UIKit
import Display
import AccountContext
import VGCore
import VGHooks

// Registrations on the Settings tab points (dynamic rows, order) and on
// `VGChatScreenHooks.openDocument`.

enum VGInterfacePending {
    static func register() {
        VGSettingsTabPending.register()

        // R9: an `.icons` pack or a `.ggbadge` tapped in a chat installs instead of opening as a
        // document (the old client did this for icon packs, `OpenChatMessage.swift:241`).
        VGChatScreenHooks.openDocument.register({ request in
            let name = request.fileName.lowercased()
            let url = URL(fileURLWithPath: request.path)
            if name.hasSuffix("." + VGIconPackStorage.fileExtension) {
                VGIconPackScreens.install(archive: url, context: request.context, from: request.controller, confirm: true)
                return true
            }
            if name.hasSuffix(".ggbadge") {
                VGBadgeGallery.importFile(url, context: request.context, from: request.controller)
                return true
            }
            return false
        })
    }
}
