import Foundation
import XCTest

final class VGMigrationsTests: XCTestCase {
    private var directory: VGTestDirectory!
    private var suiteName: String!
    private var legacyStore: UserDefaults!

    override func setUp() {
        super.setUp()
        VGTestSettings.touchAll()
        self.directory = VGTestDirectory()
        VGSettingsStore.shared.resetForTesting(environment: self.directory.environment())
        VGMigrations.resetForTesting()
        self.suiteName = "VGCoreTests.legacy.\(UUID().uuidString)"
        self.legacyStore = UserDefaults(suiteName: self.suiteName)
    }

    override func tearDown() {
        VGMigrations.resetForTesting()
        self.legacyStore.removePersistentDomain(forName: self.suiteName)
        VGSettingsStore.shared.flushSynchronously()
        VGSettingsStore.shared.resetForTesting(environment: nil)
        self.directory.remove()
        super.tearDown()
    }

    private var legacy: VGLegacyDefaults {
        return VGLegacyDefaults(stores: [self.legacyStore])
    }

    func testGlobalMigrationRunsOnceAndIsRemembered() {
        self.legacyStore.set(true, forKey: "GhostMode.hideReadReceipts")
        var runs = 0
        VGMigrations.registerGlobal(id: "test.v1") { legacy in
            runs += 1
            if let value = legacy.bool("GhostMode.hideReadReceipts") {
                VGTestSettings.toggle.set(value)
                legacy.removeLegacyKey("GhostMode.hideReadReceipts")
            }
        }
        VGMigrations.runPending(legacy: self.legacy)
        XCTAssertEqual(runs, 1)
        XCTAssertTrue(VGTestSettings.toggle.value)
        XCTAssertNil(self.legacyStore.object(forKey: "GhostMode.hideReadReceipts"))

        VGMigrations.runPending(legacy: self.legacy)
        XCTAssertEqual(runs, 1)

        // The flag survives a relaunch.
        VGSettingsStore.shared.flushSynchronously()
        VGSettingsStore.shared.resetForTesting(environment: self.directory.environment())
        VGMigrations.runPending(legacy: self.legacy)
        XCTAssertEqual(runs, 1)
        XCTAssertTrue(VGMigrations.completedGlobal.value.contains("test.v1"))
    }

    func testMigrationsDoNotRunInExtensions() {
        VGSettingsStore.shared.resetForTesting(environment: self.directory.environment(process: .share))
        var runs = 0
        VGMigrations.registerGlobal(id: "test.extension") { _ in
            runs += 1
        }
        VGMigrations.runPending(legacy: self.legacy)
        XCTAssertEqual(runs, 0)
    }

    func testAccountMigrationRunsPerAccount() {
        let first = VGAccountID(rawValue: 11)
        let second = VGAccountID(rawValue: 12)
        VGSettingsStore.shared.registerAccount(first, basePath: self.directory.makeDirectory("a11"))
        var seen: [VGAccountID] = []
        VGMigrations.registerAccount(id: "test.account.v1") { _, account in
            seen.append(account)
            VGTestSettings.accountToggle.set(true, for: account)
        }
        VGMigrations.runPending(legacy: self.legacy)
        XCTAssertEqual(seen, [first])
        XCTAssertTrue(VGTestSettings.accountToggle.value(for: first))

        VGSettingsStore.shared.registerAccount(second, basePath: self.directory.makeDirectory("a12"))
        VGMigrations.runPendingAccountMigrations(for: second, legacy: self.legacy)
        XCTAssertEqual(seen, [first, second])

        VGMigrations.runPending(legacy: self.legacy)
        XCTAssertEqual(seen, [first, second])
    }

    func testAccountPeerMigrationRunsOnceThePeerIsKnown() {
        let account = VGAccountID(rawValue: 21)
        let peer = VGLegacyKeys.peerKey(fromLegacyInt64: 777000)
        VGSettingsStore.shared.registerAccount(account, basePath: self.directory.makeDirectory("a21"))
        var seen: [(VGAccountID, VGPeerKey)] = []
        VGMigrations.registerAccountPeer(id: "test.accountPeer.v1") { _, account, peer in
            seen.append((account, peer))
            VGTestSettings.accountToggle.set(true, for: account)
        }

        // The peer is not known yet: nothing runs and nothing is marked done.
        VGMigrations.runPending(legacy: self.legacy)
        XCTAssertTrue(seen.isEmpty)
        XCTAssertFalse(VGMigrations.completedAccount.value(for: account).contains("test.accountPeer.v1"))

        VGMigrations.accountPeerDidLoad(account, peer: peer)
        XCTAssertEqual(seen.count, 1)
        XCTAssertEqual(seen.first?.0, account)
        XCTAssertEqual(seen.first?.1, peer)
        XCTAssertTrue(VGTestSettings.accountToggle.value(for: account))

        // Once per account: neither a restart of the account nor the global pass run it again.
        VGMigrations.accountPeerDidLoad(account, peer: peer)
        VGMigrations.runPending(legacy: self.legacy)
        XCTAssertEqual(seen.count, 1)
        XCTAssertTrue(VGMigrations.completedAccount.value(for: account).contains("test.accountPeer.v1"))
    }

