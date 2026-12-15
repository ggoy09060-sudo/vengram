import Foundation
import VGCore
import VGHooks
import AccountContext

/// The passcode gate of the backup screen: with a Telegram passcode set the screen opens only after
/// the passcode (or Face ID / Touch ID, as Telegram itself unlocks); with none it opens directly.
/// The check is the common one of «Безопасность», reached through `VGLocalAuthHooks`.
enum VGSessionBackupAccess {
    static func open(context: AccountContext, proceed: @escaping () -> Void) {
        VGLocalAuthHooks.authenticate(context: context, reason: VGStrings.SessionBackup.Auth.reason, passcodeOnly: true, completion: { granted in
            if granted {
                proceed()
            }
        })
    }
}
