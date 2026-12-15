import Foundation
import UIKit
import Display
import TelegramCore
import AccountContext
import PromptUI
import PresentationDataUtils
import VGCore
import VGSettingsUI
import VGCameraPipeline
import VGFeaturesShared

/// Menu rows of the zone: «Медиа и звонки › Кружки и камера» (masks, round video settings, gallery,
/// photo watermark), the «Маски и камера» section of «Звонки», «Приватность › Анонимный режим».
/// Every row is a binding to a registry setting: writing it rebuilds the screen, nothing else.
enum VGCameraMasksMenu {
    static let tab = VGMenuTabID.mediaCameraVideoMessages

    static let sectionQuality = VGMenuSectionID("media.cameraVideoMessages.quality")
    static let sectionCamera = VGMenuSectionID("media.cameraVideoMessages.camera")
    static let sectionRecording = VGMenuSectionID("media.cameraVideoMessages.recording")
    static let sectionSound = VGMenuSectionID("media.cameraVideoMessages.sound")
    static let sectionWatermark = VGMenuSectionID("media.cameraVideoMessages.watermark")
    static let sectionGallery = VGMenuSectionID("media.cameraVideoMessages.gallery")
    static let sectionPhotoWatermark = VGMenuSectionID("media.cameraVideoMessages.photoWatermark")
    static let sectionReset = VGMenuSectionID("media.cameraVideoMessages.reset")
    static let sectionCalls = VGMenuSectionID("media.calls.cameraMasks")

    static let masksTab = VGMenuTabID("cameraMasks.masks")
    static let studioTab = VGMenuTabID("cameraMasks.studio")
    static let virtualCameraTab = VGMenuTabID("cameraMasks.virtualCamera")

    static func register() {
        VGCameraMasksMenu.registerSections()
        VGCameraMasksMenu.registerPreview()
        VGCameraMasksMenu.registerMasks()
        VGCameraMasksMenu.registerQuality()
        VGCameraMasksMenu.registerCamera()
        VGCameraMasksMenu.registerRecording()
        VGCameraMasksMenu.registerSound()
        VGCameraMasksMenu.registerWatermark()
        VGCameraMasksMenu.registerGallery()
        VGCameraMasksMenu.registerPhotoWatermark()
        VGCameraMasksMenu.registerReset()
        VGCameraMasksMenu.registerCalls()
        VGCameraMasksMenu.registerAnonymousMode()
    }

    private static func registerSections() {
        let screen = VGMenuScreenID.tab(VGCameraMasksMenu.tab)
        VGMenuRegistry.register(section: VGMenuSectionDescriptor(id: VGCameraMasksMenu.sectionQuality, screen: screen, order: 300, header: { VGStrings.CameraMasks.Round.Section.quality }, footer: { _ in VGStrings.CameraMasks.Round.qualityFooter }))
        VGMenuRegistry.register(section: VGMenuSectionDescriptor(id: VGCameraMasksMenu.sectionCamera, screen: screen, order: 400, header: { VGStrings.CameraMasks.Round.Section.camera }, footer: { _ in VGStrings.CameraMasks.Round.cameraFooter }))
        VGMenuRegistry.register(section: VGMenuSectionDescriptor(id: VGCameraMasksMenu.sectionRecording, screen: screen, order: 500, header: { VGStrings.CameraMasks.Round.Section.recording }))
        VGMenuRegistry.register(section: VGMenuSectionDescriptor(id: VGCameraMasksMenu.sectionSound, screen: screen, order: 600, header: { VGStrings.CameraMasks.Round.Section.sound }, footer: { _ in VGStrings.CameraMasks.Round.soundFooter }))
        VGMenuRegistry.register(section: VGMenuSectionDescriptor(id: VGCameraMasksMenu.sectionWatermark, screen: screen, order: 700, header: { VGStrings.CameraMasks.Round.Section.watermark }, footer: { _ in VGStrings.CameraMasks.Round.watermarkFooter }))
        VGMenuRegistry.register(section: VGMenuSectionDescriptor(id: VGCameraMasksMenu.sectionGallery, screen: screen, order: 800, header: { VGStrings.CameraMasks.Round.Section.gallery }, footer: { _ in VGStrings.CameraMasks.Round.galleryFooter }))
        VGMenuRegistry.register(section: VGMenuSectionDescriptor(id: VGCameraMasksMenu.sectionPhotoWatermark, screen: screen, order: 900, header: { VGStrings.CameraMasks.Photo.section }, footer: { _ in VGStrings.CameraMasks.Photo.footer }))
        VGMenuRegistry.register(section: VGMenuSectionDescriptor(id: VGCameraMasksMenu.sectionReset, screen: screen, order: 1000))
        VGMenuRegistry.register(section: VGMenuSectionDescriptor(id: VGCameraMasksMenu.sectionCalls, screen: .tab(.mediaCalls), order: 800, header: { VGStrings.CameraMasks.Calls.section }, footer: { _ in VGStrings.CameraMasks.Calls.footer }))
    }

