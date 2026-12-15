import Foundation
import SwiftSignalKit
import VGCore

/// The part of VGCameraMasks other zones read: the anonymous mode (a mask and a voice in one tap).
/// The voice changer (W3-1) asks `VGAnonymousMode.voicePreset(for:)` and, while it answers, uses
/// that preset instead of the user's own; it registers its presets for the menu in
/// `VGAnonymousMode.voicePresets`. Owner: W3-2.
public enum VGCameraMasksShared {
    /// Called from `VGFeaturesShared.registerForApp()` and `.registerForExtension()`.
    public static func register() {
        VGAnonymousMode.declare()
    }
}

/// A voice preset the anonymous mode can use (registered by the voice changer).
public struct VGAnonymousVoicePreset {
    public let id: String
    public let title: () -> String

    public init(id: String, title: @escaping () -> String) {
        self.id = id
        self.title = title
    }
}

/// «Анонимный режим»: a temporary override over the user's own choices, per account. While it is on,
/// round videos and calls of that account use the anonymous mask, and the voice changer uses the
/// anonymous preset. Nothing is snapshotted or restored: turning it off simply removes the override,
/// so it can never restore a preset of another account. Picking a mask by hand turns it off for that
/// account (the manual choice wins), so the two never disagree.
public enum VGAnonymousMode {
    public static let isActive = VGAccountSetting<Bool>("cameraMasks.anonymous.active", default: false)
    /// `VGMaskSelection` storage ("builtin:<id>", "catalog:<id>", "user:<id>").
    public static let mask = VGSetting<String>("cameraMasks.anonymous.mask", default: "builtin:pixelate")
    /// Id of a preset from `voicePresets`.
    public static let voice = VGSetting<String>("cameraMasks.anonymous.voice", default: "robot")

    /// The voice changer's presets for the menu. Empty: the voice row is hidden.
    public static let voicePresets = VGHookPoint<() -> [VGAnonymousVoicePreset]>("cameraMasks.anonymousVoicePresets")

    static func declare() {
        let _ = VGAnonymousMode.isActive
        let _ = VGAnonymousMode.mask
        let _ = VGAnonymousMode.voice
    }

    /// The preset the voice changer must use for this account now, or nil (the user's own settings).
    public static func voicePreset(for account: VGAccountID) -> String? {
        guard VGAnonymousMode.isActive.value(for: account) else {
            return nil
        }
        let value = VGAnonymousMode.voice.value
        return value.isEmpty ? nil : value
    }

    /// The anonymous mask storage for this account now, or nil.
    public static func maskOverride(for account: VGAccountID) -> String? {
        guard VGAnonymousMode.isActive.value(for: account) else {
            return nil
        }
        return VGAnonymousMode.mask.value
    }

    public static func allVoicePresets() -> [VGAnonymousVoicePreset] {
        var result: [VGAnonymousVoicePreset] = []
        for handler in VGAnonymousMode.voicePresets.handlers {
            result.append(contentsOf: handler())
        }
        return result
    }
}
