import AppKit
import ThaumaCore
import ThaumaUI

/// Developer tool: `Thauma --ask "question" [--model <name>] [--search] [--think]` runs one turn
/// through the real ChatSession and providers in the terminal (no panel, no menu bar item), and
/// prints searches, sources, timings and the answer. Lets features be verified without UI.
@MainActor
enum HeadlessAsk {
    static func runIfRequested() -> Bool {
        let args = CommandLine.arguments
        guard let i = args.firstIndex(of: "--ask"), i + 1 < args.count else { return false }
        let prompt = args[i + 1]
        let modelName = args.firstIndex(of: "--model").flatMap { $0 + 1 < args.count ? args[$0 + 1] : nil }

        // Headless runs never write the user's settings, so several can run in parallel safely.
        func finish(_ code: Int32) -> Never { exit(code) }
        func value(_ flag: String) -> String? {
            args.firstIndex(of: flag).flatMap { $0 + 1 < args.count ? args[$0 + 1] : nil }
        }

        let settings = ProviderSettings()
        let session = ChatSession(providers: settings.providers())
        session.persistsSettings = false
        // Research experiments: --prompt v3 --rounds N --results N --pages N --chars N --selfcheck
        if let v = value("--prompt") { session.research.prompt = v }
        if let v = value("--rounds").flatMap(Int.init) { session.research.maxSearchRounds = v }
        if let v = value("--results").flatMap(Int.init) { session.research.resultsPerSearch = v }
        if let v = value("--pages").flatMap(Int.init) { session.research.pagesPerSearch = v }
        if let v = value("--chars").flatMap(Int.init) { session.research.pageCharacters = v }
        if args.contains("--selfcheck") { session.research.selfCheck = true }
        if args.contains("--sources") { session.research.rankSources = true }
        if let v = value("--temperature").flatMap(Double.init) { session.research.temperature = v }
        if args.contains("--no-factcheck") { session.research.factCheck = false }
        session.searchEngine = settings.webSearchEngine()
        session.searchEnabled = args.contains("--search")
        if let i = args.firstIndex(of: "--effort"), i + 1 < args.count, let e = Effort(rawValue: args[i + 1]) {
            session.effort = e
        } else {
            session.thinkingEnabled = args.contains("--think")
        }

        Task { @MainActor in
            await session.refreshModels()
            if let modelName {
                guard let m = session.availableModels.first(where: { $0.name == modelName }) else {
                    print("Model not found: \(modelName)"); finish(1)
                }
                session.select(m)
            }
            if !args.contains("--json") { print("model: \(session.model?.displayName ?? "none") · search \(session.searchEnabled ? "on" : "off") · think \(session.thinkingEnabled ? "on" : "off")") }
            let t0 = Date()
            session.send(prompt)
            guard let turn = session.turns.last else { finish(1) }
            var printedSearches = 0
            var firstText: TimeInterval?
            while turn.isActive {
                try? await Task.sleep(for: .milliseconds(50))
                for s in turn.searches.dropFirst(printedSearches) where s.state != .searching && !args.contains("--json") {
                    print(String(format: "  [%.1fs] search “%@” → %@", Date().timeIntervalSince(t0), s.query, "\(s.state)"))
                    printedSearches += 1
                }
                if firstText == nil, !turn.answer.isEmpty { firstText = Date().timeIntervalSince(t0) }
            }
            let total = Date().timeIntervalSince(t0)
            if args.contains("--json") {
                // Machine-readable result for the benchmark runner (bench/run.py).
                var state = "\(turn.state)"
                if case let .failed(m) = turn.state { state = "failed: \(m)" }
                let out: [String: Any] = [
                    "model": session.model?.name ?? "", "provider": session.model?.providerName ?? "",
                    "search": session.searchEnabled, "think": session.thinkingEnabled, "effort": session.currentEffort?.rawValue ?? "none",
                    "research": ["prompt": session.research.prompt, "rounds": session.research.maxSearchRounds,
                                 "results": session.research.resultsPerSearch, "pages": session.research.pagesPerSearch,
                                 "chars": session.research.pageCharacters, "selfcheck": session.research.selfCheck,
                                 "sources": session.research.rankSources,
                                 "temperature": session.research.temperature ?? -1],
                    "state": state, "answer": turn.answer.text, "thinking_chars": turn.thinking.count,
                    "thinking_s": turn.thinkingDuration ?? -1, "stats": turn.stats.line,
                    "first_text_s": firstText ?? -1, "total_s": total,
                    "searches": turn.searches.filter { !$0.isCheck }.map { ["query": $0.query, "fetch": $0.isFetch, "state": "\($0.state)"] },
                    "factcheck": turn.factCheck,
                    "sources": turn.sources.enumerated().map { ["n": $0.offset + 1, "title": $0.element.title, "url": $0.element.url.absoluteString] },
                ]
                let data = try! JSONSerialization.data(withJSONObject: out, options: [.prettyPrinted, .sortedKeys])
                print(String(decoding: data, as: UTF8.self))
                finish(0)
            }
            for s in turn.searches.dropFirst(printedSearches) { print("  search “\(s.query)” → \(s.state)") }
            print(String(format: "first answer text: %.2fs · total %.1fs · state %@", firstText ?? -1, total, "\(turn.state)"))
            for (n, src) in turn.sources.enumerated() { print("  [\(n + 1)] \(src.domain) — \(src.title)") }
            print("---\n\(turn.answer.text)")
            finish(0)
        }
        return true
    }
}
