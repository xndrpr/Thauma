import Foundation
import Observation
import ThaumaCore
import ThaumaUI

struct OpenAIEndpoint: Codable, Identifiable, Hashable {
    var id = UUID()
    var name: String
    var baseURL: String

    var keychainAccount: String { "openai:\(id.uuidString)" }

    static let presets: [OpenAIEndpoint] = [
        OpenAIEndpoint(name: "OpenAI", baseURL: "https://api.openai.com/v1"),
        OpenAIEndpoint(name: "OpenRouter", baseURL: "https://openrouter.ai/api/v1"),
        OpenAIEndpoint(name: "LM Studio", baseURL: "http://localhost:1234/v1"),
    ]
}

/// Provider configuration. Non-secret settings live in UserDefaults; API keys only in Keychain.
/// Key text fields edit a draft that is written to Keychain on Save and then cleared.
@MainActor
@Observable
final class ProviderSettings {
    var browsers = WebBrowser.Catalog()
    var browserID = UserDefaults.standard.string(forKey: WebBrowser.preferenceKey) ?? ""
    var shortcutCatalog: [ShortcutTool]?
    var shortcutError: String?
    var enabledShortcuts = UserDefaults.standard.data(forKey: "enabledShortcuts")
        .flatMap { try? JSONDecoder().decode([ShortcutTool].self, from: $0) } ?? []
    var codexSignedIn: Bool?
    var codexFast = (UserDefaults.standard.object(forKey: "codexFast") as? Bool) ?? UserDefaults.standard.bool(forKey: "computerCodexFast")
    var ollamaURL: String
    /// "brave" (official API, key in Keychain), "searxng" (self-hosted, JSON API) or
    /// "duckduckgo" (keyless, but it blocks automated queries often).
    var searchEngine: String
    var searxngURL: String
    var braveKeyDraft = ""
    private(set) var hasBraveKey: Bool
    static let braveAccount = "brave-search"
    var endpoints: [OpenAIEndpoint]
    var anthropicKeyDraft = ""
    var endpointKeyDrafts: [UUID: String] = [:]
    private(set) var hasAnthropicKey: Bool
    private(set) var endpointsWithKeys: Set<UUID>
    var saveError: String?

    static let anthropicAccount = "anthropic"
    private static let ollamaKey = "ollamaURL"
    private static let searchEngineKey = "searchEngine"
    private static let searxngKey = "searxngURL"
    private static let endpointsKey = "openAIEndpoints"

    init() {
        let defaults = UserDefaults.standard
        ollamaURL = defaults.string(forKey: Self.ollamaKey) ?? "http://127.0.0.1:11434"
        searchEngine = defaults.string(forKey: Self.searchEngineKey) ?? "duckduckgo"
        searxngURL = defaults.string(forKey: Self.searxngKey) ?? "http://127.0.0.1:8888"
        let saved = defaults.data(forKey: Self.endpointsKey)
            .flatMap { try? JSONDecoder().decode([OpenAIEndpoint].self, from: $0) } ?? []
        endpoints = saved
        hasAnthropicKey = Keychain.read(Self.anthropicAccount) != nil
        hasBraveKey = Keychain.read(Self.braveAccount) != nil
        endpointsWithKeys = Set(saved.filter { Keychain.read($0.keychainAccount) != nil }.map(\.id))
    }

    func webSearchEngine() -> any WebSearchEngine {
        if searchEngine == "brave" {
            guard let key = Keychain.read(Self.braveAccount) else { return UnconfiguredSearch() }
            return BraveSearch(apiKey: key)
        }
        if searchEngine == "searxng", let url = URL(string: searxngURL.trimmingCharacters(in: .whitespaces)), url.scheme != nil {
            return SearXNGSearch(baseURL: url)
        }
        return DuckDuckGoSearch()
    }

