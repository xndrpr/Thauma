import Foundation

/// Ollama's native API: `/api/chat` streams NDJSON, one JSON object per line.
public struct OllamaProvider: Provider {
    public let id = "ollama"
    public let displayName = "Ollama"
    public let baseURL: URL
    /// How long Ollama keeps the model in memory after a request. Default Ollama behaviour is 5
    /// minutes, after which the next first token pays a multi-second reload.
    public var keepAlive = "30m"
    private let session: URLSession

    public init(baseURL: URL = URL(string: "http://127.0.0.1:11434")!) {
        self.baseURL = baseURL
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 600  // idle time between bytes; big local models can load slowly
        config.waitsForConnectivity = false
        session = URLSession(configuration: config)
    }

    /// Cheap liveness probe used for auto-detection.
    public func isRunning() async -> Bool {
        var request = URLRequest(url: baseURL.appending(path: "api/version"))
        request.timeoutInterval = 0.5
        guard let (_, response) = try? await session.data(for: request) else { return false }
        return (response as? HTTPURLResponse)?.statusCode == 200
    }

    public func models() async throws -> [ModelInfo] {
        let data = try await get("api/tags")
        let tags = try JSONDecoder().decode(Tags.self, from: data)
        let sorted = tags.models.sorted { $0.modifiedAt > $1.modifiedAt }
        return await withTaskGroup(of: (Int, [String]).self) { group in
            for (i, model) in sorted.enumerated() {
                group.addTask { (i, await self.capabilities(model.name)) }
            }
            var vision = Array(repeating: [String](), count: sorted.count)
            for await (i, v) in group { vision[i] = v }
            return sorted.enumerated().map { i, m in
                ModelInfo(providerID: id, providerName: displayName, name: m.name,
                          supportsVision: vision[i].contains("vision"),
                          effortLevels: Self.effortLevels(model: m.name, thinking: vision[i].contains("thinking")))
            }
        }
    }

    private func capabilities(_ model: String) async -> [String] {
        var request = URLRequest(url: baseURL.appending(path: "api/show"))
        request.httpMethod = "POST"
        request.httpBody = try? JSONEncoder().encode(["model": model])
        guard let (data, _) = try? await session.data(for: request),
              let show = try? JSONDecoder().decode(Show.self, from: data) else { return [] }
        return show.capabilities ?? []
    }

    /// Loads the model into memory (an empty /api/generate does exactly that) and refreshes its
    /// keep-alive. Called when the panel opens, so loading overlaps with typing.
    public func warmUp(model: String) async {
        var request = URLRequest(url: baseURL.appending(path: "api/generate"))
        request.httpMethod = "POST"
        request.timeoutInterval = 120
        request.httpBody = try? JSONEncoder().encode(["model": model, "keep_alive": keepAlive])
        _ = try? await session.data(for: request)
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
                        provider: displayName, hint: "Start it with `ollama serve` or open the Ollama app."))
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    private func run(_ chat: ChatRequest, into continuation: AsyncThrowingStream<StreamEvent, Error>.Continuation) async throws {
        var request = URLRequest(url: baseURL.appending(path: "api/chat"))
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: Self.body(chat, keepAlive: keepAlive))

        let (bytes, response) = try await session.bytes(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard status == 200 else {
            var body = Data()
            for try await byte in bytes { body.append(byte) }
            let message = (try? JSONDecoder().decode(Chunk.self, from: body))?.error
                ?? String(decoding: body, as: UTF8.self)
            throw ProviderError.http(status: status, message: message)
        }

        let decoder = JSONDecoder()
        // `lines` yields as soon as each newline arrives; Ollama ends every chunk with one. No buffering.
        for try await line in bytes.lines {
            try Task.checkCancellation()
            guard !line.isEmpty else { continue }
            guard let chunk = try? decoder.decode(Chunk.self, from: Data(line.utf8)) else {
                throw ProviderError.malformedResponse
            }
            for event in try chunk.events() { continuation.yield(event) }
            // Tool calls carry arbitrary JSON arguments; parse those lines generically.
            if line.contains("\"tool_calls\"") {
                for call in Self.toolCalls(inLine: line) { continuation.yield(.toolCall(call)) }
            }
            if chunk.done == true { return }
        }
    }

    private func get(_ path: String) async throws -> Data {
        do {
            let (data, response) = try await session.data(from: baseURL.appending(path: path))
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            guard status == 200 else { throw ProviderError.http(status: status, message: String(decoding: data, as: UTF8.self)) }
            return data
        } catch let error as URLError where error.code == .cannotConnectToHost {
            throw ProviderError.unreachable(provider: displayName, hint: "Start it with `ollama serve`.")
        }
    }
}

