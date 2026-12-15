import Foundation
import VGSettingsUI
import VGFeaturesShared
import VGGhostMode
import VGAntiDelete
import VGMessages
import VGAppearance
import VGInterface
import VGVoice
import VGCameraMasks
import VGCallsMedia
import VGSecurity
import VGNetworkSpoof
import VGVless
import VGProfileExport
import VGExtras
import VGRegDate
import VGSessionBackup
import VGEncryption
import VGAI
import VGPlugins
import VGAntiScam

/// Aggregator of the feature modules, called from `AppDelegate` (see FOUNDATION_SPEC §2):
/// `VGCore.bootstrap` → `VGFeatures.registerAll()` → `VGCore.runGlobalMigrations()` →
/// `VGHookRegistry.freeze()`. Only `register()` calls live here; nobody edits it after wave 1.
public enum VGFeatures {
    public static func registerAll() {
        assert(Thread.isMainThread)
        // The menu skeleton first: features add rows to its sections.
        VGSettingsUI.register()
        VGFeaturesShared.registerForApp()
        VGGhostModeModule.register()
        VGAntiDeleteModule.register()
        VGMessagesModule.register()
        VGAppearanceModule.register()
        VGInterfaceModule.register()
        VGVoiceModule.register()
        VGCameraMasksModule.register()
        VGCallsMediaModule.register()
        VGSecurityModule.register()
        VGNetworkSpoofModule.register()
        VGVlessModule.register()
        VGProfileExportModule.register()
        // W5-SG: Swiftgram-parity features.
        VGExtrasModule.register()
        // W7-RD2: «Дата регистрации».
        VGRegDateModule.register()
        // Wraithgram: «Бэкап аккаунтов» (Keychain, no server).
        VGSessionBackupModule.register()
        // Darkgram (rewritten): «Шифрование» — messages encrypted with a chat password.
        VGEncryptionModule.register()
        // AstraGram + FullGram + Darkgram: «ИИ» with the user's own key.
        VGAIModule.register()
        // AstraGram: «Плагины» (JavaScript).
        VGPluginsModule.register()
        // FullGram: «Защита от скама».
        VGAntiScamModule.register()
    }
}
