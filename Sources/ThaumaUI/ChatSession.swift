import Foundation
import Observation
import ThaumaCore

/// One prompt and its streamed answer. A class so that only the streaming turn's views
/// invalidate per token, not the whole transcript.
@MainActor
@Observable
public final class Turn: Identifiable {
    public enum State: Equatable {
        case waiting, thinking, answering, done, stopped
        case failed(String)
    }

    public let id = UUID()
    public let prompt: String
    public internal(set) var shortcut: ShortcutTool?
    public internal(set) var answer = StreamingText()
    public internal(set) var thinking = ""
    public internal(set) var state: State = .waiting
    public internal(set) var thinkingDuration: TimeInterval?
    public internal(set) var usage: Usage?
    /// Model, tokens, speed and time of this answer, shown when hovering it.
    public internal(set) var stats = AnswerStats()
    /// Web searches run for this answer, in order, and the sources they returned. Source N is
    /// cited as [N] in the answer.
    public internal(set) var searches: [SearchActivity] = []
    public internal(set) var sources: [SearchResult] = []
    /// Tool-verified findings given to the model before it answered (FactCheck), e.g. "`X` does not exist".
    public internal(set) var factCheck: [String] = []
    /// Images attached to the prompt (PNG/JPEG bytes).
    public let images: [Data]
    public var showsThinking = false
    /// The pointer is over this turn (shows its stats line). View state, like `showsThinking`.
    public var hovered = false
    /// Start of the current stretch of thinking. Thinking time adds up only these stretches, not time spent
    /// searching between rounds ("Thought for 7s" used to include the searches).
    @ObservationIgnored var thinkingStart: Date?
    @ObservationIgnored var thinkingTotal: TimeInterval = 0
    @ObservationIgnored let started = Date.now
    @ObservationIgnored let fade = FadeTracker()
    /// File names of `images` once saved with the chat.
    @ObservationIgnored var imageNames: [String] = []

    init(prompt: String, images: [Data] = []) {
        self.prompt = prompt
        self.images = images
    }

    /// Rebuilds a finished turn from history.
    init(restoring t: StoredTurn, images: [Data]) {
        prompt = t.prompt
        self.images = images
        imageNames = t.images
        answer = StreamingText(t.answer)
        thinking = t.thinking
        thinkingDuration = t.thinkingDuration
        stats = t.stats ?? AnswerStats()
        sources = t.sources
        searches = t.searches.map { s in
            let a = SearchActivity(query: s.query, isFetch: s.isFetch)
            a.state = s.failure.map { .failed($0) } ?? .done(count: s.resultCount ?? 0)
            return a
        }
        switch t.failure {
        case nil: state = .done
        case "stopped"?: state = .stopped
        case let message?: state = .failed(message)
        }
    }

    var stored: StoredTurn {
        var failure: String?
        if case let .failed(m) = state { failure = m }
        if state == .stopped { failure = "stopped" }
        return StoredTurn(
            prompt: prompt, answer: answer.text, thinking: thinking, thinkingDuration: thinkingDuration,
            searches: searches.map { s in
                switch s.state {
                case let .failed(m): StoredTurn.Search(query: s.query, isFetch: s.isFetch, resultCount: nil, failure: m)
                case let .done(n): StoredTurn.Search(query: s.query, isFetch: s.isFetch, resultCount: n, failure: nil)
                case .searching: StoredTurn.Search(query: s.query, isFetch: s.isFetch, resultCount: 0, failure: nil)
                }
            },
            sources: sources, images: imageNames, failure: failure,
            stats: stats == AnswerStats() ? nil : stats)
    }

    func beginThinking() {
        if state == .waiting { state = .thinking }
        if thinkingStart == nil { thinkingStart = .now }
    }

    /// Ends the current stretch of thinking (answer text started, a round ended, or stopped).
    func pauseThinking() {
        guard let start = thinkingStart else { return }
        thinkingTotal += Date.now.timeIntervalSince(start)
        thinkingStart = nil
        thinkingDuration = thinkingTotal
    }

    public var isActive: Bool {
        switch state {
        case .waiting, .thinking, .answering: true
        default: false
        }
    }
}

@MainActor
@Observable
public final class SearchActivity: Identifiable {
    public enum State: Equatable {
        case searching
        case done(count: Int)
        case failed(String)
    }