    private static func registerPreview() {
        VGMenuRegistry.register(VGMenuRow(
            id: "cameraMasks.roundVideo.preview",
            section: .preview(of: VGCameraMasksMenu.tab),
            order: 100,
            title: { "" },
            kind: .preview(.custom(height: 236.0, make: { _ in
                return VGRoundVideoPreviewView(frame: .zero)
            }))
        ))
    }

    // MARK: Masks

    private static func registerMasks() {
        VGMenuRegistry.register(VGMenuRow(
            id: "cameraMasks.masks.enabled",
            section: .main(of: VGCameraMasksMenu.tab),
            order: 100,
            title: { VGStrings.CameraMasks.Masks.enabled },
            subtitle: { VGStrings.CameraMasks.Masks.enabledInfo },
            kind: .toggle(.global(VGMaskSettings.enabled)),
            searchKeywords: { [VGStrings.CameraMasks.Masks.keywords] }
        ))
        VGMenuRegistry.register(
            tab: VGMenuTabDescriptor(
                id: VGCameraMasksMenu.masksTab,
                parent: .tab(VGCameraMasksMenu.tab),
                title: { VGStrings.CameraMasks.Masks.title },
                makeScreen: { context in
                    return vgMakeMaskLibraryScreen(context: context.context, target: .current)
                },
                searchKeywords: { [VGStrings.CameraMasks.Masks.keywords] }
            ),
            linkIn: .main(of: VGCameraMasksMenu.tab),
            order: 200,
            subtitle: { VGStrings.CameraMasks.Masks.chooseInfo },
            icon: .system("theatermasks"),
            label: { context in
                return VGMaskEngine.title(VGMaskSelection(storage: VGMaskSettings.selection.value))
            }
        )
        VGMenuRegistry.register(
            tab: VGMenuTabDescriptor(
                id: VGCameraMasksMenu.studioTab,
                parent: .tab(VGCameraMasksMenu.tab),
                title: { VGStrings.CameraMasks.Studio.title },
                makeScreen: { context in
                    return vgMakeMaskStudioHome(context: context.context)
                },
                searchKeywords: { [VGStrings.CameraMasks.Studio.keywords] }
            ),
            linkIn: .main(of: VGCameraMasksMenu.tab),
            order: 300,
            subtitle: { VGStrings.CameraMasks.Studio.info },
            icon: .system("paintbrush"),
            label: { _ in
                let count = VGMaskStore.shared.currentEntries.count
                return count > 0 ? "\(count)" : nil
            }
        )
    }

    // MARK: Quality

