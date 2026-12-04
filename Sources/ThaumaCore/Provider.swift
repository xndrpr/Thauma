import Foundation

public enum Role: String, Codable, Sendable {
    case system, user, assistant, tool
}

/// A function call requested by the model. `arguments` is the raw JSON object text.
public struct ToolCall: Sendable, Hashable {
    public var id: String
    public var name: String
    public var arguments: String

    public init(id: String = UUID().uuidString, name: String, arguments: String) {
        self.id = id
        self.name = name
        self.arguments = arguments
    }

    public func string(_ key: String) -> String? {
        guard let obj = try? JSONSerialization.jsonObject(with: Data(arguments.utf8)) as? [String: Any] else { return nil }
        return obj[key] as? String
    }
}

public struct ChatMessage: Sendable, Hashable, Identifiable {
    public let id: UUID
    public var role: Role
    public var content: String
    /// Raw image bytes (PNG/JPEG) for vision-capable models.
    public var images: [Data]
    /// Assistant turns that called tools.
    public var toolCalls: [ToolCall]
    /// Tool-result messages: which call this answers.
    public var toolCallID: String?
    public var toolName: String?
    /// Reasoning that preceded a tool call (some models, e.g. gpt-oss, expect it echoed back).
    public var thinking: String?

    public init(id: UUID = UUID(), role: Role, content: String, images: [Data] = [],
                toolCalls: [ToolCall] = [], toolCallID: String? = nil, toolName: String? = nil, thinking: String? = nil) {
        self.id = id
        self.role = role
        self.content = content
        self.images = images
        self.toolCalls = toolCalls
        self.toolCallID = toolCallID
        self.toolName = toolName
        self.thinking = thinking
    }
}

/// How hard a model should think, on one scale for every provider. Each model supports a subset
/// (`ModelInfo.effortLevels`); providers map the level to their own API.
public enum Effort: String, Codable, Sendable, CaseIterable, Comparable {
    case off, low, medium, high, xhigh, max

    var rank: Int { Effort.allCases.firstIndex(of: self)! }
    public static func < (a: Effort, b: Effort) -> Bool { a.rank < b.rank }

    /// The supported level closest to `wanted` (ties go to the lower, faster level).
    public static func nearest(_ wanted: Effort, in levels: [Effort]) -> Effort? {
        levels.min { abs($0.rank - wanted.rank) * 2 + ($0 > wanted ? 1 : 0) < abs($1.rank - wanted.rank) * 2 + ($1 > wanted ? 1 : 0) }
    }

    /// Display name within a model's level set: a plain on/off model shows "On" instead of "High".
    public func label(in levels: [Effort]) -> String {
        if levels == [.off, .high], self == .high { return "On" }
        if self == .xhigh { return "XHigh" }
        return rawValue.capitalized
    }
}

public struct ModelInfo: Sendable, Hashable, Identifiable, Codable {
    public let providerID: String
    public let providerName: String
    /// The id sent to the API.
    public let name: String
    public var displayName: String
    public var supportsVision: Bool
    /// Thinking-effort levels this model accepts, low to high. Empty: no control.
    public var effortLevels: [Effort]
    public var supportsThinking: Bool { !effortLevels.isEmpty }
    public var id: String { "\(providerID)/\(name)" }

    public init(providerID: String, providerName: String, name: String, displayName: String? = nil,
                supportsVision: Bool = false, effortLevels: [Effort] = []) {
        self.providerID = providerID
        self.providerName = providerName
        self.name = name
        self.displayName = displayName ?? name
        self.supportsVision = supportsVision
        self.effortLevels = effortLevels
    }
}

public struct ChatRequest: Sendable {
    public var model: String
    public var messages: [ChatMessage]
    public var systemPrompt: String?
    /// nil: the model has no thinking control, send nothing. Otherwise one of its `effortLevels`.
    public var effort: Effort?
    /// Convenience view of `effort` for on/off providers.
    public var thinking: Bool? { effort.map { $0 != .off } }
    /// Offer web search. Ollama/OpenAI-compatible get a client-side `web_search` function the app
    /// executes; Anthropic uses its server-side web search tool.
    public var webSearch: Bool
    /// Sampling temperature; nil leaves the provider's default.
    public var temperature: Double?
    /// Upper bound on generated tokens (thinking included); nil leaves the provider's default.
    public var maxOutputTokens: Int?
    /// Nucleus and min-p sampling (Ollama); nil leaves the model's default.
    public var topP: Double?
    public var minP: Double?

    public init(model: String, messages: [ChatMessage], systemPrompt: String? = nil, effort: Effort? = nil,
                thinking: Bool? = nil, webSearch: Bool = false) {
        self.model = model
        self.messages = messages
        self.systemPrompt = systemPrompt
        self.effort = effort ?? thinking.map { $0 ? .high : .off }
        self.webSearch = webSearch
    }
}

public struct Usage: Sendable, Hashable {
    public var inputTokens: Int?
    public var outputTokens: Int?
    public var tokensPerSecond: Double?

    public init(inputTokens: Int? = nil, outputTokens: Int? = nil, tokensPerSecond: Double? = nil) {
        self.inputTokens = inputTokens
        self.outputTokens = outputTokens
        self.tokensPerSecond = tokensPerSecond
    }
}

public enum StreamEvent: Sendable, Hashable {
    /// Reasoning text, for models that expose it separately from the answer.
    case thinking(String)
    case text(String)
    /// The model wants the app to run a tool (client-side tools only).
    case toolCall(ToolCall)
    /// A provider-side search started (Anthropic server tool).
    case searching(String)
    /// Results of a provider-side search.
    case sources([SearchResult])
    case done(Usage?)
}

public enum ProviderError: LocalizedError, Sendable, Equatable {
    case unreachable(provider: String, hint: String)
    case http(status: Int, message: String)
    case server(String)
    case malformedResponse

    public var errorDescription: String? {
        switch self {
        case let .unreachable(provider, hint): "\(provider) isn't reachable. \(hint)"
        case let .http(status, message): message.isEmpty ? "HTTP \(status)" : message
        case let .server(message): message
        case .malformedResponse: "The server sent a response Thauma couldn't read."
        }
    }
}

/// A chat backend. Streaming is the core operation; everything else is discovery.
/// Cancellation: cancel the Task consuming the stream; the provider tears down its request.
public protocol Provider: Sendable {
    var id: String { get }
    var displayName: String { get }
    func models() async throws -> [ModelInfo]
    func stream(_ request: ChatRequest) -> AsyncThrowingStream<StreamEvent, Error>
    /// Optional: get the model ready (e.g. load it into memory) while the user is still typing.
    func warmUp(model: String) async
}

extension Provider {
    public func warmUp(model: String) async {}
}

/// Detects the image type from its first bytes (for APIs that need a media type).
public func imageMediaType(_ data: Data) -> String {
    let b = [UInt8](data.prefix(12))
    if b.starts(with: [0x89, 0x50, 0x4E, 0x47]) { return "image/png" }
    if b.starts(with: [0xFF, 0xD8]) { return "image/jpeg" }
    if b.starts(with: [0x47, 0x49, 0x46]) { return "image/gif" }
    if b.count >= 12, b[8...11].elementsEqual([0x57, 0x45, 0x42, 0x50]) { return "image/webp" }
    return "image/png"
}