    public let id = UUID()
    public let query: String
    /// A page read (web_fetch) rather than a search; `query` is then the page's domain.
    public let isFetch: Bool
    /// The pre-answer fact check (FactCheck); `detail` then says what it found.
    public let isCheck: Bool
    public internal(set) var detail = ""
    public internal(set) var state: State = .searching

    init(query: String, isFetch: Bool = false, isCheck: Bool = false) {
        self.query = query
        self.isFetch = isFetch
        self.isCheck = isCheck
    }
}

@MainActor
@Observable
public final class ChatSession {
    public private(set) var turns: [Turn] = []
    public private(set) var isStreaming = false
    public private(set) var availableModels: [ModelInfo] = []
    public var model: ModelInfo? {
        didSet { if let model, persistsSettings { UserDefaults.standard.set(model.id, forKey: Self.modelKey) } }
    }
    public var systemPrompt: String?
    public var enabledShortcuts: [ShortcutTool] = [] {
        didSet {
            if let pending = turns.last?.shortcut, !enabledShortcuts.contains(pending) {
                turns.last?.shortcut = nil
            }
        }
    }
    /// Off by default: for quick questions, thinking turns a ~0.1 s first token into 10-40 s.
    /// The user's preferred thinking effort. Each model uses its nearest supported level
    /// (`currentEffort`); the preference itself is kept, so switching models doesn't lose it.
    public var effort: Effort = ChatSession.savedEffort() {
        didSet { if persistsSettings { UserDefaults.standard.set(effort.rawValue, forKey: Self.effortKey) } }
    }
    public var effortLevels: [Effort] { model?.effortLevels ?? [] }
    public var currentEffort: Effort? { Effort.nearest(effort, in: effortLevels) }
    public var canToggleThinking: Bool { !effortLevels.isEmpty }
    /// On/off view of the effort, for simple callers (developer tools).
    public var thinkingEnabled: Bool {
        get { (currentEffort ?? .off) != .off }
        set { effort = newValue ? .high : .off }
    }

    private static func savedEffort() -> Effort {
        let d = UserDefaults.standard
        if let raw = d.string(forKey: effortKey), let e = Effort(rawValue: raw) { return e }
        return d.bool(forKey: thinkingKey) ? .high : .off  // migrate the old on/off toggle
    }

    /// Lets the model search the web (a tool it calls when it decides to). Off by default:
    /// each search adds ~1-3 s before the answer.
    public var searchEnabled = UserDefaults.standard.bool(forKey: ChatSession.searchKey) {
        didSet { if persistsSettings { UserDefaults.standard.set(searchEnabled, forKey: Self.searchKey) } }
    }
    public var canSearch: Bool { model != nil && model?.providerID != "replay" }
    @ObservationIgnored public var searchEngine: any WebSearchEngine = DuckDuckGoSearch()
    @ObservationIgnored private let pageReader = PageReader()
    /// false for headless/benchmark runs: settings changes then stay in memory, so several runs can
    /// go in parallel without touching the user's preferences.
    @ObservationIgnored public var persistsSettings = true
    /// How web research is done; the app uses the defaults, benchmarks vary them.
    @ObservationIgnored public var research = ResearchConfig()
    /// Hard stop for models that keep calling tools anyway.
    static let maxRounds = 6

    // MARK: History state
    /// Where chats are saved. nil (the default) keeps nothing, e.g. for headless benchmark runs.
    @ObservationIgnored public var store: ChatStore? {
        didSet { reloadHistory() }
    }
    /// The open chat's id once it has been saved; nil for a new, unsaved chat.
    public private(set) var chatID: UUID?
    @ObservationIgnored private var chatCreated = Date.now
    /// Saved chats, newest first.
    public private(set) var recentChats: [ChatSummary] = []

    @ObservationIgnored public private(set) var lastActivity = Date.distantPast
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var generation = 0
    @ObservationIgnored private var providers: [String: any Provider]
    @ObservationIgnored private var lastWarmUp: (model: String, at: Date)?

    // Instrumentation hooks (perf runs only; nil otherwise).
    @ObservationIgnored public var onRequestStart: (() -> Void)?
    @ObservationIgnored public var onFirstToken: (() -> Void)?
    @ObservationIgnored public var onFinish: ((Turn) -> Void)?

    private static let modelKey = "selectedModel"
    private static let thinkingKey = "thinkingEnabled"
    private static let effortKey = "effort"
    private static let searchKey = "searchEnabled"

