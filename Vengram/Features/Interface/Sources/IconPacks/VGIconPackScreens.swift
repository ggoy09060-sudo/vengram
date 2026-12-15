import Foundation
import PresentationDataUtils
import UIKit
import PhotosUI
import UniformTypeIdentifiers
import Display
import SwiftSignalKit
import TelegramCore
import TelegramPresentationData
import AccountContext
import AppBundle
import VGCore

/// «Наборы иконок»: installed packs (enable, priority, edit, share, delete), import of `.icons`
/// files, a new pack and its editor. Enabling or disabling applies at once.
enum VGIconPackScreens {
    static func makeListScreen(context: AccountContext) -> ViewController {
        weak var controllerRef: ViewController?
        let box = VGIconPackListBox()
        let update = VGIconPackStorage.shared.packs
        |> deliverOnMainQueue
        |> map { packs -> Void in
            box.packs = packs
            return Void()
        }
        let actions = VGListActions(select: { id in
            switch id {
            case "import":
                VGIconPackScreens.importPack(context: context, from: controllerRef)
            case "create":
                VGIconPackScreens.createPack(context: context, from: controllerRef)
            default:
                if let pack = box.packs.first(where: { $0.id == id }) {
                    VGIconPackScreens.presentPackActions(pack, context: context, from: controllerRef)
                }
            }
        })
        let controller = vgMakeInterfaceList(context: context, title: { VGStrings.Interface.IconPacks.title }, update: update, sections: { _ in
            let enabled = InterfaceSettings.iconPacks.value
            var rows: [VGListRow] = [.header(VGStrings.Interface.IconPacks.listHeader)]
            // Enabled packs first, in priority order, then the rest.
            let ordered = enabled.compactMap { id in box.packs.first(where: { $0.id == id }) } + box.packs.filter { !enabled.contains($0.id) }
            for pack in ordered {
                var subtitle = VGStrings.Interface.IconPacks.iconCount(count: pack.coveredAssetCount)
                if !pack.author.isEmpty {
                    subtitle = pack.author + " · " + subtitle
                }
                rows.append(.check(id: pack.id, title: pack.name, subtitle: subtitle, checked: enabled.contains(pack.id)))
            }
            if box.packs.isEmpty {
                rows.append(.footer(VGStrings.Interface.IconPacks.empty))
            } else {
                rows.append(.footer(VGStrings.Interface.IconPacks.listFooter))
            }
            return [
                VGListSection(rows),
                VGListSection([
                    .action(id: "import", title: VGStrings.Interface.IconPacks.importPack, isDestructive: false),
                    .action(id: "create", title: VGStrings.Interface.IconPacks.createPack, isDestructive: false)
                ])
            ]
        }, actions: actions)
        controllerRef = controller
        return controller
    }

    private static func presentPackActions(_ pack: VGIconPack, context: AccountContext, from controller: ViewController?) {
        let presentationData = context.sharedContext.currentPresentationData.with { $0 }
        var enabled = InterfaceSettings.iconPacks.value
        var buttons: [(title: String, isDestructive: Bool, action: () -> Void)] = []
        if let index = enabled.firstIndex(of: pack.id) {
            buttons.append((VGStrings.Interface.IconPacks.disable, false, {
                enabled.remove(at: index)
                InterfaceSettings.iconPacks.set(enabled)
            }))
            if let moved = vgMoved(enabled, index: index, by: -1) {
                buttons.append((VGStrings.Interface.IconPacks.raisePriority, false, {
                    InterfaceSettings.iconPacks.set(moved)
                }))
            }
            if let moved = vgMoved(enabled, index: index, by: 1) {
                buttons.append((VGStrings.Interface.IconPacks.lowerPriority, false, {
                    InterfaceSettings.iconPacks.set(moved)
                }))
            }
        } else {
            buttons.append((VGStrings.Interface.IconPacks.enable, false, {
                enabled.append(pack.id)
                InterfaceSettings.iconPacks.set(enabled)
            }))
        }
        buttons.append((VGStrings.Interface.IconPacks.edit, false, {
            (controller?.navigationController as? NavigationController)?.pushViewController(VGIconPackScreens.makeEditor(context: context, packId: pack.id))
        }))
        buttons.append((VGStrings.Interface.IconPacks.share, false, {
            let _ = (VGIconPackStorage.shared.export(pack)
            |> deliverOnMainQueue).start(next: { url in
                vgPresentNative(UIActivityViewController(activityItems: [url], applicationActivities: nil), from: controller)
            }, error: { error in
                VGIconPackScreens.showError(error.text, context: context, from: controller)
            })
        }))
        buttons.append((presentationData.strings.Common_Delete, true, {
            vgConfirmDestructive(context: context, from: controller, title: VGStrings.Interface.IconPacks.deleteTitle, text: VGStrings.Interface.IconPacks.deleteText(name: pack.name), confirm: presentationData.strings.Common_Delete, action: {
                InterfaceSettings.iconPacks.set(InterfaceSettings.iconPacks.value.filter { $0 != pack.id })
                let _ = VGIconPackStorage.shared.delete(pack).start()
            })
        }))
        vgPresentActionSheet(context: context, from: controller, title: pack.name, buttons: buttons)
    }

