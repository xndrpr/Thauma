import Foundation

/// One saved conversation.
public struct StoredChat: Codable, Sendable, Identifiable, Equatable {
    public var id: UUID
    public var title: String
    public var created: Date
    public var updated: Date
    public var model: String?
    public var turns: [StoredTurn]

    public init(id: UUID = UUID(), title: String, created: Date = .now, updated: Date = .now, model: String? = nil, turns: [StoredTurn]) {
        self.id = id
        self.title = title
        self.created = created
        self.updated = updated
        self.model = model
        self.turns = turns
    }
}

public struct StoredTurn: Codable, Sendable, Equatable {
    public struct Search: Codable, Sendable, Equatable {
        public var query: String
        public var isFetch: Bool
        public var resultCount: Int?
        public var failure: String?
        public init(query: String, isFetch: Bool, resultCount: Int?, failure: String?) {
            self.query = query; self.isFetch = isFetch; self.resultCount = resultCount; self.failure = failure
        }
    }

    public var prompt: String
    public var answer: String
    public var thinking: String
    public var thinkingDuration: Double?
    public var searches: [Search]
    public var sources: [SearchResult]
    /// File names of attached images, inside the chat's folder.
    public var images: [String]
    /// Set when the turn ended without an answer ("stopped", or an error message).
    public var failure: String?
    /// Model, speed and size of the answer (shown on hover). Absent in chats saved before it existed.
    public var stats: AnswerStats?

    public init(prompt: String, answer: String, thinking: String = "", thinkingDuration: Double? = nil,
                searches: [Search] = [], sources: [SearchResult] = [], images: [String] = [], failure: String? = nil,
                stats: AnswerStats? = nil) {
        self.prompt = prompt; self.answer = answer; self.thinking = thinking; self.thinkingDuration = thinkingDuration
        self.searches = searches; self.sources = sources; self.images = images; self.failure = failure
        self.stats = stats
    }
}

/// How an answer was produced: which model, how many tokens, how fast, how long. Usage is summed over
/// every model response of the turn (search rounds included).
public struct AnswerStats: Codable, Sendable, Equatable {
    public var model: String?
    public var outputTokens: Int?
    /// Generation speed; nil when the provider doesn't report generation time (Claude).
    public var tokensPerSecond: Double?
    /// Wall time from sending to the end of the answer.
    public var seconds: Double?
    /// Time to the first answer text.
    public var firstTokenSeconds: Double?

    public init(model: String? = nil, outputTokens: Int? = nil, tokensPerSecond: Double? = nil,
                seconds: Double? = nil, firstTokenSeconds: Double? = nil) {
        self.model = model; self.outputTokens = outputTokens; self.tokensPerSecond = tokensPerSecond
        self.seconds = seconds; self.firstTokenSeconds = firstTokenSeconds
    }

    /// Adds one model response's usage. Speed is total tokens over total generation time, so a short
    /// tool-call round doesn't count the same as the long answer round.
    public mutating func add(_ usage: Usage) {
        guard let n = usage.outputTokens else { return }
        let before = outputTokens ?? 0
        outputTokens = before + n
        if let tps = usage.tokensPerSecond, tps > 0 {
            let genBefore = tokensPerSecond.map { $0 > 0 ? Double(before) / $0 : 0 } ?? 0
            tokensPerSecond = Double(before + n) / (genBefore + Double(n) / tps)
        }
    }

    /// "qwen4 · 73 tok/s · 412 tokens · 9.8 s"
    public var line: String {
        var parts: [String] = []
        if let model { parts.append(model) }
        if let t = tokensPerSecond { parts.append("\(Int(t.rounded())) tok/s") }
        if let n = outputTokens { parts.append("\(n) tokens") }
        if let s = seconds { parts.append(s < 10 ? String(format: "%.1f s", s) : "\(Int(s.rounded())) s") }
        if let f = firstTokenSeconds, let s = seconds, s - f > 1 { parts.append(String(format: "first text %.1f s", f)) }
        return parts.joined(separator: " · ")
    }
}

/// A row in the chats list. Kept in a small index file, so listing and searching never reads
/// every conversation.
public struct ChatSummary: Codable, Sendable, Identifiable, Equatable {
    public var id: UUID
    public var title: String
    public var updated: Date
    public var model: String?
    public var turnCount: Int
    /// Prompts plus the start of each answer, for search.
    public var searchText: String
}