    private static func registerQuality() {
        let section = VGCameraMasksMenu.sectionQuality
        VGMenuRegistry.register(VGMenuRow(
            id: "cameraMasks.roundVideo.resolution",
            section: section,
            order: 100,
            title: { VGStrings.CameraMasks.Round.resolution },
            kind: .choice(.global(VGRoundVideoSettings.resolution), options: [
                VGMenuChoiceOption(value: "standard", title: { VGStrings.CameraMasks.Round.asTelegram }),
                VGMenuChoiceOption(value: "400", title: { VGStrings.CameraMasks.Round.side(side: "400") }),
                VGMenuChoiceOption(value: "512", title: { VGStrings.CameraMasks.Round.side(side: "512") }),
                VGMenuChoiceOption(value: "640", title: { VGStrings.CameraMasks.Round.side(side: "640") })
            ]),
            searchKeywords: { [VGStrings.CameraMasks.Round.qualityKeywords] }
        ))
        VGMenuRegistry.register(VGMenuRow(
            id: "cameraMasks.roundVideo.bitrate",
            section: section,
            order: 200,
            title: { VGStrings.CameraMasks.Round.bitrate },
            kind: .slider(.global(VGRoundVideoSettings.bitrate), range: 0.0 ... 4000.0, step: 500.0, format: { value in
                if value < 500.0 {
                    return VGStrings.CameraMasks.Round.asTelegram
                }
                // What is really recorded: above Telegram's size limit the bitrate is lowered
                // (VGRoundVideoConfig.recording), so the slider says so instead of the chosen value.
                if let maximum = VGRoundVideoServerLimits.maximumVideoKbps(audioKbps: VGRoundVideoServerLimits.audioKbps), Double(maximum) < min(4000.0, value) {
                    return VGStrings.CameraMasks.Round.bitrateLimited(value: String(format: "%.1f", Double(maximum) / 1000.0))
                }
                return VGStrings.CameraMasks.Round.bitrateValue(value: String(format: "%.1f", value / 1000.0))
            })
        ))
        VGMenuRegistry.register(VGMenuRow(
            id: "cameraMasks.roundVideo.codec",
            section: section,
            order: 300,
            title: { VGStrings.CameraMasks.Round.codec },
            kind: .choice(.global(VGRoundVideoSettings.codec), options: [
                VGMenuChoiceOption(value: VGRoundVideoCodec.h264.rawValue, title: { VGStrings.CameraMasks.Round.codecH264 }),
                VGMenuChoiceOption(value: VGRoundVideoCodec.hevc.rawValue, title: { VGStrings.CameraMasks.Round.codecHevc })
            ])
        ))
        VGMenuRegistry.register(VGMenuRow(
            id: "cameraMasks.roundVideo.frameRate",
            section: section,
            order: 400,
            title: { VGStrings.CameraMasks.Round.frameRate },
            subtitle: { VGStrings.CameraMasks.Round.frameRateInfo },
            kind: .choice(.global(VGRoundVideoSettings.frameRate), options: [
                VGMenuChoiceOption(value: "30", title: { VGStrings.CameraMasks.Round.fps(fps: "30") }),
                VGMenuChoiceOption(value: "60", title: { VGStrings.CameraMasks.Round.fps(fps: "60") })
            ])
        ))
        VGMenuRegistry.register(VGMenuRow(
            id: "cameraMasks.roundVideo.stabilization",
            section: section,
            order: 500,
            title: { VGStrings.CameraMasks.Round.stabilization },
            kind: .choice(.global(VGRoundVideoSettings.stabilization), options: [
                VGMenuChoiceOption(value: VGRoundVideoStabilization.standard.rawValue, title: { VGStrings.CameraMasks.Round.stabilizationStandard }),
                VGMenuChoiceOption(value: VGRoundVideoStabilization.off.rawValue, title: { VGStrings.CameraMasks.Round.stabilizationOff }),
                VGMenuChoiceOption(value: VGRoundVideoStabilization.cinematic.rawValue, title: { VGStrings.CameraMasks.Round.stabilizationCinematic })
            ])
        ))
    }

    // MARK: Camera

    private static func registerCamera() {
        let section = VGCameraMasksMenu.sectionCamera
        VGMenuRegistry.register(VGMenuRow(
            id: "cameraMasks.roundVideo.rearCamera",
            section: section,
            order: 100,
            title: { VGStrings.CameraMasks.Round.rearCamera },
            subtitle: { VGStrings.CameraMasks.Round.rearCameraInfo },
            kind: .toggle(.global(VGRoundVideoSettings.startWithRearCamera))
        ))
        VGMenuRegistry.register(VGMenuRow(
            id: "cameraMasks.roundVideo.startZoom",
            section: section,
            order: 200,
            title: { VGStrings.CameraMasks.Round.startZoom },
            kind: .choice(.global(VGRoundVideoSettings.startZoom), options: [
                VGMenuChoiceOption(value: VGRoundVideoStartZoom.one.rawValue, title: { VGStrings.CameraMasks.Round.zoomOne }),
                VGMenuChoiceOption(value: VGRoundVideoStartZoom.two.rawValue, title: { VGStrings.CameraMasks.Round.zoomTwo }),
                VGMenuChoiceOption(value: VGRoundVideoStartZoom.last.rawValue, title: { VGStrings.CameraMasks.Round.zoomLast })
            ])
        ))
        VGMenuRegistry.register(VGMenuRow(
            id: "cameraMasks.roundVideo.rememberZoom",
            section: section,
            order: 300,
            title: { VGStrings.CameraMasks.Round.rememberZoom },
            subtitle: { VGStrings.CameraMasks.Round.rememberZoomInfo },
            kind: .toggle(.global(VGRoundVideoSettings.rememberZoom))
        ))
        VGMenuRegistry.register(VGMenuRow(
            id: "cameraMasks.roundVideo.zoomSlider",
            section: section,
            order: 400,
            title: { VGStrings.CameraMasks.Round.zoomSlider },
            subtitle: { VGStrings.CameraMasks.Round.zoomSliderInfo },
            kind: .toggle(.global(VGRoundVideoSettings.zoomSlider))
        ))
        VGMenuRegistry.register(VGMenuRow(
            id: "cameraMasks.roundVideo.rearHalfZoom",
            section: section,
            order: 450,
            title: { VGStrings.CameraMasks.Round.rearHalfZoom },
            subtitle: { VGStrings.CameraMasks.Round.rearHalfZoomInfo },
            kind: .toggle(.global(VGRoundVideoSettings.rearHalfZoom)),
            isVisible: { _ in VGRoundVideoConfig.hasUltraWideCamera }
        ))
        VGMenuRegistry.register(VGMenuRow(
            id: "cameraMasks.roundVideo.flipAnimation",
            section: section,
            order: 500,
            title: { VGStrings.CameraMasks.Round.flipAnimation },
            subtitle: { VGStrings.CameraMasks.Round.flipAnimationInfo },
            kind: .toggle(.global(VGRoundVideoSettings.flipAnimation))
        ))
    }

