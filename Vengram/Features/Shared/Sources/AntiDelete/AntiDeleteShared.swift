import Foundation
import Postbox
import TelegramCore
import VGCore

/// The part of VGAntiDelete that the extensions (notification service, share) also link: settings with
/// `.extensions`, NSE handlers, attribute declarations. Owner: W2-2.
public enum VGAntiDeleteShared {
    /// Called from `VGFeaturesShared.registerForApp()` and `.registerForExtension()`; check
    /// `VGCore.environment?.process` for what only one of them needs.
    public static func register() {
        VGAntiDeleteSettings.declare()

        // Attributes: before any Postbox opens, in every process that decodes messages.
        VGMessageAttributeHooks.declareEncodables.register({
            vgDeclareAntiDeleteAttributes()
        })

        // Capture, the same in the app and in the notification service (which marks the shared
        // Postbox itself and hands the index entries to the app).
        VGUpdateHooks.messagesWillBeDeleted.register({ request in
            return VGAntiDeleteCapture.messagesWillBeDeleted(request)
        })
        VGUpdateHooks.historyWillBeCleared.register({ request in
            return VGAntiDeleteCapture.historyWillBeCleared(request)
        })
        VGUpdateHooks.messageWillBeEdited.register({ request, attributes in
            return VGAntiDeleteCapture.messageWillBeEdited(request, attributes)
        })
        // Telegram 13.2: a history fill does not ask the server again about what is kept already.
        VGUpdateHooks.keptMessages.register({ transaction, accountPeerId, ids in
            return VGAntiDeleteCapture.keptMessages(transaction: transaction, accountPeerId: accountPeerId, ids: ids)
        })
        // A message stored again from the server (holes, validation) keeps its local attributes.
        VGMessageAttributeHooks.mergeAttributes.register({ previous, updated in
            VGAntiDeleteCapture.carryOverLocalAttributes(from: previous, into: &updated)
        })

        let isApp = VGCore.environment?.process.isApp ?? true
        if isApp {
            VGAccountHooks.accountWillStart.register({ context in
                VGAntiDeleteAccounts.shared.accountDidStart(context)
                if !context.isSupplementary {
                    VGAntiDeleteLegacyImport.importIfNeeded(accountId: context.id, postbox: context.postbox)
                }
            })
            VGAccountHooks.accountWillBeRemoved.register({ id in
                VGAntiDeleteAccounts.shared.accountWillBeRemoved(id)
            })
        }
    }
}
