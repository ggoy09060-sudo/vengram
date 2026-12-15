import Foundation
import SwiftSignalKit
import XCTest

/// Settings used only by these tests. Declared once: a second declaration of a key asserts.
enum VGTestSettings {
    static let toggle = VGSetting<Bool>("test.toggle", default: false)
    static let counter = VGSetting<Int>("test.counter", default: 7)
    static let title = VGSetting<String>("test.title", default: "")
    static let optionalText = VGSetting<String?>("test.optionalText", default: nil)
    static let list = VGSetting<[String]>("test.list", default: [])
    static let peers = VGSetting<Set<VGPeerKey>>("test.peers", default: [])
    static let shared = VGSetting<Bool>("test.sharedFlag", default: false, scope: .appGroup, flags: [.extensions])
    static let secret = VGSetting<String>("test.secret", default: "", flags: [.noExport])
    static let restart = VGSetting<Bool>("test.restart", default: false, flags: [.requiresRestart])
    static let exceptions = VGAccountSetting<[String]>("test.exceptions", default: [])
    static let accountToggle = VGAccountSetting<Bool>("test.accountToggle", default: false)
    static let accountSecret = VGAccountSetting<String>("test.accountSecret", default: "", flags: [.noExport])

    static func touchAll() {
        let _ = VGTestSettings.toggle
        let _ = VGTestSettings.counter
        let _ = VGTestSettings.title
        let _ = VGTestSettings.optionalText
        let _ = VGTestSettings.list
        let _ = VGTestSettings.peers
        let _ = VGTestSettings.shared
        let _ = VGTestSettings.secret
        let _ = VGTestSettings.restart
        let _ = VGTestSettings.exceptions
        let _ = VGTestSettings.accountToggle
        let _ = VGTestSettings.accountSecret
    }
}

final class VGSettingsStoreTests: XCTestCase {
    private var directory: VGTestDirectory!

    override func setUp() {
        super.setUp()
        VGTestSettings.touchAll()
        self.directory = VGTestDirectory()
        VGSettingsStore.shared.resetForTesting(environment: self.directory.environment())
    }

    override func tearDown() {
        VGSettingsStore.shared.flushSynchronously()
        VGSettingsStore.shared.resetForTesting(environment: nil)
        self.directory.remove()
        self.directory = nil
        super.tearDown()
    }

    private func reload(process: VGProcessKind = .app) {
        VGSettingsStore.shared.flushSynchronously()
        VGSettingsStore.shared.resetForTesting(environment: self.directory.environment(process: process))
    }

    // MARK: - Values and signals

    func testDefaultSetResetAndIsDefault() {
        XCTAssertEqual(VGTestSettings.counter.value, 7)
        XCTAssertTrue(VGTestSettings.counter.isDefault)

        VGTestSettings.counter.set(42)
        XCTAssertEqual(VGTestSettings.counter.value, 42)
        XCTAssertFalse(VGTestSettings.counter.isDefault)

        VGTestSettings.counter.reset()
        XCTAssertEqual(VGTestSettings.counter.value, 7)
        XCTAssertTrue(VGTestSettings.counter.isDefault)
    }

    func testOptionalAndCollectionValues() {
        VGTestSettings.optionalText.set("a")
        VGTestSettings.list.set(["x", "y"])
        let peer = VGPeerKey(namespace: 2, id: 1234567890)!
        VGTestSettings.peers.set([peer])
        self.reload()
        XCTAssertEqual(VGTestSettings.optionalText.value, "a")
        XCTAssertEqual(VGTestSettings.list.value, ["x", "y"])
        XCTAssertEqual(VGTestSettings.peers.value, [peer])

        VGTestSettings.optionalText.set(nil)
        self.reload()
        XCTAssertNil(VGTestSettings.optionalText.value)
    }