    func providers() -> [any Provider] {
        var list: [any Provider] = [OllamaProvider(baseURL: URL(string: ollamaURL) ?? URL(string: "http://127.0.0.1:11434")!)]
        if CodexProvider.executable != nil { list.append(CodexProvider(fast: codexFast)) }
        if let key = Keychain.read(Self.anthropicAccount) {
            list.append(AnthropicProvider(apiKey: key))
        }
        for endpoint in endpoints {
            guard let url = URL(string: endpoint.baseURL.trimmingCharacters(in: .whitespaces)), url.scheme != nil else { continue }
            list.append(OpenAICompatibleProvider(endpointID: endpoint.id.uuidString, name: endpoint.name,
                                                 baseURL: url, apiKey: Keychain.read(endpoint.keychainAccount)))
        }
        return list
    }

    /// Persists settings and any typed keys. Returns false (with `saveError`) on a Keychain failure.
    @discardableResult
    func save() -> Bool {
        saveError = nil
        let defaults = UserDefaults.standard
        defaults.set(browserID, forKey: WebBrowser.preferenceKey)
        defaults.set(try? JSONEncoder().encode(enabledShortcuts), forKey: "enabledShortcuts")
        defaults.set(codexFast, forKey: "codexFast")
        defaults.set(ollamaURL, forKey: Self.ollamaKey)
        defaults.set(searchEngine, forKey: Self.searchEngineKey)
        defaults.set(searxngURL, forKey: Self.searxngKey)
        defaults.set(try? JSONEncoder().encode(endpoints), forKey: Self.endpointsKey)
        do {
            let anthropic = anthropicKeyDraft.trimmingCharacters(in: .whitespacesAndNewlines)
            if !anthropic.isEmpty {
                try Keychain.write(anthropic, for: Self.anthropicAccount)
                anthropicKeyDraft = ""
                hasAnthropicKey = true
            }
            let brave = braveKeyDraft.trimmingCharacters(in: .whitespacesAndNewlines)
            if !brave.isEmpty {
                try Keychain.write(brave, for: Self.braveAccount)
                braveKeyDraft = ""
                hasBraveKey = true
            }
            for (id, draft) in endpointKeyDrafts {
                let key = draft.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !key.isEmpty, let endpoint = endpoints.first(where: { $0.id == id }) else { continue }
                try Keychain.write(key, for: endpoint.keychainAccount)
                endpointsWithKeys.insert(id)
            }
            endpointKeyDrafts = [:]
            return true
        } catch {
            saveError = error.localizedDescription
            return false
        }
    }

    func removeBraveKey() {
        Keychain.delete(Self.braveAccount)
        hasBraveKey = false
    }

    func removeAnthropicKey() {
        Keychain.delete(Self.anthropicAccount)
        hasAnthropicKey = false
    }

    func addEndpoint(_ preset: OpenAIEndpoint) {
        endpoints.append(OpenAIEndpoint(name: preset.name, baseURL: preset.baseURL))
    }

    func removeEndpoint(_ endpoint: OpenAIEndpoint) {
        Keychain.delete(endpoint.keychainAccount)
        endpoints.removeAll { $0.id == endpoint.id }
        endpointsWithKeys.remove(endpoint.id)
        endpointKeyDrafts[endpoint.id] = nil
    }

    func keyDraft(for id: UUID) -> String { endpointKeyDrafts[id] ?? "" }
    func setKeyDraft(_ value: String, for id: UUID) { endpointKeyDrafts[id] = value }
    func hasKey(_ id: UUID) -> Bool { endpointsWithKeys.contains(id) }
}

/// Selected engine needs a key that isn't saved yet: fail with a clear message, never fall back silently.
struct UnconfiguredSearch: WebSearchEngine {
    let name = "Brave Search"
    func search(_ query: String, limit: Int) async throws -> [SearchResult] {
        throw ProviderError.server("Add your Brave Search API key in Settings → Web Search.")
    }
}
