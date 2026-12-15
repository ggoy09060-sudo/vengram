import Foundation
import VGCore
import VGSettingsUI

/// «Сообщения › Шифрование»: the master switch and how it works. A chat's password is set from the
/// chat's profile («…» menu), where it belongs.
enum VGEncryptionMenu {
    static func register() {
        let tab = VGMenuTabID.messagesEncryption
        let main = VGMenuSectionID.main(of: tab)
        let compat = VGMenuSectionID("messages.encryption.compat")

        VGMenuRegistry.register(section: VGMenuSectionDescriptor(id: compat, screen: .tab(tab), order: 300, footer: { _ in VGStrings.Encryption.Menu.darkgramFooter }))

        VGMenuRegistry.register(VGMenuRow(
            id: "encryption.enabled",
            section: main,
            order: 100,
            title: { VGStrings.Encryption.Menu.enable },
            subtitle: { VGStrings.Encryption.Menu.enableInfo },
            kind: .toggle(.global(VGEncryptionSettings.enabled)),
            searchKeywords: { [VGStrings.Encryption.Menu.keywords] }
        ))
        VGMenuRegistry.register(VGMenuRow(
            id: "encryption.howTo",
            section: main,
            order: 200,
            title: { VGStrings.Encryption.Menu.howTo },
            subtitle: { VGStrings.Encryption.Menu.howToInfo },
            kind: .action({ menuContext in
                menuContext.presentToast(VGStrings.Encryption.Menu.howToInfo)
            }),
            isVisible: { _ in VGEncryptionSettings.enabled.value }
        ))
        VGMenuRegistry.register(VGMenuRow(
            id: "encryption.darkgramDefault",
            section: compat,
            order: 100,
            title: { VGStrings.Encryption.Menu.darkgramDefault },
            kind: .toggle(.global(VGEncryptionSettings.darkgramDefault)),
            isVisible: { _ in VGEncryptionSettings.enabled.value }
        ))
    }
}
