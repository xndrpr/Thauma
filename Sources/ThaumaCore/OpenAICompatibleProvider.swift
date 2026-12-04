import Foundation
import Synchronization

/// Any `/chat/completions` endpoint with SSE streaming: OpenAI, OpenRouter, LM Studio, Ollama's
/// `/v1`, vLLM, etc. One instance per configured endpoint.
public struct OpenAICompatibleProvider: Provider {
    public let id: String
    public let displayName: String
    public let baseURL: URL
    let apiKey: String?
    private let session: URLSession
    /// Models whose server rejected `reasoning_effort`; requests to them omit it.
    private let rejectsReasoningEffort = RejectSet()

    final class RejectSet: Sendable {
        private let storage = Mutex<Set<String>>([])
        func contains(_ m: String) -> Bool { storage.withLock { $0.contains(m) } }
        func insert(_ m: String) { _ = storage.withLock { $0.insert(m) } }
    }

    /// - Parameters:
    ///   - endpointID: stable id of the configured endpoint (models are namespaced by it).
    ///   - baseURL: up to and including the version segment, e.g. `https://api.openai.com/v1`.
    public init(endpointID: String, name: String, baseURL: URL, apiKey: String?) {
        id = "openai:\(endpointID)"
        displayName = name
        self.baseURL = baseURL
        self.apiKey = apiKey?.isEmpty == true ? nil : apiKey
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 300
        session = URLSession(configuration: config)
    }

    // Endpoints like OpenAI list embedding/audio/image models too; keep chat-capable ones.
    static let nonChat = ["embed", "tts", "whisper", "dall-e", "moderation", "transcribe", "audio",
                          "realtime", "image", "search", "davinci", "babbage", "sora"]

