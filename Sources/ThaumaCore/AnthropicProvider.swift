import Foundation
import Synchronization

/// Anthropic Messages API over raw HTTP + SSE (there is no official Swift SDK).
public struct AnthropicProvider: Provider {
    public let id = "anthropic"
    public let displayName = "Anthropic"
    public static let apiVersion = "2026-10-21"
    /// Models that support server-side fallback on a refusal; sent `fallbacks: "default"`.
    static let fallbackModels: Set<String> = [
        "claude-fable-5-2", "claude-fable-5-1", "claude-opus-5-5", "claude-opus-5", "claude-sonnet-5-5",
    ]
    static let fallbackBeta = "server-side-fallback-2026-07-01"

    let apiKey: String
    let baseURL: URL
    private let session: URLSession
    private let capabilities: CapabilityCache

    public init(apiKey: String, baseURL: URL = URL(string: "https://api.anthropic.com")!) {
        self.apiKey = apiKey
        self.baseURL = baseURL
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 300
        session = URLSession(configuration: config)
        capabilities = CapabilityCache()
    }

    // MARK: Models

    public func models() async throws -> [ModelInfo] {
        var all: [ModelInfo] = []
        var after: String?
        repeat {
            var components = URLComponents(url: baseURL.appending(path: "v1/models"), resolvingAgainstBaseURL: false)!
            components.queryItems = [URLQueryItem(name: "limit", value: "100")]
                + (after.map { [URLQueryItem(name: "after_id", value: $0)] } ?? [])
            var request = URLRequest(url: components.url!)
            authorize(&request)
            let (data, response) = try await session.data(for: request)
            try Self.check(response, data)
            let page = try JSONDecoder().decode(ModelsPage.self, from: data)
            for m in page.data {
                let caps = Caps(m.capabilities)
                capabilities.set(caps, for: m.id)
                all.append(ModelInfo(providerID: id, providerName: displayName, name: m.id,
                                     displayName: m.displayName, supportsVision: caps.vision,
                                     effortLevels: caps.effortLevels))
            }
            after = page.hasMore ? page.lastID : nil
        } while after != nil
        return all
    }

    /// Opens the TLS connection early so the first request doesn't pay the handshake.
    public func warmUp(model: String) async {
        var request = URLRequest(url: baseURL.appending(path: "v1/models/\(model)"))
        authorize(&request)
        _ = try? await session.data(for: request)
    }

    // MARK: Streaming