    private static func importPack(context: AccountContext, from controller: ViewController?) {
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.item], asCopy: true)
        let delegate = VGBadgeDocumentPickerDelegate(completion: { url in
            VGIconPackScreens.install(archive: url, context: context, from: controller, confirm: false)
        })
        picker.delegate = delegate
        objc_setAssociatedObject(picker, &vgIconPackPickerKey, delegate, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        vgPresentNative(picker, from: controller)
    }

    /// Checks an `.icons` archive, optionally asks (a file tapped in a chat), installs and enables it
    /// as the top pack.
    static func install(archive url: URL, context: AccountContext, from controller: ViewController?, confirm: Bool) {
        let presentationData = context.sharedContext.currentPresentationData.with { $0 }
        let finish: (VGIconPack) -> Void = { inspected in
            let _ = (VGIconPackStorage.shared.install(inspected)
            |> deliverOnMainQueue).start(next: { pack in
                var enabled = InterfaceSettings.iconPacks.value
                if !enabled.contains(pack.id) {
                    enabled.insert(pack.id, at: 0)
                    InterfaceSettings.iconPacks.set(enabled)
                }
                controller?.present(vgToast(context: context, text: VGStrings.Interface.IconPacks.installed(name: pack.name)), in: .window(.root))
            }, error: { error in
                VGIconPackScreens.showError(error.text, context: context, from: controller)
            })
        }
        let _ = (VGIconPackStorage.shared.inspect(archive: url)
        |> deliverOnMainQueue).start(next: { inspected in
            if !confirm {
                finish(inspected)
                return
            }
            var text = VGStrings.Interface.IconPacks.iconCount(count: inspected.coveredAssetCount)
            if !inspected.author.isEmpty {
                text = inspected.author + " · " + text
            }
            controller?.present(textAlertController(context: context, title: VGStrings.Interface.IconPacks.installTitle(name: inspected.name), text: text, actions: [
                TextAlertAction(type: .genericAction, title: presentationData.strings.Common_Cancel, action: {
                    try? FileManager.default.removeItem(atPath: inspected.directory)
                }),
                TextAlertAction(type: .defaultAction, title: VGStrings.Interface.IconPacks.install, action: {
                    finish(inspected)
                })
            ]), in: .window(.root))
        }, error: { error in
            VGIconPackScreens.showError(error.text, context: context, from: controller)
        })
    }

    private static func createPack(context: AccountContext, from controller: ViewController?) {
        let presentationData = context.sharedContext.currentPresentationData.with { $0 }
        vgPresentTextPrompt(from: controller, title: VGStrings.Interface.IconPacks.namePrompt, text: "", placeholder: VGStrings.Interface.IconPacks.defaultName, cancel: presentationData.strings.Common_Cancel, done: presentationData.strings.Common_Done, completion: { text in
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            let _ = (VGIconPackStorage.shared.create(name: trimmed.isEmpty ? VGStrings.Interface.IconPacks.defaultName : trimmed, author: "")
            |> deliverOnMainQueue).start(next: { pack in
                (controller?.navigationController as? NavigationController)?.pushViewController(VGIconPackScreens.makeEditor(context: context, packId: pack.id))
            }, error: { error in
                VGIconPackScreens.showError(error.text, context: context, from: controller)
            })
        })
    }

    private static func showError(_ text: String, context: AccountContext, from controller: ViewController?) {
        let presentationData = context.sharedContext.currentPresentationData.with { $0 }
        controller?.present(textAlertController(context: context, title: nil, text: text, actions: [TextAlertAction(type: .defaultAction, title: presentationData.strings.Common_OK, action: {})]), in: .window(.root))
    }

    // MARK: Editor

    /// Every iOS asset a pack can replace, by its short name. Pictures are read and decoded off the
    /// main thread, once per file, and kept for the screen's lifetime; the rows get them when ready.
    static func makeEditor(context: AccountContext, packId: String) -> ViewController {
        weak var controllerRef: ViewController?
        let box = VGIconPackEditorBox()
        let assets = VGIconPackMapTable.androidNamesByAsset.keys.filter { asset in
            return VGIconPackScreens.androidName(for: asset) != nil
        }.sorted()
        let update = VGIconPackStorage.shared.packs
        |> deliverOnMainQueue
        |> mapToSignal { packs -> Signal<Void, NoError> in
            let pack = packs.first(where: { $0.id == packId })
            box.pack = pack
            guard let pack else {
                return .single(Void())
            }
            let missing = box.missingPreviews(assets: assets, pack: pack)
            if missing.isEmpty {
                return .single(Void())
            }
            return .single(Void())
            |> then(VGIconPackEditorBox.renderPreviews(missing)
            |> runOn(vgInterfaceQueue)
            |> deliverOnMainQueue
            |> map { previews -> Void in
                box.add(previews)
                return Void()
            })
        }

        let actions = VGListActions(select: { id in
            guard let pack = box.pack else {
                return
            }
            if id == "rename" {
                VGIconPackScreens.renamePack(pack, context: context, from: controllerRef)
                return
            }
            VGIconPackScreens.presentIconActions(asset: id, pack: pack, context: context, from: controllerRef)
        })
        let controller = vgMakeInterfaceList(context: context, title: { box.pack?.name ?? VGStrings.Interface.IconPacks.title }, update: update, sections: { _ in
            guard let pack = box.pack else {
                return []
            }
            var rows: [VGListRow] = [.header(VGStrings.Interface.IconPacks.editorHeader)]
            for asset in assets {
                guard let androidName = VGIconPackScreens.androidName(for: asset) else {
                    continue
                }
                let isCustom = pack.icons[androidName] != nil
                rows.append(.disclosure(id: asset, title: VGIconPackScreens.shortName(asset), label: isCustom ? VGStrings.Interface.IconPacks.customLabel : "", icon: box.image(asset: asset, pack: pack)))
            }
            rows.append(.footer(VGStrings.Interface.IconPacks.editorFooter))
            return [
                VGListSection([.action(id: "rename", title: VGStrings.Interface.IconPacks.renamePack, isDestructive: false)]),
                VGListSection(rows)
            ]
        }, actions: actions)
        controllerRef = controller
        return controller
    }

    /// The Android name a new picture is stored under for an asset (the first one not blacklisted).
    static func androidName(for asset: String) -> String? {
        return VGIconPackMapTable.androidNamesByAsset[asset]?.first(where: { !VGIconPackMapTable.blacklist.contains($0) })
    }

    private static func shortName(_ asset: String) -> String {
        let parts = asset.split(separator: "/")
        if parts.count >= 2 {
            return parts.suffix(2).joined(separator: " › ")
        }
        return asset
    }

    private static func renamePack(_ pack: VGIconPack, context: AccountContext, from controller: ViewController?) {
        let presentationData = context.sharedContext.currentPresentationData.with { $0 }
        vgPresentTextPrompt(from: controller, title: VGStrings.Interface.IconPacks.namePrompt, text: pack.name, placeholder: VGStrings.Interface.IconPacks.defaultName, cancel: presentationData.strings.Common_Cancel, done: presentationData.strings.Common_Done, completion: { text in
            let trimmed = String(text.trimmingCharacters(in: .whitespacesAndNewlines).prefix(64))
            if trimmed.isEmpty {
                return
            }
            var updated = pack
            updated.name = trimmed
            let _ = VGIconPackStorage.shared.update(updated).start()
        })
    }

    private static func presentIconActions(asset: String, pack: VGIconPack, context: AccountContext, from controller: ViewController?) {
        guard let androidName = VGIconPackScreens.androidName(for: asset) else {
            return
        }
        // The picture is read and decoded on `vgInterfaceQueue`, only as large as an icon is stored
        // (`load` runs there); nothing from outside is decoded whole or on the main thread.
        let apply: (@escaping () -> UIImage?) -> Void = { load in
            vgInterfaceQueue.async {
                guard let image = load() else {
                    return
                }
                let _ = (VGIconPackStorage.shared.setIcon(image, androidName: androidName, in: pack)
                |> deliverOnMainQueue).start(error: { error in
                    VGIconPackScreens.showError(error.text, context: context, from: controller)
                })
            }
        }
        let maxPixelSize = Int(VGIconPackScreens.iconMaxSide)
        var buttons: [(title: String, isDestructive: Bool, action: () -> Void)] = []
        buttons.append((VGStrings.Interface.IconPacks.fromPhotos, false, {
            var configuration = PHPickerConfiguration()
            configuration.filter = .images
            configuration.selectionLimit = 1
            let picker = PHPickerViewController(configuration: configuration)
            let delegate = VGPhotoThumbnailPickerDelegate(maxPixelSize: maxPixelSize, completion: { image in
                apply({ image })
            })
            picker.delegate = delegate
            objc_setAssociatedObject(picker, &vgIconPackPickerKey, delegate, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
            vgPresentNative(picker, from: controller)
        }))
        buttons.append((VGStrings.Interface.IconPacks.fromFiles, false, {
            let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.image], asCopy: true)
            let delegate = VGBadgeDocumentPickerDelegate(completion: { url in
                apply({
                    return VGImageDecoding.thumbnail(url: url, maxPixelSize: maxPixelSize, maxSourcePixels: VGImageDecoding.maxPictureSourcePixels)
                })
            })
            picker.delegate = delegate
            objc_setAssociatedObject(picker, &vgIconPackPickerKey, delegate, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
            vgPresentNative(picker, from: controller)
        }))
        if UIPasteboard.general.hasImages {
            buttons.append((VGStrings.Interface.IconPacks.paste, false, {
                // The pasteboard's bytes when it has them (decoded as a thumbnail), its image otherwise.
                let data = VGIconPackScreens.pasteboardImageData()
                let image = data == nil ? UIPasteboard.general.image : nil
                apply({
                    if let data {
                        return VGImageDecoding.thumbnail(data: data, maxPixelSize: maxPixelSize, maxSourcePixels: VGImageDecoding.maxPictureSourcePixels)
                    }
                    return image.map(VGIconPackScreens.normalizedIcon)
                })
            }))
        }
        if pack.icons[androidName] != nil {
            buttons.append((VGStrings.Interface.IconPacks.resetIcon, true, {
                let _ = VGIconPackStorage.shared.resetIcon(androidName: androidName, in: pack).start()
            }))
        }
        vgPresentActionSheet(context: context, from: controller, title: VGIconPackScreens.shortName(asset), buttons: buttons)
    }

    /// Icons are stored at most 192 px on the long side (a 3x tab icon is 90 px).
    private static let iconMaxSide: CGFloat = 192.0

    /// The first image the pasteboard holds as bytes. Main thread.
    private static func pasteboardImageData() -> Data? {
        for type in UIPasteboard.general.types {
            if let uti = UTType(type), uti.conforms(to: .image), let data = UIPasteboard.general.data(forPasteboardType: type) {
                return data
            }
        }
        return nil
    }

    /// An image that came without bytes, at most `iconMaxSide` (off the main thread).
    private static func normalizedIcon(_ image: UIImage) -> UIImage {
        let maxSide: CGFloat = VGIconPackScreens.iconMaxSide
        let pixelSize = CGSize(width: image.size.width * image.scale, height: image.size.height * image.scale)
        let longest = max(pixelSize.width, pixelSize.height)
        if longest <= maxSide {
            return image
        }
        let factor = maxSide / longest
        let size = CGSize(width: floor(pixelSize.width * factor), height: floor(pixelSize.height * factor))
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1.0
        return UIGraphicsImageRenderer(size: size, format: format).image { _ in
            image.draw(in: CGRect(origin: CGPoint(), size: size))
        }
    }
}