    // MARK: Recording

    private static func registerRecording() {
        let section = VGCameraMasksMenu.sectionRecording
        VGMenuRegistry.register(VGMenuRow(id: "cameraMasks.roundVideo.countdown", section: section, order: 100, title: { VGStrings.CameraMasks.Round.countdown }, subtitle: { VGStrings.CameraMasks.Round.countdownInfo }, kind: .toggle(.global(VGRoundVideoSettings.countdown))))
        VGMenuRegistry.register(VGMenuRow(id: "cameraMasks.roundVideo.viewOnce", section: section, order: 200, title: { VGStrings.CameraMasks.Round.viewOnce }, subtitle: { VGStrings.CameraMasks.Round.viewOnceInfo }, kind: .toggle(.global(VGRoundVideoSettings.viewOnceByDefault))))
        VGMenuRegistry.register(VGMenuRow(id: "cameraMasks.roundVideo.sendAsVideo", section: section, order: 300, title: { VGStrings.CameraMasks.Round.sendAsVideo }, subtitle: { VGStrings.CameraMasks.Round.sendAsVideoInfo }, kind: .toggle(.global(VGRoundVideoSettings.sendAsRegularVideo))))
        VGMenuRegistry.register(VGMenuRow(id: "cameraMasks.roundVideo.saveToGallery", section: section, order: 400, title: { VGStrings.CameraMasks.Round.saveToGallery }, subtitle: { VGStrings.CameraMasks.Round.saveToGalleryInfo }, kind: .toggle(.global(VGRoundVideoSettings.saveCopyToGallery))))
    }

    // MARK: Sound

    private static func registerSound() {
        let section = VGCameraMasksMenu.sectionSound
        VGMenuRegistry.register(VGMenuRow(
            id: "cameraMasks.roundVideo.microphone",
            section: section,
            order: 100,
            title: { VGStrings.CameraMasks.Round.microphone },
            kind: .choice(.global(VGRoundVideoSettings.microphoneMode), options: [
                VGMenuChoiceOption(value: VGRoundVideoMicrophoneMode.standard.rawValue, title: { VGStrings.CameraMasks.Round.asTelegram }),
                VGMenuChoiceOption(value: VGRoundVideoMicrophoneMode.videoRecording.rawValue, title: { VGStrings.CameraMasks.Round.microphoneVideo }),
                VGMenuChoiceOption(value: VGRoundVideoMicrophoneMode.voiceChat.rawValue, title: { VGStrings.CameraMasks.Round.microphoneVoice })
            ])
        ))
        VGMenuRegistry.register(VGMenuRow(id: "cameraMasks.roundVideo.normalize", section: section, order: 200, title: { VGStrings.CameraMasks.Round.normalize }, subtitle: { VGStrings.CameraMasks.Round.normalizeInfo }, kind: .toggle(.global(VGRoundVideoSettings.normalizeAudio))))
        VGMenuRegistry.register(VGMenuRow(id: "cameraMasks.roundVideo.mute", section: section, order: 300, title: { VGStrings.CameraMasks.Round.mute }, subtitle: { VGStrings.CameraMasks.Round.muteInfo }, kind: .toggle(.global(VGRoundVideoSettings.muteAudio))))
    }