/// Conversation history on disk: `<dir>/<id>.json` per chat, `<dir>/<id>/` for its images,
/// and `index.json` with the summaries. Thread-safe; all methods are synchronous and cheap.
public final class ChatStore: @unchecked Sendable {
    public let directory: URL
    private let lock = NSLock()
    private let encoder: JSONEncoder = {
        let e = JSONEncoder()  // default date encoding: exact round trip
        e.outputFormatting = [.sortedKeys]
        return e
    }()
    private let decoder = JSONDecoder()

    public static var defaultDirectory: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appending(path: "Thauma/Chats", directoryHint: .isDirectory)
    }

    public init(directory: URL = ChatStore.defaultDirectory) {
        self.directory = directory
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    private var indexURL: URL { directory.appending(path: "index.json") }
    private func chatURL(_ id: UUID) -> URL { directory.appending(path: "\(id.uuidString).json") }
    public func imageFolder(_ id: UUID) -> URL { directory.appending(path: id.uuidString, directoryHint: .isDirectory) }

    /// Most recently updated first.
    public func list() -> [ChatSummary] {
        lock.withLock { readIndex() }.sorted { $0.updated > $1.updated }
    }

    public func load(_ id: UUID) -> StoredChat? {
        guard let data = try? Data(contentsOf: chatURL(id)) else { return nil }
        return try? decoder.decode(StoredChat.self, from: data)
    }

    public func save(_ chat: StoredChat) {
        lock.withLock {
            guard let data = try? encoder.encode(chat) else { return }
            try? data.write(to: chatURL(chat.id), options: .atomic)
            var index = readIndex().filter { $0.id != chat.id }
            index.append(Self.summary(of: chat))
            writeIndex(index)
        }
    }

    public func delete(_ id: UUID) {
        lock.withLock {
            try? FileManager.default.removeItem(at: chatURL(id))
            try? FileManager.default.removeItem(at: imageFolder(id))
            writeIndex(readIndex().filter { $0.id != id })
        }
    }

    /// Stores an image for a chat and returns its file name.
    public func saveImage(_ data: Data, chat id: UUID) -> String? {
        let folder = imageFolder(id)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let ext = imageMediaType(data) == "image/png" ? "png" : "jpg"
        let name = "\(UUID().uuidString.prefix(8)).\(ext)"
        do { try data.write(to: folder.appending(path: name), options: .atomic) } catch { return nil }
        return name
    }

    public func loadImage(_ name: String, chat id: UUID) -> Data? {
        try? Data(contentsOf: imageFolder(id).appending(path: name))
    }

    static func summary(of chat: StoredChat) -> ChatSummary {
        let text = chat.turns.map { $0.prompt + " " + String($0.answer.prefix(300)) }.joined(separator: " ")
        return ChatSummary(id: chat.id, title: chat.title, updated: chat.updated, model: chat.model,
                           turnCount: chat.turns.count, searchText: String(text.prefix(2000)))
    }

    /// A short title from the first prompt.
    public static func title(for prompt: String) -> String {
        let line = prompt.split(whereSeparator: \.isNewline).first.map(String.init) ?? prompt
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        guard trimmed.count > 60 else { return trimmed.isEmpty ? "Image" : trimmed }
        let cut = trimmed.prefix(60)
        return (cut.lastIndex(of: " ").map { String(cut[..<$0]) } ?? String(cut)) + "…"
    }

    private func readIndex() -> [ChatSummary] {
        if let data = try? Data(contentsOf: indexURL), let index = try? decoder.decode([ChatSummary].self, from: data) {
            return index
        }
        return rebuildIndex()
    }

    private func writeIndex(_ index: [ChatSummary]) {
        if let data = try? encoder.encode(index) { try? data.write(to: indexURL, options: .atomic) }
    }

    /// Recovers the index from the chat files (first run, or a damaged index).
    private func rebuildIndex() -> [ChatSummary] {
        let files = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
        let index = files.filter { $0.pathExtension == "json" && $0.lastPathComponent != "index.json" }
            .compactMap { try? decoder.decode(StoredChat.self, from: Data(contentsOf: $0)) }
            .map(Self.summary(of:))
        writeIndex(index)
        return index
    }
}
