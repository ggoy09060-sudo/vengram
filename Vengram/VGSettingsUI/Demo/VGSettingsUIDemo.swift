import Foundation
import UIKit
import Display
import TelegramPresentationData
import ItemListUI
import VGCore
import VGSettingsUI

// Demo registration of the menu skeleton. NOT part of the normal launch: it exists so the
// orchestrator can check every row type and every preview in the simulator before wave 2.
// Enable it by adding `//Vengram/VGSettingsUI:VGSettingsUIDemo` to the deps of VGFeatures and
// calling `VGSettingsUIDemo.register()` right after `VGSettingsUI.register()` (see USAGE.md).

enum VGSettingsUIDemoSettings {
    static let toggle = VGSetting<Bool>("menuDemo.toggle", default: false)
    static let choice = VGSetting<String>("menuDemo.choice", default: "a")
    static let longChoice = VGSetting<String>("menuDemo.longChoice", default: "1")
    static let slider = VGSetting<Double>("menuDemo.slider", default: 50.0)
    static let discrete = VGSetting<String>("menuDemo.discrete", default: "medium")
    static let cards = VGSetting<String>("menuDemo.cards", default: "round")
    static let group = VGSetting<Bool>("menuDemo.group", default: false)
    static let groupFirst = VGSetting<Bool>("menuDemo.groupFirst", default: true)
    static let groupSecond = VGSetting<Bool>("menuDemo.groupSecond", default: false)
    static let groupThird = VGSetting<Bool>("menuDemo.groupThird", default: false)
    static let listFirst = VGSetting<Bool>("menuDemo.listFirst", default: true)
    static let listSecond = VGSetting<Bool>("menuDemo.listSecond", default: false)
    static let listThird = VGSetting<Bool>("menuDemo.listThird", default: false)
    static let restart = VGSetting<Bool>("menuDemo.restart", default: false, flags: [.requiresRestart])
    static let accountToggle = VGAccountSetting<Bool>("menuDemo.accountToggle", default: false)
    static let transparency = VGSetting<Double>("menuDemo.transparency", default: 50.0)
    static let segmentToggle = VGSetting<Bool>("menuDemo.segmentToggle", default: false)

    static func touchAll() {
        let _ = toggle
        let _ = choice
        let _ = longChoice
        let _ = slider
        let _ = discrete
        let _ = cards
        let _ = group
        let _ = groupFirst
        let _ = groupSecond
        let _ = groupThird
        let _ = listFirst
        let _ = listSecond
        let _ = listThird
        let _ = restart
        let _ = accountToggle
        let _ = transparency
        let _ = segmentToggle
    }
}

/// A custom preview: a rounded square whose corner radius follows the demo slider while it is
/// dragged (draft), then the stored value.
private final class VGDemoPreviewView: UIView, VGMenuPreviewView {
    private let shapeView = UIView()

    override init(frame: CGRect) {
        super.init(frame: frame)
        self.addSubview(self.shapeView)
    }

    required init?(coder: NSCoder) {
        preconditionFailure()
    }

    func update(context: VGMenuContext) {
        let theme = context.presentationData.theme
        self.backgroundColor = vgPreviewBackgroundColor(theme: theme)
        self.shapeView.backgroundColor = theme.list.itemAccentColor
        let value = context.displayValue(.global(VGSettingsUIDemoSettings.slider))
        self.shapeView.layer.cornerRadius = CGFloat(value) / 100.0 * 30.0
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let side: CGFloat = 60.0
        self.shapeView.frame = CGRect(x: floor((self.bounds.width - side) / 2.0), y: floor((self.bounds.height - side) / 2.0), width: side, height: side)
    }
}

private func vgDemoCardImage(_ kind: String, theme: PresentationTheme) -> UIImage? {
    let size = CGSize(width: 40.0, height: 40.0)
    let renderer = UIGraphicsImageRenderer(size: size)
    return renderer.image { _ in
        theme.list.itemAccentColor.setFill()
        let rect = CGRect(origin: CGPoint(), size: size)
        switch kind {
        case "round":
            UIBezierPath(ovalIn: rect).fill()
        case "squircle":
            UIBezierPath(roundedRect: rect, cornerRadius: 12.0).fill()
        default:
            UIBezierPath(rect: rect).fill()
        }
    }
}