    public init(providers: [any Provider]) {
        self.providers = Dictionary(uniqueKeysWithValues: providers.map { ($0.id, $0) })
    }

    // MARK: Models

    public func setProviders(_ list: [any Provider]) {
        providers = Dictionary(uniqueKeysWithValues: list.map { ($0.id, $0) })
        Task { await refreshModels() }
    }

    /// Lists every provider's models concurrently. A provider that fails (offline, bad key) is
    /// skipped, and its error is kept for Settings to show.
    public private(set) var providerErrors: [String: String] = [:]

    public func refreshModels() async {
        let list = Array(providers.values)
        let results = await withTaskGroup(of: (Int, Result<[ModelInfo], Error>).self) { group in
            for (i, provider) in list.enumerated() {
                group.addTask {
                    if let ollama = provider as? OllamaProvider, !(await ollama.isRunning()) {
                        return (i, .failure(ProviderError.unreachable(provider: "Ollama", hint: "")))
                    }
                    do { return (i, .success(try await provider.models())) } catch { return (i, .failure(error)) }
                }
            }
            var out = [(Int, Result<[ModelInfo], Error>)]()
            for await r in group { out.append(r) }
            return out.sorted { $0.0 < $1.0 }
        }
        var all: [ModelInfo] = []
        var errors: [String: String] = [:]
        for (i, result) in results {
            switch result {
            case let .success(models): all += models
            case let .failure(error): errors[list[i].id] = error.localizedDescription
            }
        }
        // Stable order: Ollama (local) first, then Anthropic, then OpenAI-compatible endpoints.
        let order = ["ollama": 0, "anthropic": 1]
        all.sort { (order[$0.providerID] ?? 2, $0.providerName) < (order[$1.providerID] ?? 2, $1.providerName) }
        availableModels = all
        providerErrors = errors
        let saved = UserDefaults.standard.string(forKey: Self.modelKey)
        if model == nil || !all.contains(where: { $0.id == model?.id }) {
            model = all.first { $0.id == saved } ?? all.first
        }
    }

    // MARK: Conversation

    public func send(_ prompt: String, images: [Data] = []) {
        stop()
        turns.last?.shortcut = nil
        let shortcuts = enabledShortcuts
        let turn = Turn(prompt: prompt, images: images)
        let history = messages()
        turns.append(turn)
        lastActivity = .now

        guard let model, let provider = providers[model.providerID] else {
            turn.state = .failed("No model available. Start Ollama, sign in with Codex CLI, or connect a provider in Settings.")
            Task { await refreshModels() }
            return
        }

        if !images.isEmpty && !model.supportsVision {
            turn.state = .failed("\(model.displayName) can't read images. Pick a model with the eye icon in ⌘K (for example qwen3.8 or inkling-2-mini), or remove the image.")
            finishStreaming(turn)
            return
        }

        turn.stats.model = model.displayName
        let searching = searchEnabled && canSearch
        // Ollama models with a tuned profile (qwen4) get its style prompt and sampling.
        let profile = model.providerID == "ollama" ? ModelProfile.forModel(model.name) : nil
        let system = [systemPrompt, ShortcutTool.instructions(shortcuts), profile?.systemPrompt(searching: searching),
                      searching && model.providerID != "codex" ? WebSearchTool.systemPrompt(variant: research.prompt) : nil]
            .compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: "\n\n")
        var request = ChatRequest(
            model: model.name,
            messages: history + [ChatMessage(role: .user, content: prompt, images: images)],
            systemPrompt: system.isEmpty ? nil : system,
            effort: currentEffort,
            webSearch: searching
        )
        if let profile {
            request.temperature = profile.temperature
            request.topP = profile.topP
            request.minP = profile.minP
            request.maxOutputTokens = profile.maxOutputTokens
        }
        if searching {
            request.temperature = research.temperature ?? request.temperature
            request.maxOutputTokens = research.maxOutputTokens ?? request.maxOutputTokens
        }
        generation += 1
        let gen = generation
        isStreaming = true
        onRequestStart?()

