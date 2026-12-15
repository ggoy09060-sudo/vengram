import Foundation
import UIKit
import Display
import AppBundle
import TelegramPresentationData

// Owner's decision (2026-10-21): line template glyphs, 24 pt in a 26 pt zone, no tiles, no glow,
// brightness 83 % on the mock-up scale. Every menu glyph is tinted by this one function.
public func vgMenuIconColor(theme: PresentationTheme) -> UIColor {
    if theme.overallDarkAppearance {
        return UIColor(rgb: 0xE3E3E8)
    } else {
        return UIColor(rgb: 0xB6B6BD)
    }
}

/// Name of the ghost glyph in this module's asset catalog (`Assets/VGSettingsUI.xcassets`).
let vgGhostGlyphName = "VGSettingsUI/Ghost"

/// The root header's ghost: the app icon's ghost cut out whole (body, eyes, dust) as a 64 pt
/// template, so it stays sharp at that size (the row glyph is a 24 pt raster).
private let vgHeaderGhostName = "VGSettingsUI/HeaderGhost"

/// Side of the root header's ghost.
let vgSettingsHeaderMarkSide: CGFloat = 64.0

private let vgMenuIconSize = CGSize(width: 24.0, height: 24.0)

/// Main-thread cache: menu screens are rebuilt on every settings change, and a fresh UIImage per
/// rebuild would make ItemList re-apply every icon (it compares images by identity).
private final class VGMenuIconCache {
    static let shared = VGMenuIconCache()

    private var images: [String: UIImage] = [:]
    // The tile is asked for by Telegram's Settings, which may build its rows off the main thread:
    // static lets are initialized once and thread-safely.
    private static let tile: UIImage? = vgRenderSettingsTile()

    func image(for icon: VGMenuIcon, color: UIColor) -> UIImage? {
        assert(Thread.isMainThread)
        let key = "\(icon)|\(color.vgHexKey)"
        if let image = self.images[key] {
            return image
        }
        guard let image = vgRenderMenuIcon(icon, color: color) else {
            return nil
        }
        self.images[key] = image
        return image
    }

    func settingsTile() -> UIImage? {
        return VGMenuIconCache.tile
    }

    func mark(color: UIColor) -> UIImage? {
        assert(Thread.isMainThread)
        let key = "headerMark|\(color.vgHexKey)"
        if let image = self.images[key] {
            return image
        }
        guard let image = vgRenderHeaderMark(color: color) else {
            return nil
        }
        self.images[key] = image
        return image
    }
}

private extension UIColor {
    var vgHexKey: String {
        var red: CGFloat = 0.0
        var green: CGFloat = 0.0
        var blue: CGFloat = 0.0
        var alpha: CGFloat = 0.0
        self.getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        return String(format: "%02x%02x%02x%02x", Int(red * 255.0), Int(green * 255.0), Int(blue * 255.0), Int(alpha * 255.0))
    }
}

/// Glyph for a menu row, 24 pt, tinted with `vgMenuIconColor(theme:)`.
public func vgMenuIcon(_ icon: VGMenuIcon, theme: PresentationTheme) -> UIImage? {
    return VGMenuIconCache.shared.image(for: icon, color: vgMenuIconColor(theme: theme))
}

/// Same glyph tinted with an arbitrary color (accent marks in previews).
func vgMenuIcon(_ icon: VGMenuIcon, color: UIColor) -> UIImage? {
    return VGMenuIconCache.shared.image(for: icon, color: color)
}

/// The «Vengram» row in Telegram's Settings: the standard 30 pt tile, like its neighbours.
public func vgSettingsTileIcon() -> UIImage? {
    return VGMenuIconCache.shared.settingsTile()
}

/// The mark in the root header: the plain ghost (owner, 2026-10-27: no tile, gradient or corners),
/// 64 pt, in the theme's primary text color so it reads on light and dark backgrounds.
func vgSettingsHeaderMark(theme: PresentationTheme) -> UIImage? {
    return VGMenuIconCache.shared.mark(color: theme.list.itemPrimaryTextColor)
}

private let vgBrandColors: [UIColor] = [UIColor(rgb: 0x5B5B66), UIColor(rgb: 0x1F1F24)]

private func vgRenderMenuIcon(_ icon: VGMenuIcon, color: UIColor) -> UIImage? {
    let tinted: UIImage?
    switch icon {
    case let .bundle(name):
        tinted = generateTintedImage(image: UIImage(bundleImageName: name), color: color)
    case let .system(name):
        let configuration = UIImage.SymbolConfiguration(pointSize: 18.0, weight: .regular)
        tinted = UIImage(systemName: name, withConfiguration: configuration)?.withTintColor(color, renderingMode: .alwaysOriginal)
    case .ghost:
        if let image = UIImage(bundleImageName: vgGhostGlyphName) {
            tinted = generateTintedImage(image: image, color: color)
        } else {
            tinted = vgVectorGhost(size: vgMenuIconSize, color: color)
        }
    }
    guard let tinted else {
        return nil
    }
    if tinted.size == vgMenuIconSize {
        return tinted
    }
    // Aspect-fit into the 24 pt canvas so every row's glyph sits on the same grid.
    let scale = min(vgMenuIconSize.width / max(1.0, tinted.size.width), vgMenuIconSize.height / max(1.0, tinted.size.height), 1.0)
    let fittedSize = CGSize(width: floor(tinted.size.width * scale), height: floor(tinted.size.height * scale))
    let renderer = UIGraphicsImageRenderer(size: vgMenuIconSize)
    return renderer.image { _ in
        tinted.draw(in: CGRect(origin: CGPoint(x: floor((vgMenuIconSize.width - fittedSize.width) / 2.0), y: floor((vgMenuIconSize.height - fittedSize.height) / 2.0)), size: fittedSize))
    }
}

