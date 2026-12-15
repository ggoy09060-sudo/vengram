import Foundation
import VGCore

// The studio's composed labels. The per-item names (filters, parameters, anchors…) are generated
// into VGMaskStudioNamesGenerated.swift.

extension VGMaskStudioNames {
    static func layerTitle(_ effect: VGMaskEffect) -> String {
        if effect.type == .filter, let id = effect.filterId, VGFilterCatalog.descriptor(id) != nil {
            return VGMaskStudioNames.filterTitle(id)
        }
        return VGMaskStudioNames.effectType(effect.type)
    }

    static func layerSubtitle(_ effect: VGMaskEffect) -> String {
        var parts: [String] = []
        if effect.type == .filter, let id = effect.filterId, let descriptor = VGFilterCatalog.descriptor(id) {
            parts.append(VGMaskStudioNames.category(descriptor.category))
            if descriptor.param("anchor") != nil, let anchor = effect.effectiveAnchor {
                parts.append(VGMaskStudioNames.anchor(anchor))
            }
        } else if let anchor = effect.anchor {
            parts.append(VGMaskStudioNames.anchor(anchor))
        }
        if !effect.isEnabled {
            parts.append(VGStrings.CameraMasks.Studio.layerOff)
        }
        return parts.joined(separator: " · ")
    }

    static func filterSubtitle(_ descriptor: VGFilterDescriptor) -> String {
        var text = VGStrings.CameraMasks.Studio.layerCost(units: "\(descriptor.cost)")
        if descriptor.isHeavy {
            text += " · " + VGStrings.CameraMasks.Studio.heavy
        }
        return text + VGMaskStudioNames.needsSuffix(descriptor.needs)
    }

    /// « · needs a face» and the like; empty when the layer needs nothing from Vision.
    static func needsSuffix(_ needs: VGVisionNeeds) -> String {
        if needs.contains(.segmentation) {
            return " · " + VGStrings.CameraMasks.Studio.needsSegmentation
        }
        if needs.contains(.landmarks) {
            return " · " + VGStrings.CameraMasks.Studio.needsLandmarks
        }
        if needs.contains(.face) {
            return " · " + VGStrings.CameraMasks.Studio.needsFace
        }
        return ""
    }

    static func violation(_ violation: VGMaskBudget.Violation) -> String {
        switch violation {
        case let .tooManyEffects(limit):
            return VGStrings.CameraMasks.Studio.Violation.tooManyEffects(count: limit)
        case .tooManyHeavy:
            return VGStrings.CameraMasks.Studio.Violation.tooManyHeavy
        case .tooManySegmentation:
            return VGStrings.CameraMasks.Studio.Violation.tooManySegmentation
        case .tooManyFaceWarps:
            return VGStrings.CameraMasks.Studio.Violation.tooManyFaceWarps
        case .tooManyAnimated:
            return VGStrings.CameraMasks.Studio.Violation.tooManyAnimated
        case .overBudget:
            return VGStrings.CameraMasks.Studio.Violation.overBudget
        }
    }
}
