import Foundation
import UIKit
import Display
import Postbox
import SwiftSignalKit
import TelegramCore
import TelegramPresentationData
import AccountContext
import ContextUI
import AppBundle
import PromptUI
import UndoUI
import VGCore
import VGHooks
import VGSettingsUI
import ChatListUI

/// «Шифрование»: text messages encrypted with a password both sides set for the chat (the idea of
/// Darkgram's encryption). Telegram's servers and anyone without the password see only the envelope;
/// Vengram shows the text with a lock in front of it.
///
/// - Profile «…» menu: set / change / remove the chat's password, auto-encrypt outgoing messages.
/// - Long press on Send: «Зашифровать» turns the composer's text into the envelope (one message).
/// - Text stage: with auto-encrypt on and a password set, every outgoing text message of the chat is
///   encrypted before it leaves.
/// - Display: bubbles and the chat list show the decrypted text.
public enum VGEncryptionModule {
    public static func register() {
        VGEncryptionSettings.declare()
        VGEncryptionMenu.register()

        VGOutgoingHooks.textStages.register({ text, context in
            VGEncryptionModule.encryptOutgoing(&text, context: context)
        }, order: 900)

        VGMessageTextHooks.attributedText.register({ attributed, context in
            return VGEncryptionModule.displayText(attributed, message: context.message, accountId: context.context.account.id.gg)
        })

        VGChatListHooks.previewText.register({ row in
            return VGEncryptionModule.previewText(row)
        }, order: 500)

        VGPeerInfoHooks.menuItems.register({ info in
            return VGEncryptionModule.peerMenuItems(info)
        })

        VGChatScreenHooks.sendMenuItems.register({ menu in
            return VGEncryptionModule.sendMenuItems(menu)
        })
    }

    // MARK: Keys of a chat

    static func peerKey(_ peerId: PeerId) -> Int64 {
        return peerId.toInt64()
    }

    /// The password and salt to read a chat with; nil when the chat has none (Darkgram's default is
    /// tried separately).
    static func secret(account: VGAccountID, peerId: PeerId) -> VGEncryptionSecret? {
        return VGEncryptionKeychain.shared.secret(account: account, peerKey: VGEncryptionModule.peerKey(peerId))
    }

    // MARK: Outgoing

    private static func encryptOutgoing(_ text: inout VGOutgoingText, context: VGOutgoingTextContext) {
        guard VGEncryptionSettings.enabled.value else {
            return
        }
        let account = context.account.id.gg
        let key = VGEncryptionModule.peerKey(context.peerId)
        guard VGEncryptionSettings.autoEncrypts(account: account, peerKey: key), let secret = VGEncryptionKeychain.shared.secret(account: account, peerKey: key) else {
            return
        }
        if text.text.isEmpty || VGEncryptionCrypto.isEnvelope(text.text) {
            return
        }
        guard let envelope = try? VGEncryptionCrypto.encrypt(text.text, password: secret.password, salt: secret.salt) else {
            VGLog.warning("encryption", "could not encrypt an outgoing message")
            return
        }
        text.text = envelope
        text.entities = []
    }

    // MARK: Display

    /// The decrypted text of `text` in the chat, or nil when it is not an envelope or nothing opens it.
    static func decrypted(_ text: String, account: VGAccountID, peerId: PeerId) -> String? {
        guard VGEncryptionSettings.enabled.value, VGEncryptionCrypto.isEnvelope(text) else {
            return nil
        }
        let secret = VGEncryptionModule.secret(account: account, peerId: peerId)
        let cacheKey = "\(account.rawValue).\(peerId.toInt64()).\(secret?.password.hashValue ?? 0)." + text
        if let cached = VGEncryptionDisplayCache.shared.value(for: cacheKey) {
            return cached
        }
        var result: String?
        if let secret {
            result = try? VGEncryptionCrypto.decrypt(text, password: secret.password)
        }
        if result == nil && VGEncryptionSettings.darkgramDefault.value {
            result = try? VGEncryptionCrypto.decrypt(text, password: VGEncryptionCrypto.darkgramDefaultPassword)
        }
        VGEncryptionDisplayCache.shared.set(result, for: cacheKey)
        return result
    }

    private static func displayText(_ attributed: NSAttributedString, message: Message, accountId: VGAccountID) -> NSAttributedString {
        guard VGEncryptionSettings.enabled.value, attributed.length > 0 else {
            return attributed
        }
        let text = attributed.string
        guard VGEncryptionCrypto.isEnvelope(text) else {
            return attributed
        }
        let attributes = attributed.attributes(at: 0, effectiveRange: nil)
        if let plain = VGEncryptionModule.decrypted(text, account: accountId, peerId: message.id.peerId) {
            return NSAttributedString(string: "🔓 " + plain, attributes: attributes)
        }
        return NSAttributedString(string: "🔒 " + VGStrings.Encryption.Message.locked, attributes: attributes)
    }

    private static func previewText(_ row: VGChatListRowContext) -> NSAttributedString? {
        guard VGEncryptionSettings.enabled.value, let message = row.messages.last else {
            return nil
        }
        let text = message.text
        guard !text.isEmpty, VGEncryptionCrypto.isEnvelope(text) else {
            return nil
        }
        let shown: String
        if let plain = VGEncryptionModule.decrypted(text, account: row.context.account.id.gg, peerId: message.id.peerId) {
            shown = "🔓 " + plain.replacingOccurrences(of: "\n", with: " ")
        } else {
            shown = "🔒 " + VGStrings.Encryption.Message.locked
        }
        let fontSize = row.context.sharedContext.currentPresentationData.with { $0 }.listsFontSize.itemListBaseFontSize
        return NSAttributedString(string: shown, font: Font.regular(floor(fontSize * 15.0 / 17.0)), textColor: row.theme.chatList.messageTextColor)
    }

