import Foundation
import JavaScriptCore
import Postbox
import SwiftSignalKit
import TelegramCore
import VGCore

/// An installed Vengram plugin.
public struct VGPluginInfo: Equatable {
    public let id: String
    public let name: String
    public let version: String
    public let author: String
    public let description: String
    public let isEnabled: Bool
    /// The error of the last load, if the plugin failed to load.
    public let error: String?
}

/// Runs Vengram plugins (AstraGram's plugin format, ported): JavaScript files executed with JavaScriptCore (sideloaded apps cannot load native code).
///
/// A plugin is a `.js` file. Its header comments describe it:
///
///     // @id      reverse
///     // @name    Reverse
///     // @version 1.0
///     // @author  you
///     // @description Reverses messages sent with .rev
///
/// and its code fills the `plugin` object:
///
///     plugin.commands.rev = function (args, chat) { return args.split("").reverse().join("") }
///     plugin.onOutgoing = function (text, chat) { return text }          // the text to send (null: send nothing)
///     plugin.shouldHide = function (message) { return false }            // hide an incoming message
///
/// `chat` and `message` are plain objects (`chat.id`; `message.text`, `message.chatId`, `message.authorId`,
/// `message.id`; ids are Bot API ids). Plugins can call `vengram.log(text)`, `vengram.storage.get(key)` /
/// `vengram.storage.set(key, value)` (kept per plugin) and read `vengram.version`. `astra` and `ayu` are the same
/// object, so AstraGram's plugins run unchanged.
public final class VGPluginManager {
    public static let shared = VGPluginManager()

    private final class LoadedPlugin {
        let id: String
        let context: JSContext
        let plugin: JSValue

        init(id: String, context: JSContext, plugin: JSValue) {
            self.id = id
            self.context = context
            self.plugin = plugin
        }
    }

    private let lock = NSRecursiveLock()
    private var loaded: [LoadedPlugin] = []
    private var infos: [VGPluginInfo] = []
    private let infosPromise = ValuePromise<[VGPluginInfo]>([], ignoreRepeated: true)
    private var hideCache: [String: Bool] = [:]

    private var directory: URL {
        let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return documents.appendingPathComponent("vengram-plugins", isDirectory: true)
    }

    private var enabledIds: Set<String> {
        get {
            return Set(VGPluginSettings.enabledIds.value)
        }
        set {
            VGPluginSettings.enabledIds.set(Array(newValue).sorted())
        }
    }

    /// Plugins switched off at launch because a previous run never came back from them (see `runGuarded`).
    private var hungIds: Set<String> = []

    /// The file that names the plugin being run right now. JavaScriptCore's time limit does not stop everything (a
    /// promise chain that never ends runs in the microtask drain, past the watchdog), so a plugin can hang or crash the
    /// app; the file is written before each call into a plugin and removed after it, and a file still there at the next
    /// launch names the plugin that never returned. It is switched off then, so the app starts again.
    private var runningMarker: URL {
        return self.directory.appendingPathComponent(".running")
    }

    private func runGuarded<T>(_ id: String, _ body: () -> T) -> T {
        try? FileManager.default.createDirectory(at: self.directory, withIntermediateDirectories: true)
        try? Data(id.utf8).write(to: self.runningMarker)
        let result = body()
        try? FileManager.default.removeItem(at: self.runningMarker)
        return result
    }

    /// Switches off the plugin a previous run never returned from (once, at launch).
    private func disableHungPlugin() {
        guard let data = try? Data(contentsOf: self.runningMarker) else {
            return
        }
        try? FileManager.default.removeItem(at: self.runningMarker)
        guard let id = String(data: data, encoding: .utf8), !id.isEmpty else {
            return
        }
        var ids = self.enabledIds
        if ids.remove(id) != nil {
            self.enabledIds = ids
            self.hungIds.insert(id)
        }
    }

    public var plugins: Signal<[VGPluginInfo], NoError> {
        return self.infosPromise.get()
    }

    public var enabledCount: Int {
        self.lock.lock()
        defer { self.lock.unlock() }
        return self.infos.filter { $0.isEnabled && $0.error == nil }.count
    }

    static let storagePrefix = "vengram.plugins.storage."

    private init() {
    }

    private var started = false