    public func models() async throws -> [ModelInfo] {
        var request = URLRequest(url: baseURL.appending(path: "models"))
        request.timeoutInterval = 10
        authorize(&request)
        let (data, response) = try await session.data(for: request)
        try check(response, data)
        let list = try JSONDecoder().decode(ModelList.self, from: data)
        return list.data
            .map(\.id)
            .filter { id in !Self.nonChat.contains { id.lowercased().contains($0) } }
            .sorted()
            // Thinking control is attempted via reasoning_effort (see body(_:)); servers that don't
            // support it are detected on first use and fall back to sending nothing.
            .map { ModelInfo(providerID: self.id, providerName: displayName, name: $0, effortLevels: [.off, .low, .medium, .high]) }
    }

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
                } catch let error as URLError where error.code == .cannotConnectToHost {
                    continuation.finish(throwing: ProviderError.unreachable(
                        provider: displayName, hint: "Nothing is listening at \(baseURL.absoluteString)."))
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    private func run(_ chat: ChatRequest, into continuation: AsyncThrowingStream<StreamEvent, Error>.Continuation) async throws {
        var useEffort = !rejectsReasoningEffort.contains(chat.model)
        var attempt = 0
        var bytes: URLSession.AsyncBytes
        while true {
            attempt += 1
            var request = URLRequest(url: baseURL.appending(path: "chat/completions"))
            request.httpMethod = "POST"
            authorize(&request)
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try JSONSerialization.data(withJSONObject: Self.body(chat, reasoningEffort: useEffort))

            let response: URLResponse
            (bytes, response) = try await session.bytes(for: request)
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            if status == 200 { break }
            var body = Data()
            for try await byte in bytes { body.append(byte) }
            // A server that doesn't know reasoning_effort (or this model can't take it): retry without.
            if useEffort, attempt == 1, (400...422).contains(status), Self.body(chat, reasoningEffort: true)["reasoning_effort"] != nil {
                rejectsReasoningEffort.insert(chat.model)
                useEffort = false
                continue
            }
            try check(response, body)
        }

        var parser = SSELineParser()
        var usage: Usage?
        var pendingCalls = ToolCallAccumulator()
        let decoder = JSONDecoder()
        for try await line in bytes.lines {
            try Task.checkCancellation()
            guard let sse = parser.feed(line) else { continue }
            if sse.data == "[DONE]" { break }
            guard let chunk = try? decoder.decode(Chunk.self, from: Data(sse.data.utf8)) else { continue }
            if let message = chunk.error?.message { throw ProviderError.server(message) }
            if let delta = chunk.choices?.first?.delta {
                // Reasoning field name varies: DeepSeek/LM Studio use reasoning_content, OpenRouter/Ollama use reasoning.
                if let r = delta.reasoningContent ?? delta.reasoning, !r.isEmpty { continuation.yield(.thinking(r)) }
                if let t = delta.content, !t.isEmpty { continuation.yield(.text(t)) }
                for part in delta.toolCalls ?? [] { pendingCalls.add(part) }
            }
            if let u = chunk.usage {
                usage = Usage(inputTokens: u.promptTokens, outputTokens: u.completionTokens)
            }
        }
        for call in pendingCalls.calls { continuation.yield(.toolCall(call)) }
        continuation.yield(.done(usage))
    }

    /// Streamed tool calls arrive in pieces keyed by `index`: the id and name once, the JSON
    /// arguments as string fragments.
    struct ToolCallAccumulator {
        private var parts: [Int: (id: String?, name: String, args: String)] = [:]

        mutating func add(_ d: Chunk.Choice.Delta.ToolCallDelta) {
            var p = parts[d.index ?? 0] ?? (nil, "", "")
            if let id = d.id { p.id = id }
            if let n = d.function?.name { p.name += n }
            if let a = d.function?.arguments { p.args += a }
            parts[d.index ?? 0] = p
        }

        var calls: [ToolCall] {
            parts.sorted { $0.key < $1.key }.compactMap { _, p in
                p.name.isEmpty ? nil : ToolCall(id: p.id ?? UUID().uuidString, name: p.name, arguments: p.args.isEmpty ? "{}" : p.args)
            }
        }
    }

    /// Thinking off → `reasoning_effort: "none"` (honoured by Ollama, OpenAI's newer reasoning
    /// models and others); thinking on → server default. Sent only when the toggle applies.
    static func body(_ chat: ChatRequest, reasoningEffort: Bool = true) -> [String: Any] {
        var messages: [[String: Any]] = []
        if let system = chat.systemPrompt, !system.isEmpty {
            messages.append(["role": "system", "content": system])
        }
        for m in chat.messages {
            if !m.toolCalls.isEmpty {
                messages.append(["role": "assistant", "content": m.content.isEmpty ? NSNull() : m.content as Any,
                                 "tool_calls": m.toolCalls.map {
                                     ["id": $0.id, "type": "function", "function": ["name": $0.name, "arguments": $0.arguments]]
                                 }])
            } else if m.role == .tool {
                messages.append(["role": "tool", "tool_call_id": m.toolCallID ?? "", "content": m.content])
            } else if m.images.isEmpty {
                messages.append(["role": m.role.rawValue, "content": m.content])
            } else {
                var parts: [[String: Any]] = [["type": "text", "text": m.content]]
                parts += m.images.map { data in
                    ["type": "image_url",
                     "image_url": ["url": "data:\(imageMediaType(data));base64,\(data.base64EncodedString())"]]
                }
                messages.append(["role": m.role.rawValue, "content": parts])
            }
        }
        var body: [String: Any] = [
            "model": chat.model,
            "messages": messages,
            "stream": true,
            "stream_options": ["include_usage": true],
        ]
        if reasoningEffort, let effort = chat.effort {
            body["reasoning_effort"] = switch effort {
            case .off: "none"
            case .low: "low"
            case .medium: "medium"
            case .high, .xhigh, .max: "high"
            }
        }
        if chat.webSearch { body["tools"] = WebSearchTool.functionSpecs }
        return body
    }

    private func authorize(_ request: inout URLRequest) {
        if let apiKey { request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization") }
    }

    private func check(_ response: URLResponse, _ data: Data) throws {
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard status != 200 else { return }
        let message = (try? JSONDecoder().decode(Chunk.self, from: data))?.error?.message
            ?? String(decoding: data.prefix(500), as: UTF8.self)
        if status == 401 {
            throw ProviderError.http(status: status, message: "\(displayName) rejected the API key. Check it in Settings → Providers.")
        }
        throw ProviderError.http(status: status, message: "\(displayName): \(message)")
    }
}

extension OpenAICompatibleProvider {
    struct ModelList: Decodable {
        struct Model: Decodable { let id: String }
        let data: [Model]
    }

    struct Chunk: Decodable {
        struct Choice: Decodable {
            struct Delta: Decodable {
                struct ToolCallDelta: Decodable {
                    struct Function: Decodable { let name: String?; let arguments: String? }
                    let index: Int?
                    let id: String?
                    let function: Function?
                }
                let content: String?
                let reasoning: String?
                let reasoningContent: String?
                let toolCalls: [ToolCallDelta]?
                enum CodingKeys: String, CodingKey {
                    case content, reasoning, reasoningContent = "reasoning_content", toolCalls = "tool_calls"
                }
            }
            let delta: Delta?
        }
        struct ChunkUsage: Decodable {
            let promptTokens: Int?
            let completionTokens: Int?
            enum CodingKeys: String, CodingKey { case promptTokens = "prompt_tokens", completionTokens = "completion_tokens" }
        }
        struct APIError: Decodable { let message: String? }
        let choices: [Choice]?
        let usage: ChunkUsage?
        let error: APIError?
    }
}
