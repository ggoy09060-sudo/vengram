import Foundation
import VGCore
import TelegramCore

/// How many accounts can be signed in at once — the one place that says it. Owner decision
/// 2026-10-22: 100, the same in every place that checks it, with and without Premium, no toggle.
/// Upstream: 3, or 4 with Premium. Every check asks `VGLimitHooks.accountLimit` (see
/// VGHooks/HOOKS.md), so code that needs the limit reads `VGLimitHooks.maximumNumberOfAccounts`
/// (with the point empty it answers upstream's) rather than this constant.
public enum VGAccountLimit {
    public static let maximumNumberOfAccounts: Int = 100

    /// From `VGSecurityShared.register()`. App only: the extensions never add accounts.
    static func register() {
        guard VGCore.environment?.process.isApp ?? false else {
            return
        }
        VGLimitHooks.accountLimit.register({ _ in
            return VGAccountLimit.maximumNumberOfAccounts
        })
    }
}