    // MARK: Profile menu

    private static func menuIcon(_ name: String) -> (PresentationTheme) -> UIImage? {
        return { theme in
            return generateTintedImage(image: UIImage(bundleImageName: name), color: theme.contextMenu.primaryColor)
        }
    }

    private static func peerMenuItems(_ info: VGPeerInfoContext) -> [ContextMenuItem] {
        guard VGEncryptionSettings.enabled.value, !info.isSettings else {
            return []
        }
        let chatPeer = info.chatPeer ?? info.peer
        let context = info.context
        if chatPeer.id == context.account.peerId {
            return []
        }
        let account = context.account.id.gg
        let key = VGEncryptionModule.peerKey(chatPeer.id)
        let hasPassword = VGEncryptionKeychain.shared.secret(account: account, peerKey: key) != nil
        let controller = info.controller
        var items: [ContextMenuItem] = []
        items.append(.action(ContextMenuActionItem(text: hasPassword ? VGStrings.Encryption.Profile.changePassword : VGStrings.Encryption.Profile.setPassword, icon: VGEncryptionModule.menuIcon("Chat/Context Menu/Lock"), action: { [weak controller] _, f in
            f(.default)
            VGEncryptionModule.promptPassword(context: context, peerKey: key, present: { prompt in
                controller?.present(prompt, in: .window(.root))
            })
        })))
        if hasPassword {
            let isAuto = VGEncryptionSettings.autoEncrypts(account: account, peerKey: key)
            items.append(.action(ContextMenuActionItem(text: isAuto ? VGStrings.Encryption.Profile.autoOff : VGStrings.Encryption.Profile.autoOn, icon: VGEncryptionModule.menuIcon(isAuto ? "Chat/Context Menu/Clear" : "Chat/Context Menu/Check"), action: { [weak controller] _, f in
                f(.default)
                VGEncryptionSettings.setAutoEncrypts(!isAuto, account: account, peerKey: key)
                let text = !isAuto ? VGStrings.Encryption.Toast.autoOn : VGStrings.Encryption.Toast.autoOff
                let presentationData = context.sharedContext.currentPresentationData.with { $0 }
                controller?.present(UndoOverlayController(presentationData: presentationData, content: .info(title: nil, text: text, timeout: nil, customUndoText: nil), elevatedLayout: false, action: { _ in return false }), in: .current)
            })))
            items.append(.action(ContextMenuActionItem(text: VGStrings.Encryption.Profile.removePassword, textColor: .destructive, icon: { theme in
                return generateTintedImage(image: UIImage(bundleImageName: "Chat/Context Menu/Delete"), color: theme.contextMenu.destructiveColor)
            }, action: { _, f in
                f(.default)
                VGEncryptionKeychain.shared.setPassword(nil, account: account, peerKey: key)
                VGEncryptionSettings.setAutoEncrypts(false, account: account, peerKey: key)
            })))
        }
        return items
    }

    static func promptPassword(context: AccountContext, peerKey: Int64, present: @escaping (ViewController) -> Void, completion: (() -> Void)? = nil) {
        let account = context.account.id.gg
        let prompt = promptController(context: context, text: VGStrings.Encryption.Prompt.title, subtitle: VGStrings.Encryption.Prompt.subtitle, value: nil, placeholder: VGStrings.Encryption.Prompt.placeholder, characterLimit: 128, apply: { value in
            guard let value else {
                return
            }
            let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty {
                return
            }
            if VGEncryptionKeychain.shared.setPassword(trimmed, account: account, peerKey: peerKey) {
                completion?()
            }
        })
        present(prompt)
    }

    // MARK: Send button menu

    private static func sendMenuItems(_ menu: VGSendMenuContext) -> [ContextMenuItem] {
        guard VGEncryptionSettings.enabled.value else {
            return []
        }
        let text = menu.inputText.string
        if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || VGEncryptionCrypto.isEnvelope(text) {
            return []
        }
        let context = menu.context
        let account = context.account.id.gg
        let key = VGEncryptionModule.peerKey(menu.peerId)
        let replaceInput = menu.replaceInput
        let dismiss = menu.dismiss
        let present = menu.present
        return [.action(ContextMenuActionItem(text: VGStrings.Encryption.Send.encrypt, icon: VGEncryptionModule.menuIcon("Chat/Context Menu/Lock"), action: { _, _ in
            dismiss()
            let encryptInput: () -> Void = {
                guard let secret = VGEncryptionKeychain.shared.secret(account: account, peerKey: key), let envelope = try? VGEncryptionCrypto.encrypt(text, password: secret.password, salt: secret.salt) else {
                    return
                }
                replaceInput(NSAttributedString(string: envelope))
            }
            if VGEncryptionKeychain.shared.secret(account: account, peerKey: key) != nil {
                encryptInput()
            } else {
                VGEncryptionModule.promptPassword(context: context, peerKey: key, present: present, completion: encryptInput)
            }
        }))]
    }
}
