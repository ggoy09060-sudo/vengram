import Foundation
import UIKit
import Display
import SwiftSignalKit
import Postbox
import TelegramCore
import TelegramPresentationData
import TelegramStringFormatting
import AccountContext
import Pasteboard
import VGCore
import VGFeaturesShared

/// «История правок» of one message: the current text and every saved version with its server
/// date. A long tap copies a version. No alert with an unbounded text: a list.
func vgMakeEditVersionsController(context: AccountContext, messageId: MessageId) -> ViewController {
    weak var weakController: ViewController?
    let message = context.engine.data.subscribe(TelegramEngine.EngineData.Item.Messages.Message(id: messageId))

    let model = combineLatest(queue: .mainQueue(), context.sharedContext.presentationData, message)
    |> map { presentationData, message -> VGADScreenModel in
        var model = VGADScreenModel(title: .text(VGStrings.AntiDelete.Versions.title), sections: [])
        guard let message = message?._asMessage() else {
            model.sections.append(VGADSection(id: "empty", rows: [VGADRow(id: "empty", kind: .footer(VGStrings.AntiDelete.Versions.gone))]))
            return model
        }
        let state = VGAntiDeleteMessageState(attributes: message.attributes)
        let current = message.vgEffectiveText
        var currentText = current.text
        if currentText.isEmpty, let token = vgAntiDeleteMediaToken(message.media) {
            currentText = vgAntiDeleteMediaTitle(token)
        }
        model.sections.append(VGADSection(id: "current", rows: [
            VGADRow(id: "current.header", kind: .header(VGStrings.AntiDelete.Versions.current)),
            VGADRow(id: "current", kind: .text(currentText))
        ]))
        model.tap["current"] = {
            storeMessageTextInPasteboard(current.text, entities: current.entities)
        }

        let versions = state.history?.versions ?? []
        if versions.isEmpty {
            model.sections.append(VGADSection(id: "none", rows: [VGADRow(id: "none", kind: .footer(VGStrings.AntiDelete.Versions.none))]))
        } else {
            var rows: [VGADRow] = []
            for (index, version) in versions.enumerated().reversed() {
                let date = stringForMediumDate(timestamp: version.date, strings: presentationData.strings, dateTimeFormat: presentationData.dateTimeFormat)
                var text = version.text
                if let media = version.mediaDescription {
                    let mediaTitle = vgAntiDeleteMediaTitle(media)
                    text = text.isEmpty ? mediaTitle : mediaTitle + "\n" + text
                }
                rows.append(VGADRow(id: "version.\(index).header", kind: .header(date)))
                rows.append(VGADRow(id: "version.\(index)", kind: .text(text)))
                model.tap["version.\(index)"] = {
                    storeMessageTextInPasteboard(version.text, entities: version.entities)
                }
            }
            rows.append(VGADRow(id: "versions.footer", kind: .footer(VGStrings.AntiDelete.Versions.copyHint)))
            model.sections.append(VGADSection(id: "versions", rows: rows))
        }

        var actions: [VGADRow] = [VGADRow(id: "open", kind: .action(title: VGStrings.AntiDelete.History.openInChat, destructive: false))]
        model.tap["open"] = {
            if let navigationController = weakController?.navigationController as? NavigationController {
                vgOpenMessage(context: context, navigationController: navigationController, messageId: messageId, threadId: message.threadId)
            }
        }
        if !versions.isEmpty {
            actions.append(VGADRow(id: "clear", kind: .action(title: VGStrings.AntiDelete.History.clearVersions, destructive: true)))
            model.tap["clear"] = {
                let _ = VGAntiDeleteOperations.removeEditHistory(postbox: context.account.postbox, accountId: context.account.id, messageIds: [messageId]).start()
            }
        }
        model.sections.append(VGADSection(id: "actions", rows: actions))
        return model
    }

    let controller = vgMakeADListController(context: context, model: model)
    weakController = controller
    return controller
}
