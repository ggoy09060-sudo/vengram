import Foundation
import VGCore
import VGSettingsUI

/// The row in «Безопасность › Аккаунты» (`.securityAccounts`): opens the backup screen after the passcode check.
enum VGSessionBackupRows {
    static func register() {
        VGMenuRegistry.register(VGMenuRow(
            id: "sessionBackup.open",
            section: .main(of: .securityAccounts),
            order: 200,
            title: { VGStrings.SessionBackup.Menu.title },
            subtitle: { VGStrings.SessionBackup.Menu.subtitle },
            icon: .bundle("Chat/Context Menu/Lock"),
            kind: .action({ menuContext in
                VGSessionBackupAccess.open(context: menuContext.context, proceed: {
                    menuContext.push(vgMakeSessionBackupScreen(context: menuContext.context))
                })
            }),
            searchKeywords: { [VGStrings.SessionBackup.Menu.keywords] }
        ))
    }
}