    /// Loads the installed plugins. Called once, at the first launch of the root screens.
    public func start() {
        if self.started {
            return
        }
        self.started = true
        self.disableHungPlugin()
        self.reload()
    }

    // MARK: Management

    /// The installed plugin with this id, if there is one.
    public func installed(id: String) -> VGPluginInfo? {
        self.lock.lock()
        defer { self.lock.unlock() }
        return self.infos.first(where: { $0.id == id })
    }

    /// The header (name, author…) a source describes, as `VGPluginInfo` (not installed, not enabled).
    public static func info(of source: String) -> VGPluginInfo? {
        let header = VGPluginManager.parseHeader(source)
        guard let id = header["id"], !id.isEmpty else {
            return nil
        }
        return VGPluginInfo(id: id, name: header["name"] ?? id, version: header["version"] ?? "", author: header["author"] ?? "", description: header["description"] ?? "", isEnabled: false, error: nil)
    }

    /// Installs (or replaces) a plugin from its source. Returns the plugin id, or nil when the source has no `@id`.
    /// A plugin that replaces one with the same id but another author does not get what the old one kept (its storage is
    /// per id, and a stranger's plugin could otherwise take another's id to read it).
    @discardableResult
    public func install(source: String, enable: Bool = true) -> String? {
        let header = VGPluginManager.parseHeader(source)
        guard let id = header["id"], !id.isEmpty, id.range(of: "^[A-Za-z0-9._-]+$", options: .regularExpression) != nil else {
            return nil
        }
        try? FileManager.default.createDirectory(at: self.directory, withIntermediateDirectories: true)
        let url = self.directory.appendingPathComponent(id + ".js")
        if let previousSource = try? String(contentsOf: url, encoding: .utf8) {
            let previousAuthor = VGPluginManager.parseHeader(previousSource)["author"] ?? ""
            if previousAuthor != (header["author"] ?? "") {
                UserDefaults.standard.removeObject(forKey: VGPluginManager.storagePrefix + id)
            }
        }
        self.hungIds.remove(id)
        do {
            try source.write(to: url, atomically: true, encoding: .utf8)
        } catch {
            return nil
        }
        // A plugin installed switched off is switched off even when it replaces an enabled one with the same id.
        var enabled = self.enabledIds
        if enable {
            enabled.insert(id)
        } else {
            enabled.remove(id)
        }
        self.enabledIds = enabled
        self.reload()
        return id
    }

    /// The sources of the installed plugins (for AstraGram backups).
    public func exportSources() -> [String] {
        let files = (try? FileManager.default.contentsOfDirectory(at: self.directory, includingPropertiesForKeys: nil)) ?? []
        return files.filter { $0.pathExtension == "js" }.compactMap { try? String(contentsOf: $0, encoding: .utf8) }
    }

    public func setEnabled(id: String, enabled: Bool) {
        self.hungIds.remove(id)
        var ids = self.enabledIds
        if enabled {
            ids.insert(id)
        } else {
            ids.remove(id)
        }
        self.enabledIds = ids
        self.reload()
    }

    public func remove(id: String) {
        try? FileManager.default.removeItem(at: self.directory.appendingPathComponent(id + ".js"))
        // What the plugin kept goes with it.
        UserDefaults.standard.removeObject(forKey: VGPluginManager.storagePrefix + id)
        var ids = self.enabledIds
        ids.remove(id)
        self.enabledIds = ids
        self.reload()
    }

    public func reload() {
        let files = (try? FileManager.default.contentsOfDirectory(at: self.directory, includingPropertiesForKeys: nil)) ?? []
        let enabledIds = self.enabledIds
        var loaded: [LoadedPlugin] = []
        var infos: [VGPluginInfo] = []
        for url in files.sorted(by: { $0.lastPathComponent < $1.lastPathComponent }) where url.pathExtension == "js" {
            guard let source = try? String(contentsOf: url, encoding: .utf8) else {
                continue
            }
            let header = VGPluginManager.parseHeader(source)
            let id = url.deletingPathExtension().lastPathComponent
            let isEnabled = enabledIds.contains(id)
            var error: String?
            if !isEnabled && self.hungIds.contains(id) {
                error = VGStrings.Plugins.hungError
            }
            if isEnabled {
                switch self.runGuarded(id, { self.load(id: id, source: source) }) {
                case let .success(plugin):
                    loaded.append(plugin)
                case let .failure(loadError):
                    error = loadError.message
                }
            }
            infos.append(VGPluginInfo(id: id, name: header["name"] ?? id, version: header["version"] ?? "", author: header["author"] ?? "", description: header["description"] ?? "", isEnabled: isEnabled, error: error))
        }
        self.lock.lock()
        self.loaded = loaded
        self.infos = infos
        self.hideCache = [:]
        self.lock.unlock()
        self.infosPromise.set(infos)
    }