    func testSignalDeliversCurrentValueThenDistinctChanges() {
        VGTestSettings.counter.set(1)
        let recorder = VGSignalRecorder(VGTestSettings.counter.signal)
        VGTestSettings.counter.set(2)
        VGTestSettings.counter.set(2)
        VGTestSettings.counter.set(3)
        VGTestSettings.counter.set(1)
        XCTAssertEqual(recorder.values, [1, 2, 3, 1])
        recorder.dispose()
        VGTestSettings.counter.set(9)
        XCTAssertEqual(recorder.values, [1, 2, 3, 1])
    }

    func testRevisionGrowsOnEveryChange() {
        let recorder = VGSignalRecorder(VGSettingsStore.shared.revision)
        XCTAssertEqual(recorder.values.count, 1)
        VGTestSettings.toggle.set(true)
        VGTestSettings.toggle.set(true)
        VGTestSettings.title.set("x")
        let values = recorder.values
        XCTAssertEqual(values.count, 3)
        XCTAssertTrue(values[1] > values[0] && values[2] > values[1])
        recorder.dispose()
    }

    // MARK: - Files

    func testGlobalValueIsWrittenAndReloaded() {
        VGTestSettings.title.set("hello")
        VGSettingsStore.shared.flushSynchronously()
        let stored = self.directory.storedValues(self.directory.globalFilePath)
        XCTAssertEqual(stored?["test.title"] as? String, "hello")

        VGSettingsStore.shared.resetForTesting(environment: nil)
        XCTAssertEqual(VGTestSettings.title.value, "")
        VGSettingsStore.shared.resetForTesting(environment: self.directory.environment())
        XCTAssertEqual(VGTestSettings.title.value, "hello")
    }

    func testDefaultValuesAreNotWritten() {
        VGTestSettings.toggle.set(true)
        VGSettingsStore.shared.flushSynchronously()
        XCTAssertEqual(self.directory.storedValues(self.directory.globalFilePath)?["test.toggle"] as? Bool, true)

        VGTestSettings.toggle.set(false)
        VGSettingsStore.shared.flushSynchronously()
        let stored = self.directory.storedValues(self.directory.globalFilePath)
        XCTAssertNotNil(stored)
        XCTAssertNil(stored?["test.toggle"])
    }

    func testUnknownKeysSurviveRewrite() {
        self.directory.writeFile(self.directory.globalFilePath, "{\"version\":1,\"values\":{\"future.feature\":{\"a\":[1,2]},\"test.counter\":11}}")
        self.reload()
        XCTAssertEqual(VGTestSettings.counter.value, 11)

        VGTestSettings.counter.set(12)
        VGSettingsStore.shared.flushSynchronously()
        let stored = self.directory.storedValues(self.directory.globalFilePath)
        XCTAssertEqual(stored?["test.counter"] as? Int, 12)
        let future = stored?["future.feature"] as? [String: Any]
        XCTAssertEqual(future?["a"] as? [Int], [1, 2])
    }

    func testWritesAreCoalesced() {
        for value in 0 ..< 50 {
            VGTestSettings.counter.set(100 + value)
        }
        // Nothing is on disk before the coalescing delay.
        XCTAssertNil(self.directory.storedValues(self.directory.globalFilePath))

        let written = self.expectation(description: "coalesced write")
        DispatchQueue.main.asyncAfter(deadline: .now() + VGSettingsStore.coalescingDelay + 0.5) {
            written.fulfill()
        }
        self.wait(for: [written], timeout: 5.0)
        VGSettingsStore.shared.flushSynchronously()
        XCTAssertEqual(self.directory.storedValues(self.directory.globalFilePath)?["test.counter"] as? Int, 149)
    }

    func testFlushWritesWithoutWaitingForTheDelay() {
        VGTestSettings.counter.set(5)
        VGSettingsStore.shared.flush()
        VGSettingsStore.shared.flushSynchronously()
        XCTAssertEqual(self.directory.storedValues(self.directory.globalFilePath)?["test.counter"] as? Int, 5)
    }