/// Name of the «Vengram» row's tile in this module's asset catalog: the old Vengram's picture
/// (dark square, white ghost), drawn whole — not a glyph on a generated background.
private let vgSettingsTileName = "VGSettingsUI/SettingsTile"

private func vgRenderHeaderMark(color: UIColor) -> UIImage? {
    let side = vgSettingsHeaderMarkSide
    if let image = UIImage(bundleImageName: vgHeaderGhostName) {
        return generateTintedImage(image: image, color: color)
    }
    // The asset catalog is missing: the row glyph, scaled up (soft, but never a blank header).
    let glyph = UIImage(bundleImageName: vgGhostGlyphName).flatMap { generateTintedImage(image: $0, color: color) } ?? vgVectorGhost(size: CGSize(width: side, height: side), color: color)
    guard let glyph else {
        return nil
    }
    let renderer = UIGraphicsImageRenderer(size: CGSize(width: side, height: side))
    return renderer.image { _ in
        glyph.draw(in: CGRect(x: 0.0, y: 0.0, width: side, height: side))
    }
}

private func vgRenderSettingsTile() -> UIImage? {
    // As the old Vengram drew it (owner, 2026-10-27): the full picture through Telegram's own tile
    // renderer for app icons in Settings (30 pt, corner radius 8, the same gloss as its neighbours).
    if let image = UIImage(bundleImageName: vgSettingsTileName) {
        return renderAttachAppIcon(iconImage: image)
    }
    return vgRenderBrandMark(size: 30.0, cornerRadius: 8.0, glyphSize: 19.0)
}

private func vgRenderBrandMark(size: CGFloat, cornerRadius: CGFloat, glyphSize: CGFloat) -> UIImage? {
    let glyph = UIImage(bundleImageName: vgGhostGlyphName).flatMap { generateTintedImage(image: $0, color: .white) } ?? vgVectorGhost(size: CGSize(width: glyphSize, height: glyphSize), color: .white)
    let canvas = CGSize(width: size, height: size)
    let renderer = UIGraphicsImageRenderer(size: canvas)
    return renderer.image { rendererContext in
        let context = rendererContext.cgContext
        let bounds = CGRect(origin: CGPoint(), size: canvas)
        context.addPath(UIBezierPath(roundedRect: bounds, cornerRadius: cornerRadius).cgPath)
        context.clip()

        let colors = vgBrandColors.map(\.cgColor) as CFArray
        var locations: [CGFloat] = [0.0, 1.0]
        if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: &locations) {
            context.drawLinearGradient(gradient, start: CGPoint(x: 0.0, y: 0.0), end: CGPoint(x: size, y: size), options: [])
        }
        if let glyph {
            let glyphRect = CGRect(x: floor((size - glyphSize) / 2.0), y: floor((size - glyphSize) / 2.0), width: glyphSize, height: glyphSize)
            glyph.draw(in: glyphRect)
        }
    }
}

/// Fallback when the asset catalog of this module is not linked into the app yet: a simple ghost
/// (round head, wavy hem, two eyes) so the entry row is never blank.
private func vgVectorGhost(size: CGSize, color: UIColor) -> UIImage? {
    let renderer = UIGraphicsImageRenderer(size: size)
    return renderer.image { rendererContext in
        let context = rendererContext.cgContext
        let width = size.width * 0.72
        let height = size.height * 0.84
        let originX = (size.width - width) / 2.0
        let originY = (size.height - height) / 2.0
        let radius = width / 2.0

        let body = UIBezierPath()
        body.move(to: CGPoint(x: originX, y: originY + radius))
        body.addArc(withCenter: CGPoint(x: originX + radius, y: originY + radius), radius: radius, startAngle: CGFloat.pi, endAngle: 0.0, clockwise: true)
        body.addLine(to: CGPoint(x: originX + width, y: originY + height))
        let waves = 3
        let waveWidth = width / CGFloat(waves)
        for i in 0 ..< waves {
            let startX = originX + width - CGFloat(i) * waveWidth
            let endX = startX - waveWidth
            body.addQuadCurve(to: CGPoint(x: endX, y: originY + height), controlPoint: CGPoint(x: (startX + endX) / 2.0, y: originY + height - waveWidth * 0.7))
        }
        body.close()

        let eyeRadius = width * 0.1
        let eyeY = originY + radius * 0.95
        body.append(UIBezierPath(ovalIn: CGRect(x: originX + width * 0.32 - eyeRadius, y: eyeY - eyeRadius, width: eyeRadius * 2.0, height: eyeRadius * 2.4)))
        body.append(UIBezierPath(ovalIn: CGRect(x: originX + width * 0.68 - eyeRadius, y: eyeY - eyeRadius, width: eyeRadius * 2.0, height: eyeRadius * 2.4)))
        body.usesEvenOddFillRule = true

        context.setFillColor(color.cgColor)
        context.addPath(body.cgPath)
        context.fillPath(using: .evenOdd)
    }
}