        let research = self.research
        // Fact check: only when the question has checkable claims, and not for Claude (0% made-up answers in
        // the fast benchmark), so ordinary questions cost nothing.
        let checkClaims = research.factCheck && !["anthropic", "codex"].contains(model.providerID) ? FactCheck.extract(prompt) : []
        let checker = FactCheck(searchEngine: searchEngine)
        task = Task { [weak self] in
            var sawToken = false
            var request = request
            if !checkClaims.isEmpty {
                let activity = SearchActivity(query: "", isCheck: true)
                turn.searches.append(activity)
                let findings = await checker.run(prompt)
                guard let self, gen == self.generation else { return }
                activity.detail = findings.map(\.evidence).joined(separator: "; ")
                activity.state = .done(count: findings.count)
                turn.factCheck = findings.map(\.evidence)
                if let note = FactCheck.note(findings) {
                    request.systemPrompt = [request.systemPrompt, note].compactMap { $0 }.joined(separator: "\n\n")
                }
            }
            var messages = request.messages
            var round = 0
            do {
                // Each round streams one model response. If it asks for searches, run them, append
                // the results as tool messages and stream again. The last allowed round offers no
                // tools, so the model has to answer.
                while true {
                    round += 1
                    var roundRequest = request
                    roundRequest.messages = messages
                    // Tools stay available every round: removing them mid-conversation made models
                    // stop without answering. Past the budget, calls get a "limit reached" result.
                    let overBudget = round > research.maxSearchRounds
                    if request.webSearch && overBudget {
                        roundRequest.messages.append(ChatMessage(role: .system, content:
                            "The search limit is reached. Do not call tools again. Answer the user's question now from the results above."))
                    }
                    var calls: [ToolCall] = []
                    var roundText = ""
                    let answerBeforeRound = turn.answer.text
                    // Models that write tool calls as text: hide the markup, collect the calls.
                    // Kept on in the final, tool-less round too: calls made there are dropped
                    // rather than shown as raw markup.
                    var textCalls = request.webSearch && model.providerID != "codex" ? TextToolCallFilter() : nil
                    var thinkTags = ThinkTagFilter()   // inline <think>…</think> → the thinking area
                    var roundThinking = ""
                    var checkedThinking = 0, checkedText = 0   // loop checks every ~400 characters
                    stream: for try await event in provider.stream(roundRequest) {
                        guard let self, gen == self.generation else { return }
                        switch event {
                        case let .thinking(t):
                            turn.beginThinking()
                            turn.thinking += t
                            roundThinking += t
                            if roundThinking.count - checkedThinking > 400 {
                                checkedThinking = roundThinking.count
                                if LoopGuard.isLooping(roundThinking) { break stream }   // stuck: stop, answer from what it has
                            }
                        case let .text(chunk):
                            let (inlineThinking, raw) = thinkTags.feed(chunk)
                            if !inlineThinking.isEmpty {
                                turn.beginThinking()
                                turn.thinking += inlineThinking
                                roundThinking += inlineThinking
                            }
                            let t = textCalls != nil ? textCalls!.feed(raw) : raw
                            guard !t.isEmpty else { continue }
                            if !sawToken {
                                sawToken = true
                                turn.stats.firstTokenSeconds = Date.now.timeIntervalSince(turn.started)
                                self.onFirstToken?()
                            }
                            if turn.state != .answering {
                                turn.pauseThinking()
                                turn.state = .answering
                            }
                            // Text before a hidden tool call is often just blank lines.
                            let piece = turn.answer.isEmpty ? String(t.drop(while: \.isWhitespace)) : t
                            guard !piece.isEmpty else { continue }
                            turn.answer.append(piece)
                            roundText += t
                            if roundText.count - checkedText > 400 {
                                checkedText = roundText.count
                                if LoopGuard.isLooping(roundText) {
                                    // Stuck repeating itself: stop and keep what it said once.
                                    roundText = LoopGuard.trimmed(roundText)
                                    turn.answer = StreamingText(answerBeforeRound + roundText)
                                    break stream
                                }
                            }
                        case let .toolCall(call):
                            calls.append(call)
                        case let .searching(query):
                            turn.searches.append(SearchActivity(query: query))
                        case let .sources(results):
                            turn.sources += results
                            turn.searches.last { $0.state == .searching }?.state = .done(count: results.count)
                        case let .done(usage):
                            turn.usage = usage
                            if let usage { turn.stats.add(usage) }
                        }
                    }
                    guard let self, gen == self.generation else { return }
                    turn.pauseThinking()   // searches between rounds don't count as thinking
                    let held = thinkTags.finish()
                    turn.thinking += held.thinking
                    if !held.text.isEmpty { turn.answer.append(held.text); roundText += held.text }
                    if var filter = textCalls {
                        let rest = filter.finish()
                        if !rest.isEmpty { turn.answer.append(rest); roundText += rest }
                        calls += filter.calls
                    }
                    guard !calls.isEmpty, round < Self.maxRounds else { break }
                    // Text written before a tool call is the model narrating ("Let me look that up…"),
                    // not part of the answer: keep it in the model's history, drop it from the reply.
                    if !roundText.isEmpty { turn.answer = StreamingText(answerBeforeRound) }
                    messages.append(ChatMessage(role: .assistant, content: roundText, toolCalls: calls, thinking: roundThinking))
                    for call in calls {
                        let result = overBudget
                            ? "Search limit reached: no more searches. Answer now using the results you already have."
                            : await self.runTool(call, for: turn)
                        guard gen == self.generation else { return }
                        messages.append(ChatMessage(role: .tool, content: result, toolCallID: call.id, toolName: call.name))
                    }
                }
                guard let self, gen == self.generation else { return }

                // An answer that is only a plan ("Let me search for…") or empty after searching:
                // ask once more, without tools, for the actual answer.
                if request.webSearch, !turn.sources.isEmpty, Self.looksUnfinished(turn.answer.text) {
                    var finish = request
                    finish.webSearch = false
                    finish.messages = messages + [
                        ChatMessage(role: .assistant, content: turn.answer.text),
                        ChatMessage(role: .user, content: WebSearchTool.finishPrompt),
                    ]
                    turn.answer = StreamingText()
                    var filter = TextToolCallFilter()
                    for try await event in provider.stream(finish) {
                        guard gen == self.generation else { return }
                        if case let .text(raw) = event {
                            let t = filter.feed(raw)
                            let piece = turn.answer.isEmpty ? String(t.drop(while: \.isWhitespace)) : t
                            if !piece.isEmpty { turn.answer.append(piece) }
                        }
                    }
                    guard gen == self.generation else { return }
                    let rest = filter.finish()
                    if !rest.isEmpty { turn.answer.append(rest) }
                }

                // Optional self-check: the model re-reads its draft against the sources and rewrites
                // it. The draft moves to the thinking area; the checked version becomes the answer.
                if research.selfCheck, request.webSearch, !turn.sources.isEmpty, !turn.answer.isEmpty {
                    let draft = turn.answer.text
                    var check = request
                    check.messages = messages + [
                        ChatMessage(role: .assistant, content: draft),
                        ChatMessage(role: .user, content: WebSearchTool.selfCheckPrompt),
                    ]
                    turn.thinking += (turn.thinking.isEmpty ? "" : "\n\n") + "Draft before checking it against the sources:\n" + draft
                    turn.answer = StreamingText()
                    var filter = TextToolCallFilter()
                    for try await event in provider.stream(check) {
                        guard gen == self.generation else { return }
                        if case let .text(raw) = event {
                            let t = filter.feed(raw)
                            let piece = turn.answer.isEmpty ? String(t.drop(while: \.isWhitespace)) : t
                            if !piece.isEmpty { turn.answer.append(piece) }
                        }
                    }
                    guard gen == self.generation else { return }
                    let rest = filter.finish()
                    if !rest.isEmpty { turn.answer.append(rest) }
                    if turn.answer.text.trimmingCharacters(in: .whitespacesAndNewlines).count < 20 {
                        turn.answer = StreamingText(draft)      // the check produced nothing usable
                    }
                }

                if round == 1, turn.searches.isEmpty,
                   let shortcut = ShortcutTool.proposal(turn.answer.text, enabled: shortcuts),
                   self.enabledShortcuts.contains(shortcut) {
                    turn.shortcut = shortcut
                    turn.answer = StreamingText("Proposed a shortcut for your approval.")
                }

                // A provider-side search that never reported results (e.g. stopped early).
                for s in turn.searches where s.state == .searching { s.state = .done(count: 0) }
                turn.state = turn.answer.isEmpty && !turn.searches.isEmpty
                    ? .failed("The model searched but didn't give an answer. Try again, or try another model.")
                    : .done
            } catch {
                guard let self, gen == self.generation else { return }
                turn.state = .failed(error.localizedDescription)
            }
            self?.finishStreaming(turn)
        }
    }

    /// Only an explicit click on the current turn can consume its proposal.
    /// Proposals never come back when opening a saved chat.
    func resolveShortcut(_ turn: Turn, approve: Bool) {
        guard turns.last === turn, !isStreaming, let shortcut = turn.shortcut,
              enabledShortcuts.contains(shortcut) else { return }
        turn.shortcut = nil
        guard approve else {
            turn.answer = StreamingText("Shortcut cancelled.")
            persist()
            return
        }
        turn.answer = StreamingText("Running shortcut…")
        turn.state = .answering
        isStreaming = true
        generation += 1
        let gen = generation
        task = Task { [weak self] in
            do {
                try await shortcut.run()
                guard let self, self.generation == gen else { return }
                turn.answer = StreamingText("Shortcut completed.")
                turn.state = .done
                self.finishStreaming(turn)
            } catch {
                guard let self, self.generation == gen else { return }
                turn.answer = StreamingText()
                turn.state = .failed(error.localizedDescription)
                self.finishStreaming(turn)
            }
        }
    }

    private func fetchPage(_ call: ToolCall, for turn: Turn) async -> String {
        guard let raw = call.string("url"), let url = URL(string: raw), url.scheme == "https" || url.scheme == "http" else {
            return "web_fetch needs an http(s) \"url\" argument."
        }
        let domain = SearchResult(title: "", url: url, snippet: "").domain
        let activity = SearchActivity(query: domain, isFetch: true)
        turn.searches.append(activity)
        var reader = pageReader
        reader.maxCharacters = research.pageCharacters + 2_000
        guard let text = await reader.read(url) else {
            activity.state = .failed("Couldn't read \(domain)")
            return "Could not read \(url.absoluteString)."
        }
        let n = turn.sources.count + 1
        turn.sources.append(SearchResult(title: domain, url: url, snippet: ""))
        activity.state = .done(count: 1)
        return "[\(n)] \(url.absoluteString)\n\(text)"
    }

    /// True for an empty reply or a short one that only announces more research.
    static func looksUnfinished(_ answer: String) -> Bool {
        let a = answer.trimmingCharacters(in: .whitespacesAndNewlines)
        if a.count < 40 { return true }
        guard a.count < 600 else { return false }
        let lower = a.lowercased()
        if a.hasSuffix(":") || a.hasSuffix("…") || a.hasSuffix("...") { return true }
        return ["let me ", "i'll search", "i will search", "i'll look", "i'll check", "i need to search",
                "let's search", "searching for", "сейчас поищу", "давайте поищу", "давайте найду"].contains { lower.contains($0) }
    }

    /// Runs one client-side tool call and returns the text handed back to the model.
    private func runTool(_ call: ToolCall, for turn: Turn) async -> String {
        if call.name == WebSearchTool.fetchName { return await fetchPage(call, for: turn) }
        guard call.name == WebSearchTool.name else { return "Unknown tool: \(call.name). Available: web_search, web_fetch." }
        guard let query = call.string("query")?.trimmingCharacters(in: .whitespacesAndNewlines), !query.isEmpty else {
            return "The web_search tool needs a non-empty \"query\" argument."
        }
        let activity = SearchActivity(query: query)
        turn.searches.append(activity)
        do {
            // Ask for extra results so dropping content farms still leaves enough, then put primary
            // sources first: only the top few pages are read.
            let raw = try await ResilientSearch.search(searchEngine, query, limit: research.resultsPerSearch + (research.rankSources ? 3 : 0))
            let results = research.rankSources
                ? Array(SourceRanking.rank(raw, query: query).prefix(research.resultsPerSearch)) : raw
            if results.isEmpty { throw WebSearchError.noResults }
            // Read the top pages concurrently (GitHub links via its API); a slow or failing page is
            // skipped. Pages already read earlier in this answer aren't read again.
            var configured = pageReader
            configured.maxCharacters = research.pageCharacters
            configured.includeDates = research.rankSources
            let reader = configured
            let known = Set(turn.sources.map(\.url))
            let toRead = results.prefix(research.pagesPerSearch).filter { !known.contains($0.url) }
            let pages = await withTaskGroup(of: (URL, String?).self) { group in
                for r in toRead { group.addTask { (r.url, await reader.read(r.url)) } }
                var out: [URL: String] = [:]
                for await (url, text) in group { if let text { out[url] = text } }
                return out
            }
            // A page found again keeps its first number, so citations stay consistent.
            var numbered: [(n: Int, result: SearchResult)] = []
            for r in results {
                if let i = turn.sources.firstIndex(where: { $0.url == r.url }) {
                    numbered.append((i + 1, r))
                } else {
                    turn.sources.append(r)
                    numbered.append((turn.sources.count, r))
                }
            }
            activity.state = .done(count: results.count)
            return WebSearchTool.format(numbered, pages: pages)
        } catch is CancellationError {
            activity.state = .failed("Cancelled")
            return "Search cancelled."
        } catch {
            activity.state = .failed(error.localizedDescription)
            return "Search failed: \(error.localizedDescription) Answer from your own knowledge and say the search failed."
        }
    }

    /// Gets the selected model ready while the user types (loads a local model into memory, opens
    /// the TLS connection for a remote one). At most once a minute per model.
    public func warmUp() {
        guard let model, let provider = providers[model.providerID] else { return }
        if let last = lastWarmUp, last.model == model.id, Date.now.timeIntervalSince(last.at) < 60 { return }
        lastWarmUp = (model.id, .now)
        Task.detached(priority: .utility) { await provider.warmUp(model: model.name) }
    }

    public func select(_ model: ModelInfo) {
        self.model = model
        lastWarmUp = nil
        warmUp()
    }

    /// Stops the current generation. Returns false if nothing was streaming.
    @discardableResult
    public func stop() -> Bool {
        guard isStreaming, let task else { return false }
        generation += 1
        task.cancel()
        if let turn = turns.last, turn.isActive {
            turn.pauseThinking()
            turn.state = .stopped
            finishStreaming(turn)
        }
        self.task = nil
        isStreaming = false
        return true
    }

    /// Starts a new chat. The current one is already saved.
    public func reset() {
        stop()
        turns.removeAll()
        chatID = nil
        chatCreated = .now
    }

    // MARK: History

    public func reloadHistory() {
        recentChats = store?.list() ?? []
    }

    /// Opens a saved chat in place of the current one.
    public func open(_ id: UUID) {
        guard let store, let chat = store.load(id) else { return }
        stop()
        turns = chat.turns.map { t in
            Turn(restoring: t, images: t.images.compactMap { store.loadImage($0, chat: id) })
        }
        chatID = id
        chatCreated = chat.created
        lastActivity = .now
    }

    public func deleteChat(_ id: UUID) {
        store?.delete(id)
        if id == chatID { reset() }
        reloadHistory()
    }

    /// ⌘↑ / ⌘↓: step to an older (+1) or newer (-1) saved chat. Newer than the newest is a new chat.
    public func browse(_ step: Int) {
        let list = recentChats
        let current = chatID.flatMap { id in list.firstIndex { $0.id == id } } ?? -1
        let target = current + step
        if target < 0 {
            if chatID != nil { reset() }
        } else if target < list.count {
            open(list[target].id)
        }
    }

    private func persist() {
        guard let store, !turns.isEmpty else { return }
        let id = chatID ?? UUID()
        chatID = id
        for turn in turns where turn.imageNames.isEmpty && !turn.images.isEmpty {
            turn.imageNames = turn.images.compactMap { store.saveImage($0, chat: id) }
        }
        let chat = StoredChat(id: id, title: ChatStore.title(for: turns[0].prompt), created: chatCreated,
                              updated: .now, model: model?.name, turns: turns.map(\.stored))
        store.save(chat)
        reloadHistory()
    }

    /// Starts fresh if the conversation has been idle longer than `interval`.
    public func resetIfStale(after interval: TimeInterval) {
        guard !isStreaming, !turns.isEmpty, Date.now.timeIntervalSince(lastActivity) > interval else { return }
        reset()
    }

    private func finishStreaming(_ turn: Turn) {
        turn.pauseThinking()
        turn.stats.seconds = Date.now.timeIntervalSince(turn.started)
        task = nil
        isStreaming = false
        lastActivity = .now
        onFinish?(turn)
        persist()
    }

    private func messages() -> [ChatMessage] {
        // Every earlier prompt stays in the history, answered or not, so a follow-up like "why did
        // you stop?" has context. (Roles must alternate, so a turn without an answer gets a note.)
        turns.flatMap { turn -> [ChatMessage] in
            let reply: String
            if !turn.answer.isEmpty {
                reply = turn.answer.text
            } else if case let .failed(message) = turn.state {
                reply = "[No answer: \(message)]"
            } else {
                reply = "[No answer: stopped by the user.]"
            }
            return [ChatMessage(role: .user, content: turn.prompt, images: turn.images),
                    ChatMessage(role: .assistant, content: reply)]
        }
    }
}