public enum VGSettingsUIDemo {
    public static let tabId = VGMenuTabID("menuDemo.tab")

    public static func register() {
        assert(Thread.isMainThread)
        VGSettingsUIDemoSettings.touchAll()
        VGSettingsUI.showsEmptyScreens = true

        let tabId = VGSettingsUIDemo.tabId
        VGMenuRegistry.register(
            tab: VGMenuTabDescriptor(
                id: tabId,
                parent: .category(.more),
                title: { VGStrings.Menu.Demo.title },
                topView: VGMenuTopView(content: .animation("ChatListFolders"), text: { VGStrings.Menu.Demo.topText }),
                segments: [
                    VGMenuSegment(id: "first", title: { VGStrings.Menu.Demo.segmentFirst }),
                    VGMenuSegment(id: "second", title: { VGStrings.Menu.Demo.segmentSecond })
                ]
            ),
            linkIn: .moreTabs,
            order: 900,
            subtitle: { VGStrings.Menu.Demo.subtitle },
            icon: .system("hammer"),
            label: { _ in
                return VGSettingsUIDemoSettings.toggle.value ? VGStrings.Menu.Demo.on : nil
            }
        )

        let previews = VGMenuSectionID("menuDemo.previews")
        let rows = VGMenuSectionID("menuDemo.rows")
        let more = VGMenuSectionID("menuDemo.more")
        let second = VGMenuSectionID("menuDemo.second")
        VGMenuRegistry.register(section: VGMenuSectionDescriptor(id: previews, screen: .tab(tabId), order: 100, segment: "first", header: { VGStrings.Menu.Demo.previewsHeader }))
        VGMenuRegistry.register(section: VGMenuSectionDescriptor(id: rows, screen: .tab(tabId), order: 200, segment: "first", header: { VGStrings.Menu.Demo.rowsHeader }, footer: { _ in VGStrings.Menu.Demo.rowsFooter }))
        VGMenuRegistry.register(section: VGMenuSectionDescriptor(id: more, screen: .tab(tabId), order: 300, segment: "first"))
        VGMenuRegistry.register(section: VGMenuSectionDescriptor(id: second, screen: .tab(tabId), order: 400, segment: "second", header: { VGStrings.Menu.Demo.secondHeader }))

        // Previews.
        VGMenuRegistry.register(VGMenuRow(id: "menuDemo.miniChat", section: previews, order: 100, title: { "" }, kind: .preview(.miniChat(VGMiniChatConfiguration(scope: "menuDemo", height: 236.0, content: { _ in
            var content = VGMiniChatContent.sample(header: VGMiniChatContent.sampleHeader())
            content.messages.append(VGPreviewMessage(id: 3, isOutgoing: true, text: VGStrings.Menu.Preview.pendingText, isPending: true, ageSeconds: 60))
            return content
        })))))
        VGMenuRegistry.register(VGMenuRow(id: "menuDemo.transparency", section: previews, order: 200, title: { VGStrings.Menu.Demo.transparency }, kind: .slider(.global(VGSettingsUIDemoSettings.transparency), range: 0.0 ... 100.0, step: 5.0, format: { value in
            return "\(Int(value)) %"
        })))
        VGMenuRegistry.register(VGMenuRow(id: "menuDemo.miniChatList", section: previews, order: 300, title: { "" }, kind: .preview(.miniChatList(VGMiniChatListConfiguration(scope: "menuDemo", height: 228.0, rows: { _ in
            return VGPreviewChatListRow.samples()
        })))))
        VGMenuRegistry.register(VGMenuRow(id: "menuDemo.customPreview", section: previews, order: 400, title: { "" }, kind: .preview(.custom(height: 120.0, make: { _ in
            return VGDemoPreviewView(frame: CGRect())
        }))))

        // Modifiers: the second demo message follows the transparency slider (draft while dragging)
        // and is marked «edited»; the first chat row gets typing while the demo toggle is on.
        VGPreviewModifiers.registerChatModifier(id: "menuDemo.transparency", order: 100) { messages, context in
            guard context.previewScope == "menuDemo" else {
                return
            }
            let transparency = context.displayValue(.global(VGSettingsUIDemoSettings.transparency))
            for i in 0 ..< messages.count where messages[i].id == 2 {
                messages[i].alpha = CGFloat(max(0.15, 1.0 - transparency / 100.0))
                messages[i].isEdited = true
                messages[i].mark = VGPreviewMark(icon: .bundle("Chat/Context Menu/Delete"))
            }
        }
        VGPreviewModifiers.registerChatListModifier(id: "menuDemo.typing", order: 100) { rows, context in
            guard context.previewScope == "menuDemo", VGSettingsUIDemoSettings.toggle.value, !rows.isEmpty else {
                return
            }
            rows[0].isTyping = true
        }

        // One row of every kind.
        VGMenuRegistry.register(VGMenuRow(id: "menuDemo.toggle", section: rows, order: 100, title: { VGStrings.Menu.Demo.toggle }, subtitle: { VGStrings.Menu.Demo.toggleExample }, kind: .toggle(.global(VGSettingsUIDemoSettings.toggle)), searchKeywords: { [VGStrings.Menu.Demo.keywords] }))
        VGMenuRegistry.register(VGMenuRow(id: "menuDemo.choice", section: rows, order: 200, title: { VGStrings.Menu.Demo.choice }, icon: .bundle("Chat/Context Menu/Customize"), kind: .choice(.global(VGSettingsUIDemoSettings.choice), options: [
            VGMenuChoiceOption(value: "a", title: { VGStrings.Menu.Demo.optionA }),
            VGMenuChoiceOption(value: "b", title: { VGStrings.Menu.Demo.optionB }),
            VGMenuChoiceOption(value: "c", title: { VGStrings.Menu.Demo.optionC })
        ])))
        var longOptions: [VGMenuChoiceOption] = []
        for index in 1 ... 9 {
            longOptions.append(VGMenuChoiceOption(value: "\(index)", title: { VGStrings.Menu.Demo.optionNumber(number: "\(index)") }))
        }
        VGMenuRegistry.register(VGMenuRow(id: "menuDemo.longChoice", section: rows, order: 300, title: { VGStrings.Menu.Demo.longChoice }, icon: .bundle("Chat/Context Menu/List"), kind: .choice(.global(VGSettingsUIDemoSettings.longChoice), options: longOptions)))
        VGMenuRegistry.register(VGMenuRow(id: "menuDemo.slider", section: rows, order: 400, title: { VGStrings.Menu.Demo.slider }, kind: .slider(.global(VGSettingsUIDemoSettings.slider), range: 0.0 ... 100.0, step: 1.0, format: { value in
            return "\(Int(value))"
        })))
        VGMenuRegistry.register(VGMenuRow(id: "menuDemo.discrete", section: rows, order: 500, title: { VGStrings.Menu.Demo.discrete }, kind: .discreteChoice(.global(VGSettingsUIDemoSettings.discrete), options: [
            VGMenuChoiceOption(value: "off", title: { VGStrings.Menu.Demo.levelOff }),
            VGMenuChoiceOption(value: "medium", title: { VGStrings.Menu.Demo.levelMedium }),
            VGMenuChoiceOption(value: "high", title: { VGStrings.Menu.Demo.levelHigh })
        ])))
        VGMenuRegistry.register(VGMenuRow(id: "menuDemo.cards", section: rows, order: 600, title: { VGStrings.Menu.Demo.cards }, kind: .cards(.global(VGSettingsUIDemoSettings.cards), options: [
            VGMenuCardOption(value: "round", title: { VGStrings.Menu.Demo.shapeRound }, image: { theme in vgDemoCardImage("round", theme: theme) }),
            VGMenuCardOption(value: "squircle", title: { VGStrings.Menu.Demo.shapeSquircle }, image: { theme in vgDemoCardImage("squircle", theme: theme) }),
            VGMenuCardOption(value: "square", title: { VGStrings.Menu.Demo.shapeSquare }, image: { theme in vgDemoCardImage("square", theme: theme) })
        ])))
        VGMenuRegistry.register(VGMenuRow(id: "menuDemo.group", section: rows, order: 700, title: { VGStrings.Menu.Demo.group }, kind: .expandableGroup(master: .global(VGSettingsUIDemoSettings.group), children: [
            VGMenuRow(id: "menuDemo.groupFirst", section: rows, order: 100, title: { VGStrings.Menu.Demo.groupFirst }, kind: .toggle(.global(VGSettingsUIDemoSettings.groupFirst))),
            VGMenuRow(id: "menuDemo.groupSecond", section: rows, order: 200, title: { VGStrings.Menu.Demo.groupSecond }, kind: .toggle(.global(VGSettingsUIDemoSettings.groupSecond))),
            VGMenuRow(id: "menuDemo.groupThird", section: rows, order: 300, title: { VGStrings.Menu.Demo.groupThird }, kind: .toggle(.global(VGSettingsUIDemoSettings.groupThird)))
        ])))
        VGMenuRegistry.register(VGMenuRow(id: "menuDemo.list", section: rows, order: 750, title: { VGStrings.Menu.Demo.list }, kind: .expandableList(children: [
            VGMenuRow(id: "menuDemo.listFirst", section: rows, order: 100, title: { VGStrings.Menu.Demo.groupFirst }, kind: .toggle(.global(VGSettingsUIDemoSettings.listFirst))),
            VGMenuRow(id: "menuDemo.listSecond", section: rows, order: 200, title: { VGStrings.Menu.Demo.groupSecond }, kind: .toggle(.global(VGSettingsUIDemoSettings.listSecond))),
            VGMenuRow(id: "menuDemo.listThird", section: rows, order: 300, title: { VGStrings.Menu.Demo.groupThird }, kind: .toggle(.global(VGSettingsUIDemoSettings.listThird)))
        ], summary: { count in
            return VGStrings.Menu.Demo.listCount(selected: "\(count.selected)", total: "\(count.total)")
        })))
        VGMenuRegistry.register(VGMenuRow(id: "menuDemo.action", section: rows, order: 800, title: { VGStrings.Menu.Demo.action }, icon: .bundle("Chat/Context Menu/Info"), kind: .action({ context in
            context.presentToast(VGStrings.Menu.Demo.actionDone)
        })))

        VGMenuRegistry.register(VGMenuRow(id: "menuDemo.restart", section: more, order: 100, title: { VGStrings.Menu.Demo.restart }, kind: .toggle(.global(VGSettingsUIDemoSettings.restart))))
        VGMenuRegistry.register(VGMenuRow(id: "menuDemo.accountToggle", section: more, order: 200, title: { VGStrings.Menu.Demo.accountToggle }, subtitle: { VGStrings.Menu.Demo.accountToggleInfo }, kind: .toggle(.account(VGSettingsUIDemoSettings.accountToggle))))
        VGMenuRegistry.register(VGMenuRow(id: "menuDemo.dependent", section: more, order: 300, title: { VGStrings.Menu.Demo.dependent }, kind: .action({ context in
            context.presentToast(VGStrings.Menu.Demo.actionDone)
        }), isVisible: { _ in
            return VGSettingsUIDemoSettings.toggle.value
        }))
        VGMenuRegistry.register(VGMenuRow(id: "menuDemo.custom", section: more, order: 400, title: { VGStrings.Menu.Demo.custom }, kind: .custom({ context in
            return ItemListTextItem(presentationData: context.itemListPresentationData, text: .plain(VGStrings.Menu.Demo.custom), sectionId: context.sectionId)
        })))

        VGMenuRegistry.register(VGMenuRow(id: "menuDemo.segmentToggle", section: second, order: 100, title: { VGStrings.Menu.Demo.segmentToggle }, kind: .toggle(.global(VGSettingsUIDemoSettings.segmentToggle))))
    }
}