private var vgIconPackPickerKey: UInt8 = 0

private final class VGIconPackListBox {
    var packs: [VGIconPack] = []
}

private final class VGIconPackEditorBox {
    /// What a row's preview is made from: a file of the pack or Telegram's own asset.
    struct PreviewSource {
        let key: String
        let asset: String
        /// The pack and the Android name of its file; nil = Telegram's asset.
        let packFile: (pack: VGIconPack, androidName: String)?
    }

    private static let previewSide: CGFloat = 24.0

    var pack: VGIconPack?
    private var images: [String: UIImage] = [:]

    private static func key(asset: String, pack: VGIconPack) -> String {
        if let androidName = VGIconPackScreens.androidName(for: asset), let fileName = pack.icons[androidName] {
            return "pack|" + fileName
        }
        return "stock|" + asset
    }

    /// 24 pt preview of an asset: the pack's picture if it has one, else Telegram's glyph. Only what
    /// was already made (main thread, no disk); nil until `renderPreviews` delivered it.
    func image(asset: String, pack: VGIconPack) -> UIImage? {
        return self.images[VGIconPackEditorBox.key(asset: asset, pack: pack)]
    }

    /// Rows whose preview is not made yet. Main thread.
    func missingPreviews(assets: [String], pack: VGIconPack) -> [PreviewSource] {
        var result: [PreviewSource] = []
        var seen = Set<String>()
        for asset in assets {
            let key = VGIconPackEditorBox.key(asset: asset, pack: pack)
            if self.images[key] != nil || seen.contains(key) {
                continue
            }
            seen.insert(key)
            var packFile: (pack: VGIconPack, androidName: String)?
            if key.hasPrefix("pack|"), let androidName = VGIconPackScreens.androidName(for: asset) {
                packFile = (pack, androidName)
            }
            result.append(PreviewSource(key: key, asset: asset, packFile: packFile))
        }
        return result
    }