    func testAppGroupScopeGoesToSharedFile() {
        VGTestSettings.shared.set(true)
        VGSettingsStore.shared.flushSynchronously()
        XCTAssertEqual(self.directory.storedValues(self.directory.sharedFilePath)?["test.sharedFlag"] as? Bool, true)
        XCTAssertNil(self.directory.storedValues(self.directory.globalFilePath)?["test.sharedFlag"])
    }

    func testExtensionReadsOnlyTheSharedFile() {
        VGTestSettings.shared.set(true)
        VGTestSettings.title.set("app only")
        self.reload(process: .notificationService)
        XCTAssertTrue(VGTestSettings.shared.value)
        XCTAssertEqual(VGTestSettings.title.value, "")
    }

    /// iOS keeps the notification service's process between pushes while the app changes the files:
    /// the extension reads them again on the next push (shared.json and the push account's file).
    func testExtensionReadsChangedFilesAgain() {
        let account = VGAccountID(rawValue: 303)
        let basePath = self.directory.makeDirectory("telegram-data", "account-303")
        let accountFile = VGSettingsStore.accountFilePath(basePath: basePath)
        VGSettingsStore.shared.registerAccount(account, basePath: basePath)
        VGTestSettings.shared.set(true)
        VGTestSettings.accountToggle.set(true, for: account)
        self.reload(process: .notificationService)
        VGSettingsStore.shared.registerAccount(account, basePath: basePath)
        XCTAssertTrue(VGTestSettings.shared.value)
        XCTAssertTrue(VGTestSettings.accountToggle.value(for: account))

        let recorder = VGSignalRecorder(VGTestSettings.shared.signal)
        self.directory.writeFile(self.directory.sharedFilePath, "{\"version\":1,\"values\":{}}")
        self.directory.writeFile(accountFile, "{\"version\":1,\"values\":{}}")
        VGSettingsStore.shared.reloadFromDisk()
        XCTAssertFalse(VGTestSettings.shared.value)
        XCTAssertFalse(VGTestSettings.accountToggle.value(for: account))
        XCTAssertEqual(recorder.values, [true, false])
        recorder.dispose()

        // The next push registers the account again: its file is read again too.
        self.directory.writeFile(accountFile, "{\"version\":1,\"values\":{\"test.accountToggle\":true}}")
        VGSettingsStore.shared.registerAccount(account, basePath: basePath)
        XCTAssertTrue(VGTestSettings.accountToggle.value(for: account))
        // Extensions still never write.
        XCTAssertEqual(self.directory.storedValues(accountFile)?["test.accountToggle"] as? Bool, true)
    }

    /// In the app memory is the truth (it may hold changes not written yet): no reload.
    func testAppDoesNotReloadFromDisk() {
        VGTestSettings.shared.set(true)
        self.directory.writeFile(self.directory.sharedFilePath, "{\"version\":1,\"values\":{}}")
        VGSettingsStore.shared.reloadFromDisk()
        XCTAssertTrue(VGTestSettings.shared.value)
    }

    func testDamagedFileIsMovedAsideAndDefaultsAreUsed() {
        self.directory.writeFile(self.directory.globalFilePath, "{not json")
        self.reload()
        XCTAssertEqual(VGTestSettings.counter.value, 7)
        XCTAssertTrue(FileManager.default.fileExists(atPath: self.directory.globalFilePath + ".damaged"))

        VGTestSettings.counter.set(8)
        VGSettingsStore.shared.flushSynchronously()
        XCTAssertEqual(self.directory.storedValues(self.directory.globalFilePath)?["test.counter"] as? Int, 8)
    }

    func testNewerFileFormatIsNeverOverwritten() {
        let text = "{\"version\":2,\"values\":{\"test.counter\":21}}"
        self.directory.writeFile(self.directory.globalFilePath, text)
        self.reload()
        XCTAssertEqual(VGTestSettings.counter.value, 21)
        VGTestSettings.counter.set(22)
        VGSettingsStore.shared.flushSynchronously()
        let data = FileManager.default.contents(atPath: self.directory.globalFilePath)
        XCTAssertEqual(data.map { String(decoding: $0, as: UTF8.self) }, text)
    }