    func testAccountPeerMigrationOfAKnownPeerRunsFromTheGlobalPass() {
        let account = VGAccountID(rawValue: 22)
        let peer = VGLegacyKeys.peerKey(fromLegacyInt64: 777001)
        VGSettingsStore.shared.registerAccount(account, basePath: self.directory.makeDirectory("a22"))
        VGMigrations.accountPeerDidLoad(account, peer: peer)
        var runs = 0
        VGMigrations.registerAccountPeer(id: "test.accountPeer.late") { _, _, _ in
            runs += 1
        }
        VGMigrations.runPending(legacy: self.legacy)
        XCTAssertEqual(runs, 1)
    }

    func testLegacyDefaultsTypedReaders() {
        self.legacyStore.set(true, forKey: "b")
        self.legacyStore.set("1", forKey: "bs")
        self.legacyStore.set(42, forKey: "i")
        self.legacyStore.set("43", forKey: "is")
        self.legacyStore.set(1.5, forKey: "d")
        self.legacyStore.set("text", forKey: "s")
        self.legacyStore.set(Data([1, 2]), forKey: "data")
        self.legacyStore.set(["a", "b"], forKey: "sa")
        self.legacyStore.set(["a", 1] as [Any], forKey: "mixed")

        let legacy = self.legacy
        XCTAssertEqual(legacy.bool("b"), true)
        XCTAssertEqual(legacy.bool("bs"), true)
        XCTAssertEqual(legacy.int("i"), 42)
        XCTAssertEqual(legacy.int("is"), 43)
        XCTAssertEqual(legacy.double("d"), 1.5)
        XCTAssertEqual(legacy.string("s"), "text")
        XCTAssertNil(legacy.string("i"))
        XCTAssertEqual(legacy.data("data"), Data([1, 2]))
        XCTAssertEqual(legacy.stringArray("sa"), ["a", "b"])
        XCTAssertNil(legacy.stringArray("mixed"))
        XCTAssertNil(legacy.bool("absent"))
    }

    func testLegacyAccountProfileKey() {
        XCTAssertEqual(VGLegacyDefaults.sanitizedAccountText(VGAccountID(rawValue: 123)), "AccountRecordId_rawValue__123_")
        XCTAssertEqual(VGLegacyDefaults.sanitizedAccountText(VGAccountID(rawValue: -5)), "AccountRecordId_rawValue___5_")

        let profile: [String: Any] = ["GhostMode.isEnabled": true]
        self.legacyStore.set(profile, forKey: "GG.accountConfigs.snapshots.vengram.AccountRecordId_rawValue__123_")
        let loaded = self.legacy.legacyAccountProfile(for: VGAccountID(rawValue: 123))
        XCTAssertEqual(loaded?["GhostMode.isEnabled"] as? Bool, true)
        XCTAssertNil(self.legacy.legacyAccountProfile(for: VGAccountID(rawValue: 124)))
    }

    /// With the old profiles on, the shared keys belong to the active account only.
    func testLegacyAccountValue() {
        let active = VGAccountID(rawValue: 123)
        let other = VGAccountID(rawValue: 124)
        let otherWithProfile = VGAccountID(rawValue: 125)
        self.legacyStore.set("777", forKey: "GG.hyperlinkSpoof.targetId")
        self.legacyStore.set(["GG.hyperlinkSpoof.targetId": "555"], forKey: "GG.accountConfigs.snapshots.vengram.AccountRecordId_rawValue__123_")
        self.legacyStore.set(["GhostMode.isEnabled": true], forKey: "GG.accountConfigs.snapshots.vengram.AccountRecordId_rawValue__125_")

        // Profiles off: everybody has the shared value.
        XCTAssertEqual(self.legacy.legacyAccountValue("GG.hyperlinkSpoof.targetId", for: active) as? String, "777")
        XCTAssertEqual(self.legacy.legacyAccountValue("GG.hyperlinkSpoof.targetId", for: other) as? String, "777")

        self.legacyStore.set(true, forKey: "GG.accountConfigs.enabled.vengram")
        self.legacyStore.set("AccountRecordId_rawValue__123_", forKey: "GG.accountConfigs.activeAccountId.vengram")
        // The active account: the live shared value, not its older profile.
        XCTAssertEqual(self.legacy.legacyAccountValue("GG.hyperlinkSpoof.targetId", for: active) as? String, "777")
        // Others: their profile only.
        XCTAssertNil(self.legacy.legacyAccountValue("GG.hyperlinkSpoof.targetId", for: other))
        XCTAssertNil(self.legacy.legacyAccountValue("GG.hyperlinkSpoof.targetId", for: otherWithProfile))
        XCTAssertEqual(self.legacy.legacyAccountValue("GhostMode.isEnabled", for: otherWithProfile) as? Bool, true)
    }
}
