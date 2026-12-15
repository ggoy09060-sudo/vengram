import Foundation
import Security
import SwiftSignalKit
import VGCore

/// Settings of «ИИ». The key is in the Keychain (`VGAIKeychain`), never in exported settings.
public enum VGAISettings {
    public static let enabled = VGSetting<Bool>("ai.enabled", default: false)
    /// Base URL of an OpenAI-compatible API (…/v1). `/chat/completions` is appended.
    public static let endpoint = VGSetting<String>("ai.endpoint", default: "https://api.openai.com/v1")
    public static let model = VGSetting<String>("ai.model", default: "gpt-4o-mini")
    /// Hosts the user agreed to send chat text to (asked once per host).
    static let consentedHosts = VGSetting<[String]>("ai.consentedHosts", default: [], flags: [.noExport])

    static func declare() {
        let _ = VGAISettings.enabled
        let _ = VGAISettings.endpoint
        let _ = VGAISettings.model
        let _ = VGAISettings.consentedHosts
    }
}

/// Ready-made services: an endpoint and a sensible model. Any other OpenAI-compatible server works too.
struct VGAIPreset {
    let id: String
    let title: String
    let endpoint: String
    let model: String

    static let all: [VGAIPreset] = [
        VGAIPreset(id: "openai", title: "OpenAI", endpoint: "https://api.openai.com/v1", model: "gpt-4o-mini"),
        VGAIPreset(id: "openrouter", title: "OpenRouter", endpoint: "https://openrouter.ai/api/v1", model: "openai/gpt-4o-mini"),
        VGAIPreset(id: "groq", title: "Groq", endpoint: "https://api.groq.com/openai/v1", model: "llama-3.3-70b-versatile"),
        VGAIPreset(id: "deepseek", title: "DeepSeek", endpoint: "https://api.deepseek.com/v1", model: "deepseek-chat"),
        VGAIPreset(id: "gemini", title: "Google Gemini", endpoint: "https://generativelanguage.googleapis.com/v1beta/openai", model: "gemini-2.5-flash"),
        VGAIPreset(id: "xai", title: "xAI Grok", endpoint: "https://api.x.ai/v1", model: "grok-3-mini"),
        VGAIPreset(id: "anthropic", title: "Anthropic Claude", endpoint: "https://api.anthropic.com/v1", model: "claude-haiku-4-5")
    ]
}

/// The API key, in the Keychain (this device only).
enum VGAIKeychain {
    private static let service = "org.vengram.ai"
    private static let account = "apiKey"
    private static let lock = NSLock()
    private static var cached: String??

    static var key: String? {
        VGAIKeychain.lock.lock()
        if let cached = VGAIKeychain.cached {
            VGAIKeychain.lock.unlock()
            return cached
        }
        VGAIKeychain.lock.unlock()
        var result: AnyObject?
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: VGAIKeychain.service,
            kSecAttrAccount as String: VGAIKeychain.account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var value: String?
        if SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess, let data = result as? Data {
            value = String(data: data, encoding: .utf8)
        }
        VGAIKeychain.lock.lock()
        VGAIKeychain.cached = .some(value)
        VGAIKeychain.lock.unlock()
        return value
    }

    static func setKey(_ key: String?) {
        let base: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: VGAIKeychain.service,
            kSecAttrAccount as String: VGAIKeychain.account
        ]
        SecItemDelete(base as CFDictionary)
        var stored: String?
        if let key, !key.isEmpty {
            var add = base
            add[kSecValueData as String] = Data(key.utf8)
            add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
            if SecItemAdd(add as CFDictionary, nil) == errSecSuccess {
                stored = key
            }
        }
        VGAIKeychain.lock.lock()
        VGAIKeychain.cached = .some(stored)
        VGAIKeychain.lock.unlock()
    }
}

enum VGAIError: Error {
    case notConfigured
    case insecureEndpoint
    case network(String)
    case server(String)
    case empty
}