    // MARK: Watermark (round)

    static func fontOptions() -> [VGMenuChoiceOption] {
        return [
            VGMenuChoiceOption(value: VGWatermarkFont.regular.rawValue, title: { VGStrings.CameraMasks.Watermark.fontRegular }),
            VGMenuChoiceOption(value: VGWatermarkFont.bold.rawValue, title: { VGStrings.CameraMasks.Watermark.fontBold }),
            VGMenuChoiceOption(value: VGWatermarkFont.mono.rawValue, title: { VGStrings.CameraMasks.Watermark.fontMono }),
            VGMenuChoiceOption(value: VGWatermarkFont.italic.rawValue, title: { VGStrings.CameraMasks.Watermark.fontItalic })
        ]
    }

    static func colorOptions() -> [VGMenuChoiceOption] {
        return [
            VGMenuChoiceOption(value: VGWatermarkColor.white.rawValue, title: { VGStrings.CameraMasks.Watermark.colorWhite }),
            VGMenuChoiceOption(value: VGWatermarkColor.black.rawValue, title: { VGStrings.CameraMasks.Watermark.colorBlack }),
            VGMenuChoiceOption(value: VGWatermarkColor.red.rawValue, title: { VGStrings.CameraMasks.Watermark.colorRed }),
            VGMenuChoiceOption(value: VGWatermarkColor.yellow.rawValue, title: { VGStrings.CameraMasks.Watermark.colorYellow })
        ]
    }

    /// A row that edits a text setting in a prompt.
    static func textRow(id: String, section: VGMenuSectionID, order: Int, title: @escaping () -> String, prompt: @escaping () -> String, setting: VGSetting<String>, limit: Int, isVisible: ((VGMenuContext) -> Bool)?) -> VGMenuRow {
        return VGMenuRow(
            id: id,
            section: section,
            order: order,
            title: title,
            kind: .action({ context in
                context.present(promptController(context: context.context, text: prompt(), value: setting.value, placeholder: VGStrings.CameraMasks.Watermark.placeholder, characterLimit: limit, apply: { value in
                    if let value {
                        setting.set(value.trimmingCharacters(in: .whitespacesAndNewlines))
                    }
                }))
            }),
            isVisible: isVisible,
            label: { _ in
                let value = setting.value
                return value.isEmpty ? VGStrings.CameraMasks.Watermark.noText : value
            }
        )
    }

    private static func registerWatermark() {
        let section = VGCameraMasksMenu.sectionWatermark
        let isOn: (VGMenuContext) -> Bool = { _ in
            return VGRoundVideoSettings.watermark.value
        }
        VGMenuRegistry.register(VGMenuRow(id: "cameraMasks.roundVideo.watermark", section: section, order: 100, title: { VGStrings.CameraMasks.Round.watermark }, kind: .toggle(.global(VGRoundVideoSettings.watermark)), searchKeywords: { [VGStrings.CameraMasks.Watermark.keywords] }))
        VGMenuRegistry.register(VGCameraMasksMenu.textRow(id: "cameraMasks.roundVideo.watermarkText", section: section, order: 200, title: { VGStrings.CameraMasks.Watermark.text }, prompt: { VGStrings.CameraMasks.Watermark.textPrompt }, setting: VGRoundVideoSettings.watermarkText, limit: 48, isVisible: isOn))
        VGMenuRegistry.register(VGMenuRow(
            id: "cameraMasks.roundVideo.watermarkPosition",
            section: section,
            order: 300,
            title: { VGStrings.CameraMasks.Watermark.position },
            kind: .choice(.global(VGRoundVideoSettings.watermarkPosition), options: [
                VGMenuChoiceOption(value: VGRoundWatermarkPosition.bottom.rawValue, title: { VGStrings.CameraMasks.Watermark.positionBottom }),
                VGMenuChoiceOption(value: VGRoundWatermarkPosition.top.rawValue, title: { VGStrings.CameraMasks.Watermark.positionTop }),
                VGMenuChoiceOption(value: VGRoundWatermarkPosition.center.rawValue, title: { VGStrings.CameraMasks.Watermark.positionCenter })
            ]),
            isVisible: isOn
        ))
        VGMenuRegistry.register(VGMenuRow(id: "cameraMasks.roundVideo.watermarkFont", section: section, order: 400, title: { VGStrings.CameraMasks.Watermark.font }, kind: .choice(.global(VGRoundVideoSettings.watermarkFont), options: VGCameraMasksMenu.fontOptions()), isVisible: isOn))
        VGMenuRegistry.register(VGMenuRow(id: "cameraMasks.roundVideo.watermarkSize", section: section, order: 500, title: { VGStrings.CameraMasks.Watermark.size }, kind: .slider(.global(VGRoundVideoSettings.watermarkSize), range: 2.0 ... 12.0, step: 1.0, format: { value in VGStrings.CameraMasks.Watermark.percent(value: "\(Int(value))") }), isVisible: isOn))
        VGMenuRegistry.register(VGMenuRow(id: "cameraMasks.roundVideo.watermarkOpacity", section: section, order: 600, title: { VGStrings.CameraMasks.Watermark.opacity }, kind: .slider(.global(VGRoundVideoSettings.watermarkOpacity), range: 10.0 ... 100.0, step: 5.0, format: { value in VGStrings.CameraMasks.Watermark.percent(value: "\(Int(value))") }), isVisible: isOn))
        VGMenuRegistry.register(VGMenuRow(id: "cameraMasks.roundVideo.watermarkColor", section: section, order: 700, title: { VGStrings.CameraMasks.Watermark.color }, kind: .choice(.global(VGRoundVideoSettings.watermarkColor), options: VGCameraMasksMenu.colorOptions()), isVisible: isOn))
    }

