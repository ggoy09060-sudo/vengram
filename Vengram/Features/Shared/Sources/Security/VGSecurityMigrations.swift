import Foundation
import VGCore

/// The old client's keys of the «Безопасность» zone → the new settings. App process only; registered
/// from `VGSecurityShared.register()`, i.e. before the feature modules, so the Misc master switch is
/// still there when the screenshot setting is read (W2-3 removes it in its own migration).
///
/// Not moved on purpose: the double bottom (`GG.fb.*`), session import and the session backup (not
/// ported, owner 2026-10-22); «collapse accounts in Settings» (removed, owner 2026-10-27). The old
/// shared `secretFolderId` (`SGSimpleSettings`, per-account profiles off) is moved only when the
/// device has one account: folder ids are per account, and with several the old key could not say
/// which account it meant (moving it to every account is exactly the old bug of a random folder
/// becoming «secret»). With the profiles on, each account takes its own value (`migrateAccount`).
enum VGSecurityMigrations {
    static func register() {
        VGMigrations.registerGlobal(id: "security.v1") { legacy in
            VGSecurityMigrations.migrateGlobal(legacy)
        }
        VGMigrations.registerAccount(id: "security.account.v1") { legacy, account in
            VGSecurityMigrations.migrateAccount(legacy, account: account)
        }
        // «Сворачивать аккаунты в Настройках» was removed (owner, 2026-10-27): its switch and the
        // collapsed state of builds ≤ 186 go too.
        VGMigrations.registerGlobal(id: "security.accounts.collapse.removed.v1") { legacy in
            VGRetiredSettings.remove(keys: ["security.accounts.collapsible", "security.accounts.collapsed"])
            legacy.removeLegacyKey("GG.fontCustomization.settingsAccountsCollapsed")
        }
    }

    private static func migrateGlobal(_ legacy: VGLegacyDefaults) {
        if let value = legacy.bool("chatProtectionEnabled") {
            VGSecuritySharedSettings.chatLockEnabled.set(value)
            legacy.removeLegacyKey("chatProtectionEnabled")
        }
        if let value = legacy.string("chatProtectionTargetMode") {
            VGSecuritySharedSettings.chatLockAllChats.set(value == "all")
            legacy.removeLegacyKey("chatProtectionTargetMode")
        }
        if let value = legacy.bool("sensitiveChatsAutolockEnabled") {
            VGSecuritySettings.chatLockAutolock.set(value)
            legacy.removeLegacyKey("sensitiveChatsAutolockEnabled")
        }
        if let value = legacy.int("sensitiveChatsAutolockTimeout") {
            VGSecuritySettings.chatLockAutolockTimeout.set(VGSecurityMigrations.nearestTimeout(value))
            legacy.removeLegacyKey("sensitiveChatsAutolockTimeout")
        }
        if let value = legacy.bool("accountSwitchAuthEnabled") {
            VGSecuritySettings.accountSwitchAuth.set(value)
            legacy.removeLegacyKey("accountSwitchAuthEnabled")
        }
        // The old «Прочее» master gated every Misc switch; only both on meant «on». The master key
        // itself belongs to W2-3's migration and is left in place.
        if let value = legacy.bool("MiscSettings.screenshotPrivacyMode") {
            let master = legacy.bool("MiscSettings.isEnabled") ?? false
            VGSecuritySettings.screenshotPrivacy.set(value && master)
            legacy.removeLegacyKey("MiscSettings.screenshotPrivacyMode")
        }
        if let value = legacy.bool("GG.fontCustomization.showChatListAccountSwitcher") {
            VGSecuritySettings.accountsHeaderButton.set(value)
            legacy.removeLegacyKey("GG.fontCustomization.showChatListAccountSwitcher")
        }
    }

    /// The chosen chats were a list of `PeerId.toInt64()` strings; a user's peer id is the same in every
    /// account. With the old per-account profiles off every account takes the shared values — the
    /// secret folder only when the device has one account (folder ids are an account's own); with them
    /// on the shared keys are the active account's live values and any other account takes its own
    /// profile only (`legacyAccountValue`). The shared keys stay until every account has run this.
    private static func migrateAccount(_ legacy: VGLegacyDefaults, account: VGAccountID) {
        let raw = legacy.legacyAccountValue("chatProtectionSelectedChats", for: account) as? [String]
        if let raw, !raw.isEmpty {
            var keys = Set<VGPeerKey>()
            for text in raw {
                if let value = Int64(text) {
                    keys.insert(VGLegacyKeys.peerKey(fromLegacyInt64: value))
                }
            }
            if !keys.isEmpty {
                VGSecuritySharedSettings.chatLockPeers.set(keys, for: account)
            }
        }
        if legacy.legacyAccountProfilesEnabled || VGLegacyAccounts.isSingleAccount {
            if let folderId = legacy.legacyAccountValue("secretFolderId", for: account) as? NSNumber, folderId.int32Value != 0 {
                VGSecuritySettings.secretFolderId.set(folderId.int32Value, for: account)
            }
        }
    }

    private static func nearestTimeout(_ seconds: Int) -> String {
        let allowed = [0, 15, 30, 60, 300]
        var best = 0
        for value in allowed where value <= max(0, seconds) {
            best = value
        }
        return "\(best)"
    }
}