    // MARK: Loading

    private struct LoadError: Error {
        let message: String
    }

    /// The `@id` of a plugin's source, if it has one.
    public static func pluginId(of source: String) -> String? {
        let id = VGPluginManager.parseHeader(source)["id"]
        return (id?.isEmpty ?? true) ? nil : id
    }

    private static func parseHeader(_ source: String) -> [String: String] {
        var result: [String: String] = [:]
        for line in source.components(separatedBy: .newlines).prefix(40) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            guard trimmed.hasPrefix("//") else {
                continue
            }
            let content = trimmed.dropFirst(2).trimmingCharacters(in: .whitespaces)
            guard content.hasPrefix("@") else {
                continue
            }
            let parts = content.dropFirst().split(separator: " ", maxSplits: 1, omittingEmptySubsequences: true)
            if parts.count == 2 {
                result[String(parts[0]).lowercased()] = String(parts[1]).trimmingCharacters(in: .whitespaces)
            }
        }
        return result
    }

    // JavaScriptCore's Objective-C API is imported with implicitly unwrapped or non-optional types depending on the
    // SDK; these helpers give the same types either way.
    private static func newObject(in context: JSContext) -> JSValue {
        let value: JSValue = JSValue(newObjectIn: context)
        return value
    }

    private static func property(_ value: JSValue, _ name: String) -> JSValue? {
        let result: JSValue? = value.forProperty(name)
        if let result = result, !result.isUndefined, !result.isNull {
            return result
        }
        return nil
    }

    /// Nil when the call threw or was stopped by the time limit: JavaScriptCore then returns `undefined`, not nil, so
    /// the exception the context's handler records is what tells a failed call from one that returned nothing.
    private static func call(_ function: JSValue, _ arguments: [Any]) -> JSValue? {
        let context: JSContext? = function.context
        context?.exception = nil
        let result: JSValue? = function.call(withArguments: arguments)
        if context?.exception != nil {
            context?.exception = nil
            return nil
        }
        return result
    }

    /// The text of a thrown value without running any of its code: a string or number as is, an Error's `message` only
    /// when it is a plain data property holding a string (never a getter, never toString).
    private static func primitiveText(_ value: JSValue) -> String? {
        if value.isString || value.isNumber || value.isBoolean {
            let result: String? = value.toString()
            return result
        }
        guard value.isObject, let context = value.context else {
            return nil
        }
        let read: JSValue? = context.evaluateScript("(function (e) { try { var d = Object.getOwnPropertyDescriptor(e, 'message'); return d && typeof d.value === 'string' ? d.value : null } catch (x) { return null } })")
        guard let reader = read, let message = reader.call(withArguments: [value]), message.isString else {
            return nil
        }
        let result: String? = message.toString()
        return result
    }

    private static func string(_ value: JSValue) -> String? {
        let result: String? = value.toString()
        return result
    }

    private func load(id: String, source: String) -> Result<LoadedPlugin, LoadError> {
        let context: JSContext = JSContext()
        var exceptionText: String?
        context.exceptionHandler = { _, exception in
            // Only a primitive is read: converting a thrown object calls its own toString, which may throw again and
            // re-enter this handler without end (a plugin that crashes the app at every launch).
            if exceptionText == nil {
                exceptionText = "error"
                let exceptionValue: JSValue? = exception
                exceptionText = exceptionValue.flatMap { VGPluginManager.primitiveText($0) } ?? "error"
            }
        }

        let storageKey = VGPluginManager.storagePrefix + id
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""
        let log: @convention(block) (String) -> Void = { text in
            #if DEBUG
            NSLog("[VengramPlugin \(id)] \(text)")
            #endif
        }
        // The storage keeps JSON strings; the JavaScript wrapper below turns them back into values.
        let storageGet: @convention(block) (String) -> String? = { key in
            let values = UserDefaults.standard.dictionary(forKey: storageKey) as? [String: String] ?? [:]
            return values[key]
        }
        let storageSet: @convention(block) (String, String?) -> Void = { key, value in
            var values = UserDefaults.standard.dictionary(forKey: storageKey) as? [String: String] ?? [:]
            if let value = value {
                values[key] = value
            } else {
                values.removeValue(forKey: key)
            }
            UserDefaults.standard.set(values, forKey: storageKey)
        }
        context.setObject(unsafeBitCast(log, to: AnyObject.self), forKeyedSubscript: "__astraLog" as NSString)
        context.setObject(unsafeBitCast(storageGet, to: AnyObject.self), forKeyedSubscript: "__astraStorageGet" as NSString)
        context.setObject(unsafeBitCast(storageSet, to: AnyObject.self), forKeyedSubscript: "__astraStorageSet" as NSString)
        context.setObject(version, forKeyedSubscript: "__astraVersion" as NSString)
        context.evaluateScript("""
        var vengram = {
            version: __astraVersion,
            log: function (text) { __astraLog(String(text)) },
            storage: {
                get: function (key) { var value = __astraStorageGet(String(key)); return value == null ? null : JSON.parse(value) },
                set: function (key, value) { __astraStorageSet(String(key), value === undefined || value === null ? null : JSON.stringify(value)) }
            }
        };
        var astra = vengram;
        var ayu = vengram;
        var plugin = { commands: {} };
        """)

        VGPluginManager.limitExecutionTime(of: context)
        context.evaluateScript(source, withSourceURL: URL(string: "vengram-plugin://\(id).js"))
        if let exceptionText = exceptionText {
            return .failure(LoadError(message: exceptionText))
        }
        guard let plugin = VGPluginManager.property(context.globalObject, "plugin") else {
            return .failure(LoadError(message: "plugin object is missing"))
        }
        context.exceptionHandler = { ctx, exception in
            // Recorded so call() can tell a thrown or timed-out call from one that returned `undefined`.
            ctx?.exception = exception
            let exceptionValue: JSValue? = exception
            #if DEBUG
            NSLog("[VengramPlugin \(id)] error: \(exceptionValue.flatMap { VGPluginManager.primitiveText($0) } ?? "")")
            #else
            let _ = exceptionValue
            #endif
        }
        return .success(LoadedPlugin(id: id, context: context, plugin: plugin))
    }

    // MARK: Time limit

    private typealias SetExecutionTimeLimit = @convention(c) (JSContextGroupRef?, Double, UnsafeRawPointer?, UnsafeMutableRawPointer?) -> Void

    /// JavaScriptCore's watchdog (`JSContextGroupSetExecutionTimeLimit`, not in the public headers, so looked up at run
    /// time): a plugin call that runs longer than the limit is stopped with an exception instead of hanging sending
    /// and the chat list. Without the function nothing changes.
    private static let setExecutionTimeLimit: SetExecutionTimeLimit? = {
        guard let symbol = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "JSContextGroupSetExecutionTimeLimit") else {
            return nil
        }
        return unsafeBitCast(symbol, to: SetExecutionTimeLimit.self)
    }()

    /// Seconds a single call into a plugin may take.
    static let executionTimeLimit: Double = 0.5

    static func limitExecutionTime(of context: JSContext) {
        guard let setExecutionTimeLimit = VGPluginManager.setExecutionTimeLimit else {
            return
        }
        setExecutionTimeLimit(JSContextGetGroup(context.jsGlobalContextRef), VGPluginManager.executionTimeLimit, nil, nil)
    }

    // MARK: Hooks

    private func chatObject(_ peerId: PeerId, in context: JSContext) -> JSValue {
        let chat = VGPluginManager.newObject(in: context)
        chat.setValue(NSNumber(value: vgBotApiId(peerId)), forProperty: "id")
        return chat
    }

    func handleOutgoing(text: String, peerId: PeerId) -> VGPluginOutgoingResult? {
        self.lock.lock()
        defer { self.lock.unlock() }
        if self.loaded.isEmpty {
            return nil
        }

        // A command: ".name arguments" handled by the first plugin that has it.
        if text.hasPrefix(".") {
            let body = text.dropFirst()
            let parts = body.split(separator: " ", maxSplits: 1, omittingEmptySubsequences: false)
            if let name = parts.first.map(String.init), !name.isEmpty {
                let args = parts.count > 1 ? String(parts[1]) : ""
                for loaded in self.loaded {
                    // Only the plugin's own commands: ".toString" or ".constructor" must not reach Object.prototype.
                    guard let commands = VGPluginManager.property(loaded.plugin, "commands"), commands.isObject else {
                        continue
                    }
                    let ownCheck: JSValue? = loaded.context.evaluateScript("(function (o, k) { return Object.prototype.hasOwnProperty.call(o, k); })")
                    guard let isOwn = ownCheck.flatMap({ VGPluginManager.call($0, [commands, name]) }), isOwn.toBool() else {
                        continue
                    }
                    guard let command = VGPluginManager.property(commands, name), command.isObject else {
                        continue
                    }
                    guard let result = self.runGuarded(loaded.id, { VGPluginManager.call(command, [args, self.chatObject(peerId, in: loaded.context)]) }) else {
                        // The command failed (threw or timed out): the user's text goes out as written, not lost.
                        return nil
                    }
                    if result.isString, let resultText = VGPluginManager.string(result), !resultText.isEmpty {
                        return .send(resultText)
                    }
                    return .drop
                }
            }
        }

        var current = text
        var changed = false
        for loaded in self.loaded {
            guard let hook = VGPluginManager.property(loaded.plugin, "onOutgoing"), hook.isObject else {
                continue
            }
            guard let result = self.runGuarded(loaded.id, { VGPluginManager.call(hook, [current, self.chatObject(peerId, in: loaded.context)]) }) else {
                continue
            }
            if result.isNull {
                return .drop
            }
            if result.isString, let resultText = VGPluginManager.string(result) {
                if resultText != current {
                    current = resultText
                    changed = true
                }
            }
        }
        return changed ? .send(current) : nil
    }

    func shouldHide(_ message: Message) -> Bool {
        self.lock.lock()
        defer { self.lock.unlock() }
        if self.loaded.isEmpty {
            return false
        }
        let cacheKey = "\(message.id.peerId.toInt64()):\(message.id.namespace):\(message.id.id):\(message.text.hashValue)"
        if let cached = self.hideCache[cacheKey] {
            return cached
        }
        var hide = false
        for loaded in self.loaded {
            guard let hook = VGPluginManager.property(loaded.plugin, "shouldHide"), hook.isObject else {
                continue
            }
            let object = VGPluginManager.newObject(in: loaded.context)
            object.setValue(message.text, forProperty: "text")
            object.setValue(NSNumber(value: message.id.id), forProperty: "id")
            object.setValue(NSNumber(value: vgBotApiId(message.id.peerId)), forProperty: "chatId")
            if let author = message.author {
                object.setValue(NSNumber(value: vgBotApiId(author.id)), forProperty: "authorId")
            }
            if let result = self.runGuarded(loaded.id, { VGPluginManager.call(hook, [object]) }), result.toBool() {
                hide = true
                break
            }
        }
        if self.hideCache.count > 5000 {
            self.hideCache = [:]
        }
        self.hideCache[cacheKey] = hide
        return hide
    }
}

/// What the plugins made of an outgoing text.
enum VGPluginOutgoingResult {
    case send(String)
    /// Send nothing (a command that only acted, or `onOutgoing` returned null).
    case drop
}

/// The id a chat has in the Bot API (what plugins written for other clients expect): users as is, basic
/// groups negated, channels and supergroups as -100….
func vgBotApiId(_ peerId: PeerId) -> Int64 {
    let id = peerId.id._internalGetInt64Value()
    switch peerId.namespace {
    case Namespaces.Peer.CloudGroup:
        return -id
    case Namespaces.Peer.CloudChannel:
        return -1000000000000 - id
    default:
        return id
    }
}

public enum VGPluginSettings {
    public static let enabledIds = VGSetting<[String]>("plugins.enabledIds", default: [])

    static func declare() {
        let _ = VGPluginSettings.enabledIds
    }
}