    func add(_ previews: [String: UIImage]) {
        for (key, image) in previews {
            self.images[key] = image
        }
    }

    /// Reads and draws the previews (run it on `vgInterfaceQueue`): a pack's file decoded only as a
    /// 24 pt thumbnail, never whole.
    static func renderPreviews(_ sources: [PreviewSource]) -> Signal<[String: UIImage], NoError> {
        return Signal { subscriber in
            let side = VGIconPackEditorBox.previewSide
            let maxPixelSize = Int(ceil(side * 3.0))
            var result: [String: UIImage] = [:]
            for source in sources {
                let image: UIImage?
                if let packFile = source.packFile {
                    image = packFile.pack.fileURL(androidName: packFile.androidName).flatMap { url in
                        return VGImageDecoding.thumbnail(url: url, maxPixelSize: maxPixelSize, maxSourcePixels: VGImageDecoding.maxIconSourcePixels)
                    }
                } else {
                    image = UIImage(named: source.asset, in: getAppBundle(), compatibleWith: nil)
                }
                guard let image else {
                    continue
                }
                let preview = generateImage(CGSize(width: side, height: side), rotatedContext: { size, context in
                    context.clear(CGRect(origin: CGPoint(), size: size))
                    let scale = min(size.width / max(1.0, image.size.width), size.height / max(1.0, image.size.height))
                    let drawSize = CGSize(width: image.size.width * scale, height: image.size.height * scale)
                    UIGraphicsPushContext(context)
                    image.draw(in: CGRect(origin: CGPoint(x: (size.width - drawSize.width) * 0.5, y: (size.height - drawSize.height) * 0.5), size: drawSize))
                    UIGraphicsPopContext()
                })
                if let preview {
                    result[source.key] = preview
                }
            }
            subscriber.putNext(result)
            subscriber.putCompletion()
            return EmptyDisposable
        }
    }
}