/// One request to `<endpoint>/chat/completions`. Nothing is sent until the user asks for an AI action.
enum VGAIClient {
    static var isConfigured: Bool {
        return VGAISettings.enabled.value && !(VGAIKeychain.key ?? "").isEmpty && VGAIClient.baseURL() != nil
    }

    static func baseURL() -> URL? {
        var endpoint = VGAISettings.endpoint.value.trimmingCharacters(in: .whitespacesAndNewlines)
        while endpoint.hasSuffix("/") {
            endpoint.removeLast()
        }
        return URL(string: endpoint)
    }

    static var host: String {
        return VGAIClient.baseURL()?.host ?? VGAISettings.endpoint.value
    }

    /// https, or http to this device only: over plain http the key and the text would travel in the clear.
    static func isSecure(_ url: URL) -> Bool {
        guard let scheme = url.scheme?.lowercased(), let host = url.host?.lowercased() else {
            return false
        }
        if scheme == "https" {
            return true
        }
        return scheme == "http" && (host == "localhost" || host == "127.0.0.1" || host == "::1")
    }

    static func complete(system: String, user: String) -> Signal<String, VGAIError> {
        return Signal { subscriber in
            guard VGAISettings.enabled.value, let key = VGAIKeychain.key, !key.isEmpty, let base = VGAIClient.baseURL() else {
                subscriber.putError(.notConfigured)
                return EmptyDisposable
            }
            guard VGAIClient.isSecure(base) else {
                subscriber.putError(.insecureEndpoint)
                return EmptyDisposable
            }
            var request = URLRequest(url: base.appendingPathComponent("chat/completions"))
            request.httpMethod = "POST"
            request.timeoutInterval = 60.0
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
            let body: [String: Any] = [
                "model": VGAISettings.model.value.trimmingCharacters(in: .whitespacesAndNewlines),
                "messages": [
                    ["role": "system", "content": system],
                    ["role": "user", "content": user]
                ],
                "temperature": 0.3
            ]
            request.httpBody = try? JSONSerialization.data(withJSONObject: body)
            let task = URLSession.shared.dataTask(with: request, completionHandler: { data, response, error in
                if let error {
                    subscriber.putError(.network(error.localizedDescription))
                    return
                }
                let status = (response as? HTTPURLResponse)?.statusCode ?? 0
                guard let data, let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
                    subscriber.putError(.server("HTTP \(status)"))
                    return
                }
                if status < 200 || status >= 300 {
                    if let error = object["error"] as? [String: Any], let message = error["message"] as? String {
                        subscriber.putError(.server(message))
                    } else {
                        subscriber.putError(.server("HTTP \(status)"))
                    }
                    return
                }
                guard let choices = object["choices"] as? [[String: Any]], let message = choices.first?["message"] as? [String: Any], let content = message["content"] as? String else {
                    subscriber.putError(.empty)
                    return
                }
                let text = content.trimmingCharacters(in: .whitespacesAndNewlines)
                if text.isEmpty {
                    subscriber.putError(.empty)
                } else {
                    subscriber.putNext(text)
                    subscriber.putCompletion()
                }
            })
            task.resume()
            return ActionDisposable {
                task.cancel()
            }
        }
    }
}

/// What the AI is asked to do. The answer comes in the interface language unless the text is rewritten.
enum VGAIAction {
    case summarize
    case explain
    case replies
    case improve
    case formal
    case friendly

    func prompt(language: String) -> String {
        switch self {
        case .summarize:
            return "Summarize the user's message in 1-3 short sentences. Answer in \(language)."
        case .explain:
            return "Explain the user's message simply: its meaning, context, slang or terms. Answer in \(language)."
        case .replies:
            return "Suggest three short, natural replies to this chat message, each on its own line, numbered. Use the message's language."
        case .improve:
            return "Fix grammar, spelling and punctuation and make the text read naturally, keeping its meaning and language. Reply with the improved text only."
        case .formal:
            return "Rewrite the text in a polite, formal tone, keeping its meaning and language. Reply with the rewritten text only."
        case .friendly:
            return "Rewrite the text in a warm, friendly, casual tone, keeping its meaning and language. Reply with the rewritten text only."
        }
    }
}
