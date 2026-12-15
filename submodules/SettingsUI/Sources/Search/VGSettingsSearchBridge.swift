import Foundation
import Display
import AccountContext
import VGSettingsUI

// VENGRAM: Vengram's menu in Telegram's own settings search. The places come from VGSettingsUI
// (`vgSettingsSearchItems`), the same index the Vengram root screen searches; breadcrumbs start
// at «Vengram», and opening a result pushes the screen and highlights the row — through the
// menu's access gates (a locked category asks for the code first, possibly pushing later).
func vgSettingsSearchableItems(context: AccountContext) -> [SettingsSearchableItem] {
    return vgSettingsSearchItems(context: context).map { item in
        let open = item.open
        return SettingsSearchableItem(
            id: item.id,
            title: item.title,
            alternate: item.keywords,
            icon: .vengram,
            breadcrumbs: item.breadcrumbs,
            present: { context, _, present in
                open(context, { controller in
                    present(.push, controller)
                })
            }
        )
    }
}
