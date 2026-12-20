import Foundation

/// One ephemeral CLI turn per chat request. den supplies the conversation and
/// attachments explicitly. The CLI owns its own ChatGPT session.
public struct CodexProvider: Provider {
    public let id = "codex"
    public let displayName = "Codex · ChatGPT"
    private let fast: Bool
    public init(fast: Bool = false) { self.fast = fast }

    private static var catalog: URL {
        let home = ProcessInfo.processInfo.environment["CODEX_HOME"].map { URL(fileURLWithPath: $0) }
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".codex")
        return home.appendingPathComponent("models_cache.json")
    }

    public func models() async throws -> [ModelInfo] {
        guard await Self.signedIn() else { return [] }
        if let data = try? Data(contentsOf: Self.catalog) {
            let listed = catalogModels(data)
            if !listed.isEmpty { return listed }
        }
        return [ModelInfo(providerID: id, providerName: displayName, name: "default", displayName: "Codex default")]
    }

    func catalogModels(_ data: Data) -> [ModelInfo] {
        guard let catalog = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let rows = catalog["models"] as? [[String: Any]] else { return [] }
        var seen = Set<String>()
        return rows.compactMap { row in
            guard row["visibility"] as? String == "list", let slug = row["slug"] as? String,
                  slug.wholeMatch(of: /[a-zA-Z0-9][a-zA-Z0-9._-]*/) != nil, seen.insert(slug).inserted else { return nil }
            let levels = row["supported_reasoning_levels"] as? [[String: Any]] ?? []
            let effort = levels.compactMap { ($0["effort"] as? String).flatMap(Effort.init(rawValue:)) }
            let vision = (row["input_modalities"] as? [String])?.contains("image") == true
            return ModelInfo(providerID: id, providerName: displayName, name: slug,
                             displayName: row["display_name"] as? String, supportsVision: vision, effortLevels: effort)
        }
    }

    public func stream(_ chat: ChatRequest) -> AsyncThrowingStream<StreamEvent, Error> {
        AsyncThrowingStream { output in
            let task = Task {
                do {
                    let result = try await request(chat)
                    try Task.checkCancellation()
                    output.yield(.text(result))
                    output.yield(.done(nil))
                    output.finish()
                } catch { output.finish(throwing: error) }
            }
            output.onTermination = { _ in task.cancel() }
        }
    }

    static func prompt(_ chat: ChatRequest) throws -> String {
        let history = chat.messages.map { ["role": $0.role.rawValue, "text": $0.content, "images": String($0.images.count)] }
        let messages = String(decoding: try JSONEncoder().encode(history), as: UTF8.self)
        return """
        You are answering a chat in den. Answer the last user message directly in the user's language.
        Use the supplied conversation for context. Attachments are in message order.
        Do not inspect the local environment, execute commands, or edit files.
        \(chat.webSearch ? "You may use web search. Cite sources using Markdown links." : "Web search is off.")
        \(chat.systemPrompt ?? "")

        Conversation in JSON
        \(messages)
        """
    }

    public static var executable: URL? {
        ["/opt/homebrew/bin/codex", "/usr/local/bin/codex",
         "/Applications/Codex.app/Contents/Resources/codex"]
            .first { FileManager.default.isExecutableFile(atPath: $0) }
            .map { URL(fileURLWithPath: $0) }
    }

    static func usesChatGPT(_ status: String) -> Bool {
        status.split(whereSeparator: \.isNewline).contains { $0.hasPrefix("Logged in using ChatGPT") }
    }

    static let arguments = [
        "exec", "-c", "approval_policy=\"never\"", "--ephemeral", "--skip-git-repo-check", "--ignore-user-config",
        "--sandbox", "read-only",
        "--disable", "apps", "--disable", "plugins", "--disable", "hooks", "--disable", "shell_tool",
        "--disable", "unified_exec", "--disable", "computer_use", "--disable", "browser_use",
        "--disable", "multi_agent", "--disable", "image_generation", "--disable", "memories",
        "--json"
    ]

    // A fresh exec can spend several seconds refreshing its model list. Only
    // reuse a recent CLI catalog for an explicit model it actually contains.
    func modelOptions(_ chat: ChatRequest, catalog: URL) -> [String] {
        var options = fast ? ["-c", "service_tier=\"fast\""] : []
        options += ["-c", chat.webSearch ? "web_search=\"live\"" : "web_search=\"disabled\""]
        if let effort = chat.effort {
            options += ["-c", "model_reasoning_effort=\"\(effort.rawValue)\""]
        }
        let model = chat.model
        guard model != "default" else { return options }
        options += ["--model", model]
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.withoutEscapingSlashes]
        if let info = try? catalog.resourceValues(forKeys: [.contentModificationDateKey, .fileSizeKey]),
           let date = info.contentModificationDate, (-86400...0).contains(date.timeIntervalSinceNow),
           let size = info.fileSize, size < 8_000_000,
           let data = try? Data(contentsOf: catalog),
           let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let models = root["models"] as? [[String: Any]],
           models.contains(where: { $0["slug"] as? String == model }),
           let quoted = try? encoder.encode(catalog.path) {
            let path = String(decoding: quoted, as: UTF8.self)
            options += ["-c", "model_catalog_json=" + path]
        }
        return options
    }

    public static func signedIn() async -> Bool {
        guard let executable, let status = await Shell.run(executable.path, ["login", "status"], timeout: 5)
        else { return false }
        return status.status == 0 && usesChatGPT(status.stdout + status.stderr)
    }

    /// A message can be commentary, a partial answer or part of a failed
    /// turn. Wait for the final answer AND the successful turn boundary.
    struct Events {
        private var pending = Data()
        private var answer: String?
        private var count = 0

        mutating func receive(_ bytes: Data) throws -> String? {
            count += bytes.count
            guard count <= 1_048_576 else { throw ProviderError.malformedResponse }
            pending.append(bytes)
            while let end = pending.firstIndex(of: 10) {
                let line = pending[..<end]
                pending.removeSubrange(...end)
                guard !line.isEmpty else { continue }
                guard let event = try JSONSerialization.jsonObject(with: line) as? [String: Any] else {
                    throw ProviderError.malformedResponse
                }
                switch event["type"] as? String {
                case "item.completed":
                    if let item = event["item"] as? [String: Any],
                       item["type"] as? String == "agent_message",
                       (item["phase"] as? String ?? "final_answer") == "final_answer" {
                        answer = item["text"] as? String
                    }
                case "turn.failed": throw ProviderError.server("Codex couldn’t answer. Check your connection and usage limit.")
                case "turn.completed":
                    guard let answer, (1...900_000).contains(answer.utf8.count) else { throw ProviderError.malformedResponse }
                    return answer
                default: break
                }
            }
            return nil
        }
    }

    private func request(_ chat: ChatRequest) async throws -> String {
        let prompt = try Self.prompt(chat)
        try Task.checkCancellation()
        guard let executable = Self.executable, await Self.signedIn() else {
            throw ProviderError.server("Codex needs a ChatGPT sign-in. Run codex login and choose ChatGPT, or select another chat model.")
        }
        try Task.checkCancellation()
        let files = FileManager.default
        let dir = files.temporaryDirectory.appendingPathComponent("den-" + UUID().uuidString, isDirectory: true)
        try files.createDirectory(at: dir, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        defer { try? files.removeItem(at: dir) }
        // Use an unlinked input file to keep prompts out of argv and avoid
        // blocking on a full pipe if the child exits before reading stdin.
        let input = dir.appendingPathComponent("input")
        try Data(prompt.utf8).write(to: input)
        let handle = try FileHandle(forReadingFrom: input)
        defer { try? handle.close() }
        try files.removeItem(at: input)
        let process = Process()
        process.executableURL = executable
        process.currentDirectoryURL = dir
        var options = modelOptions(chat, catalog: Self.catalog)
        for (index, image) in chat.messages.flatMap(\.images).enumerated() {
            let ext = imageMediaType(image).split(separator: "/").last ?? "png"
            let file = dir.appendingPathComponent("attachment-\(index).\(ext)")
            try image.write(to: file)
            options += ["--image", file.path]
        }
        process.arguments = Self.arguments + options + ["-"]
        var env = ProcessInfo.processInfo.environment.filter { ["HOME", "USER", "TMPDIR", "LANG", "CODEX_HOME"].contains($0.key) }
        env["PATH"] = "/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin"
        process.environment = env
        process.standardInput = handle
        // Separate descriptors keep the consumer nonblocking. Unlink the
        // stream immediately so no event log or response is left on disk.
        let eventsURL = dir.appendingPathComponent("events")
        try Data().write(to: eventsURL)
        let reader = try FileHandle(forReadingFrom: eventsURL)
        defer { try? reader.close() }
        let writer = try FileHandle(forWritingTo: eventsURL)
        defer { try? writer.close() }
        try files.removeItem(at: eventsURL)
        process.standardOutput = writer
        process.standardError = FileHandle.nullDevice
        do { try process.run() } catch { throw ProviderError.server("Couldn’t start Codex CLI.") }
        let deadline = ContinuousClock.now + .seconds(180)
        defer { if process.isRunning { process.terminate() } }
        var events = Events()
        while true {
            try Task.checkCancellation()
            let running = process.isRunning
            if let bytes = try reader.read(upToCount: 65536), !bytes.isEmpty {
                if let answer = try events.receive(bytes) { return answer }
                continue
            }
            guard running else {
                throw ProviderError.server("Codex CLI couldn’t return an answer. Check model access and your CLI version.")
            }
            guard ContinuousClock.now < deadline else { throw ProviderError.server("Codex timed out. Check your connection and try again.") }
            try await Task.sleep(for: .milliseconds(35))
        }
    }
}