    func testStoredValueOfAnotherTypeReadsTheDefault() {
        self.directory.writeFile(self.directory.globalFilePath, "{\"version\":1,\"values\":{\"test.counter\":\"seven\"}}")
        self.reload()
        XCTAssertEqual(VGTestSettings.counter.value, 7)
    }

    // MARK: - Accounts

    func testAccountValuesAreSeparateAndLiveInTheAccountDirectory() {
        let first = VGAccountID(rawValue: 101)
        let second = VGAccountID(rawValue: -202)
        let firstPath = self.directory.makeDirectory("telegram-data", "account-101")
        let secondPath = self.directory.makeDirectory("telegram-data", "account-202")
        VGSettingsStore.shared.registerAccount(first, basePath: firstPath)
        VGSettingsStore.shared.registerAccount(second, basePath: secondPath)
        XCTAssertEqual(VGSettingsStore.shared.registeredAccounts, [second, first])

        VGTestSettings.exceptions.set(["0:1"], for: first)
        XCTAssertEqual(VGTestSettings.exceptions.value(for: first), ["0:1"])
        XCTAssertEqual(VGTestSettings.exceptions.value(for: second), [])
        XCTAssertTrue(VGTestSettings.exceptions.isDefault(for: second))

        VGSettingsStore.shared.flushSynchronously()
        let firstFile = VGSettingsStore.accountFilePath(basePath: firstPath)
        XCTAssertEqual(self.directory.storedValues(firstFile)?["test.exceptions"] as? [String], ["0:1"])
        XCTAssertNil(self.directory.storedValues(VGSettingsStore.accountFilePath(basePath: secondPath)))
        XCTAssertNil(self.directory.storedValues(self.directory.globalFilePath)?["test.exceptions"])

        VGSettingsStore.shared.unregisterAccount(first)
        XCTAssertEqual(VGTestSettings.exceptions.value(for: first), [])
        VGSettingsStore.shared.registerAccount(first, basePath: firstPath)
        XCTAssertEqual(VGTestSettings.exceptions.value(for: first), ["0:1"])
    }

    func testAccountSignalIsPerAccount() {
        let first = VGAccountID(rawValue: 1)
        let second = VGAccountID(rawValue: 2)
        VGSettingsStore.shared.registerAccount(first, basePath: self.directory.makeDirectory("a1"))
        VGSettingsStore.shared.registerAccount(second, basePath: self.directory.makeDirectory("a2"))
        let recorder = VGSignalRecorder(VGTestSettings.accountToggle.signal(for: first))
        VGTestSettings.accountToggle.set(true, for: second)
        VGTestSettings.accountToggle.set(true, for: first)
        VGTestSettings.accountToggle.set(false, for: first)
        XCTAssertEqual(recorder.values, [false, true, false])
        recorder.dispose()
    }

    func testWriteForUnregisteredAccountIsIgnored() {
        let account = VGAccountID(rawValue: 77)
        VGTestSettings.accountToggle.set(true, for: account)
        XCTAssertFalse(VGTestSettings.accountToggle.value(for: account))
    }

    func testRemovedAccountDirectoryIsNotRecreated() {
        let account = VGAccountID(rawValue: 5)
        let basePath = self.directory.makeDirectory("telegram-data", "account-5")
        VGSettingsStore.shared.registerAccount(account, basePath: basePath)
        VGTestSettings.accountToggle.set(true, for: account)
        try? FileManager.default.removeItem(atPath: basePath)
        VGSettingsStore.shared.unregisterAccount(account)
        VGSettingsStore.shared.flushSynchronously()
        XCTAssertFalse(FileManager.default.fileExists(atPath: basePath))
    }

    // MARK: - Export / import / reset