    public func stream(_ request: ChatRequest) -> AsyncThrowingStream<StreamEvent, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    try await run(request, into: continuation)
                    continuation.finish()
                } catch is CancellationError {
                    continuation.finish()
                } catch let error as URLError where error.code == .cancelled {
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    private func run(_ chat: ChatRequest, into continuation: AsyncThrowingStream<StreamEvent, Error>.Continuation) async throws {
        var request = URLRequest(url: baseURL.appending(path: "v1/messages"))
        request.httpMethod = "POST"
        authorize(&request)
        request.setValue("application/json", forHTTPHeaderField: "content-type")
        let useFallbacks = Self.fallbackModels.contains(chat.model)
        if useFallbacks { request.setValue(Self.fallbackBeta, forHTTPHeaderField: "anthropic-beta") }
        let caps = capabilities.get(chat.model) ?? .modern
        request.httpBody = try JSONSerialization.data(withJSONObject: Self.body(chat, caps: caps, fallbacks: useFallbacks))

        let (bytes, response) = try await session.bytes(for: request)
        if (response as? HTTPURLResponse)?.statusCode != 200 {
            var body = Data()
            for try await byte in bytes { body.append(byte) }
            try Self.check(response, body)
        }

        var parser = SSELineParser()
        var searchInputs: [Int: String] = [:]  // server_tool_use blocks by index → partial JSON input
        var stopReason: String?
        var usage = Usage()
        let decoder = JSONDecoder()
        for try await line in bytes.lines {
            try Task.checkCancellation()
            guard let sse = parser.feed(line) else { continue }
            guard let event = try? decoder.decode(Event.self, from: Data(sse.data.utf8)) else { continue }
            switch event.type {
            case "message_start":
                usage.inputTokens = event.message?.usage?.inputTokens
            case "content_block_start":
                switch event.contentBlock?.type {
                case "server_tool_use":
                    searchInputs[event.index ?? -1] = ""
                case "web_search_tool_result":
                    let results = (event.contentBlock?.results ?? []).compactMap { r -> SearchResult? in
                        guard let s = r.url, let url = URL(string: s) else { return nil }
                        return SearchResult(title: r.title ?? url.host() ?? s, url: url, snippet: "")
                    }
                    continuation.yield(.sources(results))
                default:
                    break
                }
            case "content_block_delta":
                switch event.delta?.type {
                case "text_delta": if let t = event.delta?.text, !t.isEmpty { continuation.yield(.text(t)) }
                case "thinking_delta": if let t = event.delta?.thinking, !t.isEmpty { continuation.yield(.thinking(t)) }
                case "input_json_delta":
                    if let i = event.index, searchInputs[i] != nil { searchInputs[i]! += event.delta?.partialJSON ?? "" }
                default: break  // signature_delta, citations_delta
                }
            case "content_block_stop":
                if let i = event.index, let input = searchInputs.removeValue(forKey: i) {
                    continuation.yield(.searching(ToolCall(name: "web_search", arguments: input).string("query") ?? ""))
                }
            case "message_delta":
                if let r = event.delta?.stopReason { stopReason = r }
                if let n = event.usage?.outputTokens { usage.outputTokens = n }
            case "message_stop":
                if stopReason == "refusal" {
                    throw ProviderError.server("Claude declined this request.")
                }
                continuation.yield(.done(usage))
                return
            case "error":
                throw ProviderError.server(event.error?.message ?? "Anthropic API error")
            default:
                break  // ping, content_block_start/stop
            }
        }
    }

    /// Thinking control differs by model generation; map the on/off toggle onto what each accepts:
    /// - on: adaptive (summarized, so there is something to show), or a budget on older models.
    /// - off: omit `thinking` and ask for low effort. Newer models can't turn thinking off at all,
    ///   so low effort is the fastest valid setting; older models simply don't think.
    static func body(_ chat: ChatRequest, caps: Caps, fallbacks: Bool) -> [String: Any] {
        var body: [String: Any] = [
            "model": chat.model,
            "max_tokens": 64_000,
            "stream": true,
            "messages": chat.messages.filter { $0.role == .user || $0.role == .assistant }.map(message),
        ]
        if let system = chat.systemPrompt, !system.isEmpty { body["system"] = system }
        if let effort = chat.effort {
            if caps.adaptive {
                // Current models: thinking is adaptive (it can't be switched off on the newest
                // ones); effort sets how much. Summaries make the reasoning visible.
                body["thinking"] = ["type": "adaptive", "display": "summarized"]
                if caps.lowEffort { body["output_config"] = ["effort": effort == .off ? "low" : effort.rawValue] }
            } else if caps.budget, effort != .off {
                body["thinking"] = ["type": "enabled", "budget_tokens": effort >= .high ? 16_000 : 4_000]
            }
        }
        if fallbacks { body["fallbacks"] = "default" }
        if chat.webSearch {
            body["tools"] = [["type": webSearchToolType(chat.model), "name": "web_search", "max_uses": 3]]
        }
        return body
    }

    /// The dynamic-filtering web search variant needs a current model; older ones take the basic one.
    static func webSearchToolType(_ model: String) -> String {
        let current = ["claude-fable", "claude-mythos", "claude-opus-5", "claude-opus-4-8", "claude-opus-4-7",
                       "claude-opus-4-6", "claude-sonnet-5", "claude-sonnet-4-6"]
        return current.contains { model.hasPrefix($0) } ? "web_search_20260209" : "web_search_20250305"
    }

    static func message(_ m: ChatMessage) -> [String: Any] {
        guard !m.images.isEmpty else { return ["role": m.role.rawValue, "content": m.content] }
        var content: [[String: Any]] = m.images.map { data in
            ["type": "image", "source": ["type": "base64", "media_type": imageMediaType(data),
                                         "data": data.base64EncodedString()]]
        }
        if !m.content.isEmpty { content.append(["type": "text", "text": m.content]) }
        return ["role": m.role.rawValue, "content": content]
    }

    private func authorize(_ request: inout URLRequest) {
        request.setValue(apiKey, forHTTPHeaderField: "x-api-key")
        request.setValue(Self.apiVersion, forHTTPHeaderField: "anthropic-version")
    }

    static func check(_ response: URLResponse, _ data: Data) throws {
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard status != 200 else { return }
        let message = (try? JSONDecoder().decode(Event.self, from: data))?.error?.message
            ?? String(decoding: data, as: UTF8.self)
        if status == 401 { throw ProviderError.http(status: status, message: "Anthropic rejected the API key. Check it in Settings → Providers.") }
        throw ProviderError.http(status: status, message: message)
    }
}