    // MARK: Gallery (video → round, SG-F5)

    private static func registerGallery() {
        let section = VGCameraMasksMenu.sectionGallery
        VGMenuRegistry.register(VGMenuRow(id: "cameraMasks.roundVideo.galleryAsRound", section: section, order: 100, title: { VGStrings.CameraMasks.Round.galleryAsRound }, subtitle: { VGStrings.CameraMasks.Round.galleryAsRoundInfo }, kind: .toggle(.global(VGRoundVideoSettings.galleryVideosAsRound))))
        VGMenuRegistry.register(VGMenuRow(id: "cameraMasks.roundVideo.galleryMenuItem", section: section, order: 150, title: { VGStrings.CameraMasks.Round.galleryMenuItem }, subtitle: { VGStrings.CameraMasks.Round.galleryMenuItemInfo }, kind: .toggle(.global(VGRoundVideoSettings.galleryMenuItem)), isVisible: { _ in !VGRoundVideoSettings.galleryVideosAsRound.value }))
        VGMenuRegistry.register(VGMenuRow(id: "cameraMasks.gallery.hideCamera", section: section, order: 200, title: { VGStrings.CameraMasks.Gallery.hideCamera }, subtitle: { VGStrings.CameraMasks.Gallery.hideCameraInfo }, kind: .toggle(.global(VGGalleryCameraSettings.hideCamera))))
        VGMenuRegistry.register(VGMenuRow(id: "cameraMasks.gallery.noLivePreview", section: section, order: 300, title: { VGStrings.CameraMasks.Gallery.noLivePreview }, subtitle: { VGStrings.CameraMasks.Gallery.noLivePreviewInfo }, kind: .toggle(.global(VGGalleryCameraSettings.noLivePreview)), isVisible: { _ in !VGGalleryCameraSettings.hideCamera.value }))
    }

    // MARK: Photo watermark

