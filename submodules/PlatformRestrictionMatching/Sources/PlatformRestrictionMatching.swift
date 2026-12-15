import Foundation
import TelegramCore

public extension EngineRawMessage {
    func isRestricted(platform: String, contentSettings: ContentSettings) -> Bool {
        return self.restrictionReason(platform: platform, contentSettings: contentSettings) != nil
    }
    
    func restrictionReason(platform: String, contentSettings: ContentSettings) -> String? {
        // VENGRAM: features may ignore message restrictions (VGRestrictionHooks.messageRestriction)
        if !VGRestrictionHooks.messageRestrictionApplies(self) { return nil }
        if let attribute = self.restrictedContentAttribute {
            if let value = attribute.platformText(platform: platform, contentSettings: contentSettings) {
                return value
            }
        }
        return nil
    }
}

public extension RestrictedContentMessageAttribute {
    func platformText(platform: String, contentSettings: ContentSettings) -> String? {
        // VENGRAM: features may ignore message restrictions for every reader of the text — bubble, copy, previews (VGRestrictionHooks.messageRestriction)
        if !VGRestrictionHooks.messageRestrictionApplies(nil) { return nil }
        for rule in self.rules {
            if rule.reason == "sensitive" {
                continue
            }
            if rule.appliesTo(platform: platform, contentSettings: contentSettings) {
                if !contentSettings.ignoreContentRestrictionReasons.contains(rule.reason) {
                    return vgExtrasRestrictionText(rule.text, reason: rule.reason, platform: rule.platform) // VENGRAM: «Код ограничения» (VGExtrasCoreHooks.restrictionText)
                }
            }
        }
        return nil
    }
}