// MARK: Capabilities

extension AnthropicProvider {
    struct Caps: Sendable, Equatable {
        var vision: Bool
        var adaptive: Bool
        var budget: Bool
        var lowEffort: Bool

        var effortLevels: [Effort] {
            if adaptive { return lowEffort ? [.low, .medium, .high, .max] : [.high] }
            return budget ? [.off, .high] : []
        }

        /// Assumed when a model wasn't in the list (e.g. restored from settings before loading).
        static let modern = Caps(vision: true, adaptive: true, budget: false, lowEffort: true)

        init(vision: Bool, adaptive: Bool, budget: Bool, lowEffort: Bool) {
            self.vision = vision; self.adaptive = adaptive; self.budget = budget; self.lowEffort = lowEffort
        }

        init(_ raw: ModelsPage.Model.Capabilities?) {
            guard let raw else { self = .modern; return }
            vision = raw.imageInput?.supported ?? false
            adaptive = raw.thinking?.types?["adaptive"]?.supported ?? false
            budget = raw.thinking?.types?["enabled"]?.supported ?? false
            lowEffort = raw.effort?.low?.supported ?? false
        }
    }

    final class CapabilityCache: Sendable {
        private let storage = Mutex<[String: Caps]>([:])
        func get(_ model: String) -> Caps? { storage.withLock { $0[model] } }
        func set(_ caps: Caps, for model: String) { storage.withLock { $0[model] = caps } }
    }
}

// MARK: Wire format

extension AnthropicProvider {
    struct ModelsPage: Decodable {
        struct Model: Decodable {
            struct Flag: Decodable { let supported: Bool? }
            struct Capabilities: Decodable {
                struct Thinking: Decodable { let types: [String: Flag]? }
                struct Effort: Decodable { let low: Flag? }
                let imageInput: Flag?
                let thinking: Thinking?
                let effort: Effort?
                enum CodingKeys: String, CodingKey { case imageInput = "image_input", thinking, effort }
            }
            let id: String
            let displayName: String?
            let capabilities: Capabilities?
            enum CodingKeys: String, CodingKey { case id, displayName = "display_name", capabilities }
        }
        let data: [Model]
        let hasMore: Bool
        let lastID: String?
        enum CodingKeys: String, CodingKey { case data, hasMore = "has_more", lastID = "last_id" }
    }

    struct Event: Decodable {
        struct Delta: Decodable {
            let type: String?
            let text: String?
            let thinking: String?
            let partialJSON: String?
            let stopReason: String?
            enum CodingKeys: String, CodingKey {
                case type, text, thinking, partialJSON = "partial_json", stopReason = "stop_reason"
            }
        }
        struct ContentBlock: Decodable {
            struct Result: Decodable { let url: String?; let title: String? }
            let type: String?
            /// For web_search_tool_result: a list of results, or an error object (→ nil).
            let results: [Result]?
            enum CodingKeys: String, CodingKey { case type, content }
            init(from decoder: Decoder) throws {
                let c = try decoder.container(keyedBy: CodingKeys.self)
                type = try c.decodeIfPresent(String.self, forKey: .type)
                results = try? c.decodeIfPresent([Result].self, forKey: .content)
            }
        }
        struct EventUsage: Decodable {
            let inputTokens: Int?
            let outputTokens: Int?
            enum CodingKeys: String, CodingKey { case inputTokens = "input_tokens", outputTokens = "output_tokens" }
        }
        struct Message: Decodable { let usage: EventUsage? }
        struct APIError: Decodable { let type: String?; let message: String? }
        let type: String
        let index: Int?
        let contentBlock: ContentBlock?
        let delta: Delta?
        let message: Message?
        let usage: EventUsage?
        let error: APIError?
        enum CodingKeys: String, CodingKey {
            case type, index, contentBlock = "content_block", delta, message, usage, error
        }
    }
}