    private static func registerPhotoWatermark() {
        let section = VGCameraMasksMenu.sectionPhotoWatermark
        let isOn: (VGMenuContext) -> Bool = { _ in
            return VGPhotoWatermarkSettings.enabled.value
        }
        VGMenuRegistry.register(VGMenuRow(id: "cameraMasks.photoWatermark.preview", section: section, order: 50, title: { "" }, kind: .preview(.custom(height: 190.0, make: { _ in VGPhotoWatermarkPreviewView(frame: .zero) }))))
        VGMenuRegistry.register(VGMenuRow(id: "cameraMasks.photoWatermark.enabled", section: section, order: 100, title: { VGStrings.CameraMasks.Photo.enabled }, subtitle: { VGStrings.CameraMasks.Photo.enabledInfo }, kind: .toggle(.global(VGPhotoWatermarkSettings.enabled)), searchKeywords: { [VGStrings.CameraMasks.Watermark.keywords] }))
        VGMenuRegistry.register(VGCameraMasksMenu.textRow(id: "cameraMasks.photoWatermark.text", section: section, order: 200, title: { VGStrings.CameraMasks.Watermark.text }, prompt: { VGStrings.CameraMasks.Watermark.textPrompt }, setting: VGPhotoWatermarkSettings.text, limit: 40, isVisible: isOn))
        VGMenuRegistry.register(VGMenuRow(id: "cameraMasks.photoWatermark.tiled", section: section, order: 300, title: { VGStrings.CameraMasks.Photo.tiled }, kind: .toggle(.global(VGPhotoWatermarkSettings.tiled)), isVisible: isOn))
        VGMenuRegistry.register(VGMenuRow(
            id: "cameraMasks.photoWatermark.position",
            section: section,
            order: 400,
            title: { VGStrings.CameraMasks.Watermark.position },
            kind: .choice(.global(VGPhotoWatermarkSettings.position), options: [
                VGMenuChoiceOption(value: VGPhotoWatermarkPosition.bottomRight.rawValue, title: { VGStrings.CameraMasks.Photo.bottomRight }),
                VGMenuChoiceOption(value: VGPhotoWatermarkPosition.bottomLeft.rawValue, title: { VGStrings.CameraMasks.Photo.bottomLeft }),
                VGMenuChoiceOption(value: VGPhotoWatermarkPosition.topRight.rawValue, title: { VGStrings.CameraMasks.Photo.topRight }),
                VGMenuChoiceOption(value: VGPhotoWatermarkPosition.topLeft.rawValue, title: { VGStrings.CameraMasks.Photo.topLeft }),
                VGMenuChoiceOption(value: VGPhotoWatermarkPosition.center.rawValue, title: { VGStrings.CameraMasks.Watermark.positionCenter })
            ]),
            isVisible: { context in isOn(context) && !VGPhotoWatermarkSettings.tiled.value }
        ))
        VGMenuRegistry.register(VGMenuRow(id: "cameraMasks.photoWatermark.font", section: section, order: 500, title: { VGStrings.CameraMasks.Watermark.font }, kind: .choice(.global(VGPhotoWatermarkSettings.font), options: VGCameraMasksMenu.fontOptions()), isVisible: isOn))
        VGMenuRegistry.register(VGMenuRow(id: "cameraMasks.photoWatermark.size", section: section, order: 600, title: { VGStrings.CameraMasks.Watermark.size }, kind: .slider(.global(VGPhotoWatermarkSettings.size), range: 2.0 ... 12.0, step: 1.0, format: { value in VGStrings.CameraMasks.Watermark.percent(value: "\(Int(value))") }), isVisible: isOn))
        VGMenuRegistry.register(VGMenuRow(id: "cameraMasks.photoWatermark.opacity", section: section, order: 700, title: { VGStrings.CameraMasks.Watermark.opacity }, kind: .slider(.global(VGPhotoWatermarkSettings.opacity), range: 10.0 ... 100.0, step: 5.0, format: { value in VGStrings.CameraMasks.Watermark.percent(value: "\(Int(value))") }), isVisible: isOn))
        VGMenuRegistry.register(VGMenuRow(id: "cameraMasks.photoWatermark.color", section: section, order: 800, title: { VGStrings.CameraMasks.Watermark.color }, kind: .choice(.global(VGPhotoWatermarkSettings.color), options: VGCameraMasksMenu.colorOptions()), isVisible: isOn))
    }

    // MARK: Reset

    private static func registerReset() {
        VGMenuRegistry.register(VGMenuRow(
            id: "cameraMasks.roundVideo.reset",
            section: VGCameraMasksMenu.sectionReset,
            order: 100,
            title: { VGStrings.CameraMasks.Round.reset },
            kind: .action({ context in
                let presentationData = context.presentationData
                context.present(textAlertController(context: context.context, title: VGStrings.CameraMasks.Round.resetTitle, text: VGStrings.CameraMasks.Round.resetText, actions: [
                    TextAlertAction(type: .genericAction, title: presentationData.strings.Common_Cancel, action: {}),
                    TextAlertAction(type: .destructiveAction, title: VGStrings.CameraMasks.Round.resetConfirm, action: {
                        for setting in VGRoundVideoSettings.resettableKeys {
                            setting.reset()
                        }
                    })
                ]))
            }),
            isEnabled: { _ in
                return VGRoundVideoSettings.resettableKeys.contains(where: { !$0.isDefault() })
            },
            isDestructive: true
        ))
    }