    func testExportSkipsSecretsAndImportRestores() {
        let account = VGAccountID(rawValue: 9)
        VGSettingsStore.shared.registerAccount(account, basePath: self.directory.makeDirectory("acc9"))
        VGTestSettings.counter.set(33)
        VGTestSettings.title.set("exported")
        VGTestSettings.secret.set("hash")
        VGTestSettings.exceptions.set(["2:5"], for: account)
        VGTestSettings.accountSecret.set("token", for: account)

        let data = VGSettingsStore.shared.exportData(accounts: [account])
        let text = String(decoding: data, as: UTF8.self)
        XCTAssertFalse(text.contains("test.secret"))
        XCTAssertFalse(text.contains("test.accountSecret"))
        XCTAssertTrue(text.contains("test.counter"))

        VGSettingsStore.shared.resetAll(accounts: [account])
        XCTAssertEqual(VGTestSettings.counter.value, 7)
        XCTAssertEqual(VGTestSettings.exceptions.value(for: account), [])
        // Secrets survive "reset all".
        XCTAssertEqual(VGTestSettings.secret.value, "hash")
        XCTAssertEqual(VGTestSettings.accountSecret.value(for: account), "token")

        let diff: VGSettingsImportDiff
        do {
            diff = try VGSettingsStore.shared.importPreview(data)
        } catch {
            XCTFail("import preview failed: \(error)")
            return
        }
        let counterChange = diff.changes.first(where: { $0.key == "test.counter" })
        XCTAssertEqual(counterChange?.oldValue, "7")
        XCTAssertEqual(counterChange?.newValue, "33")
        XCTAssertEqual(counterChange?.scope, .global)
        let accountChange = diff.changes.first(where: { $0.key == "test.exceptions" })
        XCTAssertEqual(accountChange?.account, account)
        XCTAssertEqual(accountChange?.scope, .account)
        XCTAssertNil(diff.changes.first(where: { $0.key == "test.toggle" }), "unchanged values are not in the diff")

        VGSettingsStore.shared.applyImport(diff)
        XCTAssertEqual(VGTestSettings.counter.value, 33)
        XCTAssertEqual(VGTestSettings.title.value, "exported")
        XCTAssertEqual(VGTestSettings.exceptions.value(for: account), ["2:5"])
    }

    func testImportBumpsRevisionOnce() {
        VGTestSettings.counter.set(1)
        VGTestSettings.title.set("a")
        let data = VGSettingsStore.shared.exportData(accounts: [])
        VGSettingsStore.shared.resetAll(accounts: [])
        let diff = try? VGSettingsStore.shared.importPreview(data)
        XCTAssertEqual(diff?.changes.count, 2)
        let recorder = VGSignalRecorder(VGSettingsStore.shared.revision)
        if let diff = diff {
            VGSettingsStore.shared.applyImport(diff)
        }
        XCTAssertEqual(recorder.values.count, 2)
        recorder.dispose()
    }

    func testImportRejectsForeignAndNewerFiles() {
        XCTAssertThrowsError(try VGSettingsStore.shared.importPreview(Data("not json".utf8))) { error in
            XCTAssertEqual(error as? VGSettingsImportError, .invalidFormat)
        }
        XCTAssertThrowsError(try VGSettingsStore.shared.importPreview(Data("{\"format\":\"other\",\"version\":1}".utf8))) { error in
            XCTAssertEqual(error as? VGSettingsImportError, .invalidFormat)
        }
        XCTAssertThrowsError(try VGSettingsStore.shared.importPreview(Data("{\"format\":\"vengram.settings\",\"version\":2}".utf8))) { error in
            XCTAssertEqual(error as? VGSettingsImportError, .unsupportedVersion(2))
        }
    }

    func testImportSortsOutUnknownSecretAndMistypedKeys() {
        let text = """
        {"format":"vengram.settings","version":1,
         "global":{"test.counter":"many","test.secret":"stolen","nobody.knows":1,"test.toggle":true},
         "appGroup":{},"accounts":{}}
        """
        guard let diff = try? VGSettingsStore.shared.importPreview(Data(text.utf8)) else {
            XCTFail("import preview failed")
            return
        }
        XCTAssertEqual(diff.unknownKeys, ["nobody.knows"])
        XCTAssertEqual(diff.skippedKeys, ["test.counter", "test.secret"])
        XCTAssertEqual(diff.changes.map { $0.key }, ["test.toggle"])
        VGSettingsStore.shared.applyImport(diff)
        XCTAssertEqual(VGTestSettings.secret.value, "")
        XCTAssertTrue(VGTestSettings.toggle.value)
    }

