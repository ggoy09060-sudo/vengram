import Foundation
import VGCore
import VGHooks
import VGFeaturesShared

/// Entry point of the VGMessages feature module (W2-3): restriction bypasses, the outgoing text
/// pipeline, translation, the message menu and gestures, the «Чаты» and «Уведомления» sections.
public enum VGMessagesModule {
    /// Declares settings, menu rows, hook handlers and migrations. Called once on the main
    /// thread from `VGFeatures.registerAll()`, before `VGHookRegistry.freeze()`.
    public static func register() {
        // Settings shared with upstream modules and the extensions are declared by
        // VGMessagesShared.register() (called before this one by VGFeaturesShared.registerForApp()).
        let _ = VGOutgoingPipeline.replacementRules

        VGRestrictionHandlers.register()
        VGKeptMediaMenu.register()
        VGMessageDecorations.register()
        VGOutgoingPipeline.register()
        VGOutgoingTransforms.register()
        VGTranslationProviders.register()
        VGTranslateBeforeSending.register()
        VGPhotoTranslation.register()
        VGTranslationMenu.register()
        VGTranslationQuickAction.register()
        VGMessageMenuCustomization.register()
        VGInputAndGestures.register()
        VGAutoQuote.register()
        VGOutgoingLanguageMenu.register()
        VGChatsHandlers.register()
        VGPinnedChats.register()
        VGLocalCreatorMode.register()

        VGMessagesMenu.register()
        // AstraGram: templates, keyword alerts, «mute all».
        VGMessageToolsSettings.declare()
        VGMessageTemplates.register()
        VGKeywordAlerts.register()
        VGToolsMenu.register()
        // ViboGram (Margelet format): text effects.
        VGTextEffects.register()
        // TGExtra: «Журнал профилей».
        VGProfileLog.register()
        VGMessagesMigrations.register()

        // Placeholders of dropped pushes the notification extension did not live to remove
        // (VGEmptyNotifications); one async query, nothing when there are none.
        VGLifecycleHooks.applicationDidBecomeActive.register({
            VGEmptyNotifications.removeDelivered()
        })
    }
}