    // MARK: Calls

    private static func registerCalls() {
        let section = VGCameraMasksMenu.sectionCalls
        VGMenuRegistry.register(VGMenuRow(id: "cameraMasks.calls.masks", section: section, order: 100, title: { VGStrings.CameraMasks.Calls.masks }, subtitle: { VGStrings.CameraMasks.Calls.masksInfo }, kind: .toggle(.global(VGMaskSettings.inCalls)), searchKeywords: { [VGStrings.CameraMasks.Masks.keywords] }))
        VGMenuRegistry.register(VGMenuRow(id: "cameraMasks.virtualCamera.enabled", section: section, order: 200, title: { VGStrings.CameraMasks.VirtualCamera.enabled }, subtitle: { VGStrings.CameraMasks.VirtualCamera.enabledInfo }, kind: .toggle(.global(VGVirtualCameraSettings.enabled)), searchKeywords: { [VGStrings.CameraMasks.VirtualCamera.keywords] }))
        VGMenuRegistry.register(VGMenuRow(id: "cameraMasks.virtualCamera.loop", section: section, order: 300, title: { VGStrings.CameraMasks.VirtualCamera.loop }, kind: .toggle(.global(VGVirtualCameraSettings.loop)), isVisible: { _ in VGVirtualCameraSettings.enabled.value }))
        VGMenuRegistry.register(
            tab: VGMenuTabDescriptor(
                id: VGCameraMasksMenu.virtualCameraTab,
                parent: .tab(.mediaCalls),
                title: { VGStrings.CameraMasks.VirtualCamera.library },
                makeScreen: { context in
                    return vgMakeVirtualCameraScreen(context: context.context)
                },
                searchKeywords: { [VGStrings.CameraMasks.VirtualCamera.keywords] }
            ),
            linkIn: VGCameraMasksMenu.sectionCalls,
            order: 400,
            subtitle: { VGStrings.CameraMasks.VirtualCamera.libraryInfo },
            icon: .system("photo.on.rectangle"),
            label: { _ in
                if let item = VGVirtualCameraSettings.selectedItem {
                    return item.title
                }
                return nil
            }
        )
    }

    // MARK: Anonymous mode

    private static func registerAnonymousMode() {
        let tab = VGMenuTabID.privacyAnonymousMode
        VGMenuRegistry.register(VGMenuRow(
            id: "cameraMasks.anonymous.active",
            section: .main(of: tab),
            order: 100,
            title: { VGStrings.CameraMasks.Anonymous.toggle },
            subtitle: { VGStrings.CameraMasks.Anonymous.toggleInfo },
            kind: .toggle(.account(VGAnonymousMode.isActive)),
            searchKeywords: { [VGStrings.CameraMasks.Anonymous.keywords] }
        ))
        VGMenuRegistry.register(VGMenuRow(
            id: "cameraMasks.anonymous.mask",
            section: .main(of: tab),
            order: 200,
            title: { VGStrings.CameraMasks.Anonymous.mask },
            kind: .action({ context in
                context.push(vgMakeMaskLibraryScreen(context: context.context, target: .anonymous))
            }),
            label: { _ in
                return VGMaskEngine.title(VGMaskSelection(storage: VGAnonymousMode.mask.value))
            }
        ))
        VGMenuRegistry.register(VGMenuRow(
            id: "cameraMasks.anonymous.voice",
            section: .main(of: tab),
            order: 300,
            title: { VGStrings.CameraMasks.Anonymous.voice },
            kind: .action({ context in
                let presets = VGAnonymousMode.allVoicePresets()
                let sheet = UIAlertController(title: VGStrings.CameraMasks.Anonymous.voice, message: nil, preferredStyle: .actionSheet)
                for preset in presets {
                    let title = (preset.id == VGAnonymousMode.voice.value ? "✓ " : "") + preset.title()
                    sheet.addAction(UIAlertAction(title: title, style: .default, handler: { _ in
                        VGAnonymousMode.voice.set(preset.id)
                    }))
                }
                sheet.addAction(UIAlertAction(title: context.presentationData.strings.Common_Cancel, style: .cancel))
                context.presentNative(sheet)
            }),
            isVisible: { _ in
                return !VGAnonymousMode.voicePresets.isEmpty
            },
            label: { _ in
                let value = VGAnonymousMode.voice.value
                return VGAnonymousMode.allVoicePresets().first(where: { $0.id == value })?.title()
            }
        ))
    }
}
