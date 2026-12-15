import Foundation
import VGCore

/// The masks that ship with the app. They are ordinary manifests rendered by the same engine as
/// catalog and own masks (one code path), and they never touch the disk or the network.
enum VGBuiltInMasks {
    static let ids: [String] = [
        "autoBlur", "pixelate", "heavyFaceBlur", "backgroundBlur",
        "colorNoir", "sepiaVintage", "chrome", "fade", "warmTone", "coldTone",
        "emojiFire", "emojiSkull", "emojiGhost", "emojiAlien", "emojiClown", "emojiRobot", "emojiCool"
    ]

    static func manifest(id: String) -> VGMaskManifest? {
        let effects: [VGMaskEffect]
        switch id {
        case "autoBlur":
            effects = [VGMaskEffect.filter("blur.gaussianFace", params: ["radius": .number(28.0)])]
        case "heavyFaceBlur":
            effects = [VGMaskEffect.filter("blur.gaussianFace", params: ["radius": .number(45.0)])]
        case "pixelate":
            effects = [VGMaskEffect.filter("blur.pixelFace", params: ["scale": .number(24.0)])]
        case "backgroundBlur":
            effects = [VGMaskEffect.filter("blur.background", params: ["radius": .number(18.0)])]
        case "colorNoir":
            effects = [VGMaskEffect(type: .colorFilter, preset: .noir)]
        case "sepiaVintage":
            effects = [VGMaskEffect(type: .colorFilter, preset: .sepia)]
        case "chrome":
            effects = [VGMaskEffect(type: .colorFilter, preset: .chrome)]
        case "fade":
            effects = [VGMaskEffect(type: .colorFilter, preset: .fade)]
        case "warmTone":
            effects = [VGMaskEffect(type: .colorFilter, preset: .warm)]
        case "coldTone":
            effects = [VGMaskEffect(type: .colorFilter, preset: .cold)]
        default:
            guard let emoji = VGBuiltInMasks.emoji(id: id) else {
                return nil
            }
            effects = [VGMaskEffect(type: .emojiHead, emoji: emoji)]
        }
        return VGMaskManifest(id: id, name: [:], effects: effects)
    }

    /// Glyph of the mask's chip.
    static func glyph(id: String) -> String {
        if let emoji = VGBuiltInMasks.emoji(id: id) {
            return emoji
        }
        switch id {
        case "autoBlur", "heavyFaceBlur":
            return "🌫"
        case "pixelate":
            return "🟪"
        case "backgroundBlur":
            return "🧍"
        case "colorNoir":
            return "⚫️"
        case "sepiaVintage":
            return "🟤"
        case "chrome":
            return "💿"
        case "fade":
            return "🌁"
        case "warmTone":
            return "🌅"
        case "coldTone":
            return "🧊"
        default:
            return "🎭"
        }
    }

    private static func emoji(id: String) -> String? {
        switch id {
        case "emojiFire":
            return "🔥"
        case "emojiSkull":
            return "💀"
        case "emojiGhost":
            return "👻"
        case "emojiAlien":
            return "👽"
        case "emojiClown":
            return "🤡"
        case "emojiRobot":
            return "🤖"
        case "emojiCool":
            return "😎"
        default:
            return nil
        }
    }

    static func title(id: String) -> String {
        switch id {
        case "autoBlur":
            return VGStrings.CameraMasks.BuiltIn.autoBlur
        case "heavyFaceBlur":
            return VGStrings.CameraMasks.BuiltIn.heavyFaceBlur
        case "pixelate":
            return VGStrings.CameraMasks.BuiltIn.pixelate
        case "backgroundBlur":
            return VGStrings.CameraMasks.BuiltIn.backgroundBlur
        case "colorNoir":
            return VGStrings.CameraMasks.BuiltIn.colorNoir
        case "sepiaVintage":
            return VGStrings.CameraMasks.BuiltIn.sepiaVintage
        case "chrome":
            return VGStrings.CameraMasks.BuiltIn.chrome
        case "fade":
            return VGStrings.CameraMasks.BuiltIn.fade
        case "warmTone":
            return VGStrings.CameraMasks.BuiltIn.warmTone
        case "coldTone":
            return VGStrings.CameraMasks.BuiltIn.coldTone
        case "emojiFire":
            return VGStrings.CameraMasks.BuiltIn.emojiFire
        case "emojiSkull":
            return VGStrings.CameraMasks.BuiltIn.emojiSkull
        case "emojiGhost":
            return VGStrings.CameraMasks.BuiltIn.emojiGhost
        case "emojiAlien":
            return VGStrings.CameraMasks.BuiltIn.emojiAlien
        case "emojiClown":
            return VGStrings.CameraMasks.BuiltIn.emojiClown
        case "emojiRobot":
            return VGStrings.CameraMasks.BuiltIn.emojiRobot
        case "emojiCool":
            return VGStrings.CameraMasks.BuiltIn.emojiCool
        default:
            return id
        }
    }
}