    func testImportMapsTheOnlyAccountSection() {
        let here = VGAccountID(rawValue: 1000)
        VGSettingsStore.shared.registerAccount(here, basePath: self.directory.makeDirectory("acc1000"))
        let text = """
        {"format":"vengram.settings","version":1,"global":{},"appGroup":{},
         "accounts":{"555":{"test.accountToggle":true}}}
        """
        guard let diff = try? VGSettingsStore.shared.importPreview(Data(text.utf8)) else {
            XCTFail("import preview failed")
            return
        }
        XCTAssertEqual(diff.unmatchedAccounts, [])
        XCTAssertEqual(diff.changes.first?.account, here)

        let other = VGAccountID(rawValue: 2000)
        VGSettingsStore.shared.registerAccount(other, basePath: self.directory.makeDirectory("acc2000"))
        guard let ambiguous = try? VGSettingsStore.shared.importPreview(Data(text.utf8)) else {
            XCTFail("import preview failed")
            return
        }
        XCTAssertEqual(ambiguous.unmatchedAccounts, [VGAccountID(rawValue: 555)])
        guard let mapped = try? VGSettingsStore.shared.importPreview(Data(text.utf8), accountMapping: [VGAccountID(rawValue: 555): other]) else {
            XCTFail("import preview failed")
            return
        }
        XCTAssertEqual(mapped.changes.first?.account, other)
    }

    // MARK: - Registry

    func testRegistryKnowsDeclaredSettings() {
        let _ = VGLocalization.languageOverride
        let keys = VGSettingsStore.shared.registeredKeys
        XCTAssertTrue(keys.contains("test.toggle"))
        XCTAssertTrue(keys.contains("test.exceptions"))
        XCTAssertTrue(keys.contains("core.language"))
        XCTAssertTrue(VGTestSettings.restart.flags.contains(.requiresRestart))
        XCTAssertEqual(VGTestSettings.shared.scope, .appGroup)
    }

    #if DEBUG
    func testUnreadSettingsAreReported() {
        let _ = VGTestSettings.toggle.value
        let unread = VGSettingsStore.shared.debugUnreadKeys()
        XCTAssertFalse(unread.contains("test.toggle"))
        XCTAssertTrue(unread.contains("test.restart"), "declared, shown in a menu, never read: a dead toggle")
    }
    #endif

    func testKeyValidation() {
        XCTAssertTrue(VGSettingsStore.isValidKey("ghostMode.hideReadReceipts"))
        XCTAssertTrue(VGSettingsStore.isValidKey("a.b.c2"))
        XCTAssertFalse(VGSettingsStore.isValidKey("ghostMode"))
        XCTAssertFalse(VGSettingsStore.isValidKey("GhostMode.x"))
        XCTAssertFalse(VGSettingsStore.isValidKey("ghost-mode.x"))
        XCTAssertFalse(VGSettingsStore.isValidKey("ghostMode..x"))
        XCTAssertFalse(VGSettingsStore.isValidKey("ghostMode.x "))
    }

    func testReadIsCheap() {
        VGTestSettings.toggle.set(true)
        let iterations = 1_000_000
        var count = 0
        let start = CFAbsoluteTimeGetCurrent()
        for _ in 0 ..< iterations {
            if VGTestSettings.toggle.value {
                count += 1
            }
        }
        let perRead = (CFAbsoluteTimeGetCurrent() - start) / Double(iterations)
        XCTAssertEqual(count, iterations)
        // Generous bound for unoptimized test builds; the target in release is tens of nanoseconds.
        XCTAssertLessThan(perRead, 2.0e-6)
    }
}