// MARK: Wire format

extension OllamaProvider {
    static func body(_ request: ChatRequest, keepAlive: String? = nil) -> [String: Any] {
        var messages: [[String: Any]] = []
        if let system = request.systemPrompt, !system.isEmpty {
            messages.append(["role": "system", "content": system])
        }
        for m in request.messages {
            var msg: [String: Any] = ["role": m.role.rawValue, "content": m.content]
            if !m.images.isEmpty { msg["images"] = m.images.map { $0.base64EncodedString() } }
            if let thinking = m.thinking, !thinking.isEmpty { msg["thinking"] = thinking }
            if !m.toolCalls.isEmpty {
                msg["tool_calls"] = m.toolCalls.map { call -> [String: Any] in
                    let args = (try? JSONSerialization.jsonObject(with: Data(call.arguments.utf8))) ?? [:]
                    return ["function": ["name": call.name, "arguments": args]]
                }
            }
            if let name = m.toolName { msg["tool_name"] = name }
            messages.append(msg)
        }
        var body: [String: Any] = ["model": request.model, "messages": messages, "stream": true]
        if let effort = request.effort { body["think"] = Think(effort: effort, model: request.model).json }
        if let keepAlive { body["keep_alive"] = keepAlive }
        if request.webSearch { body["tools"] = WebSearchTool.functionSpecs }
        var options: [String: Any] = [:]
        if let t = request.temperature { options["temperature"] = t }
        if let n = request.maxOutputTokens { options["num_predict"] = n }
        if !options.isEmpty { body["options"] = options }
        return body
    }

    /// `message.tool_calls[].function.{name, arguments}`; arguments is a JSON object, not a string.
    static func toolCalls(inLine line: String) -> [ToolCall] {
        guard let obj = try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any],
              let message = obj["message"] as? [String: Any],
              let calls = message["tool_calls"] as? [[String: Any]] else { return [] }
        return calls.compactMap { call in
            guard let fn = call["function"] as? [String: Any], let name = fn["name"] as? String else { return nil }
            let args = fn["arguments"] ?? [:]
            let text = (try? JSONSerialization.data(withJSONObject: args)).map { String(decoding: $0, as: UTF8.self) } ?? "{}"
            return ToolCall(id: (call["id"] as? String) ?? UUID().uuidString, name: name, arguments: text)
        }
    }

    /// gpt-oss takes reasoning levels and can't turn reasoning off; other thinking models are on/off.
    static func effortLevels(model: String, thinking: Bool) -> [Effort] {
        guard thinking else { return [] }
        return model.hasPrefix("gpt-oss") ? [.low, .medium, .high] : [.off, .high]
    }

    /// `think` is a bool for most models; gpt-oss takes "low" / "medium" / "high".
    enum Think: Equatable {
        case flag(Bool)
        case level(String)

        init(effort: Effort, model: String) {
            if model.hasPrefix("gpt-oss") {
                switch effort {
                case .off, .low: self = .level("low")
                case .medium: self = .level("medium")
                case .high, .max: self = .level("high")
                }
            } else {
                self = .flag(effort != .off)
            }
        }

        var json: Any {
            switch self {
            case let .flag(b): b
            case let .level(l): l
            }
        }
    }

    struct Chunk: Decodable {
        struct Message: Decodable {
            let content: String?
            let thinking: String?
        }
        let message: Message?
        let done: Bool?
        let error: String?
        let promptEvalCount: Int?
        let evalCount: Int?
        let evalDuration: Int64?  // nanoseconds

        enum CodingKeys: String, CodingKey {
            case message, done, error
            case promptEvalCount = "prompt_eval_count"
            case evalCount = "eval_count"
            case evalDuration = "eval_duration"
        }

        func events() throws -> [StreamEvent] {
            if let error { throw ProviderError.server(error) }
            var out: [StreamEvent] = []
            if let t = message?.thinking, !t.isEmpty { out.append(.thinking(t)) }
            if let c = message?.content, !c.isEmpty { out.append(.text(c)) }
            if done == true {
                var tps: Double?
                if let n = evalCount, let d = evalDuration, d > 0 { tps = Double(n) / (Double(d) / 1e9) }
                out.append(.done(Usage(inputTokens: promptEvalCount, outputTokens: evalCount, tokensPerSecond: tps)))
            }
            return out
        }
    }

    struct Tags: Decodable {
        struct Model: Decodable {
            let name: String
            let modifiedAt: String
            enum CodingKeys: String, CodingKey { case name, modifiedAt = "modified_at" }
        }
        let models: [Model]
    }

    struct Show: Decodable {
        let capabilities: [String]?
    }
}
