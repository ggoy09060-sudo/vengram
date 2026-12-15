import Foundation
import VGCore
import VGSettingsUI

/// The switch in «Оформление › Профиль и Настройки › Профиль», next to the ID and the dates.
enum VGRegDateMenu {
    /// The section VGAppearance declares («Профиль»); rows of other features join it by id.
    static let profileSection = VGMenuSectionID("appearance.profileSettings.profile")

    static func register() {
        // After «Показывать даты» (order 300).
        VGMenuRegistry.register(VGMenuRow(id: "regDate.show", section: VGRegDateMenu.profileSection, order: 350, title: { VGStrings.RegDate.Menu.title }, subtitle: { VGStrings.RegDate.Menu.subtitle }, kind: .toggle(.global(VGRegDateSettings.show)), searchKeywords: { [VGStrings.RegDate.Menu.keywords] }))
    }
}
