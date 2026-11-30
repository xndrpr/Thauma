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

        // These setters persist to the user's defaults; restore them so a dev run changes nothing.
        let defaults = UserDefaults.standard
        let saved = ["searchEnabled", "thinkingEnabled", "selectedModel"].map { ($0, defaults.object(forKey: $0)) }
        func finish(_ code: Int32) -> Never {
            for (key, value) in saved { defaults.set(value, forKey: key) }
            defaults.synchronize()
            exit(code)
        }

        let settings = ProviderSettings()
        let session = ChatSession(providers: settings.providers())
        session.searchEngine = settings.webSearchEngine()
        session.searchEnabled = args.contains("--search")
        session.thinkingEnabled = args.contains("--think")

        Task { @MainActor in
            await session.refreshModels()
            if let modelName {
                guard let m = session.availableModels.first(where: { $0.name == modelName }) else {
                    print("Model not found: \(modelName)"); finish(1)
                }
                session.select(m)
            }
            print("model: \(session.model?.displayName ?? "none") · search \(session.searchEnabled ? "on" : "off") · think \(session.thinkingEnabled ? "on" : "off")")
            let t0 = Date()
            session.send(prompt)
            guard let turn = session.turns.last else { finish(1) }
            var printedSearches = 0
            var firstText: TimeInterval?
            while turn.isActive {
                try? await Task.sleep(for: .milliseconds(50))
                for s in turn.searches.dropFirst(printedSearches) where s.state != .searching {
                    print(String(format: "  [%.1fs] search “%@” → %@", Date().timeIntervalSince(t0), s.query, "\(s.state)"))
                    printedSearches += 1
                }
                if firstText == nil, !turn.answer.isEmpty { firstText = Date().timeIntervalSince(t0) }
            }
            for s in turn.searches.dropFirst(printedSearches) { print("  search “\(s.query)” → \(s.state)") }
            print(String(format: "first answer text: %.2fs · total %.1fs · state %@", firstText ?? -1, Date().timeIntervalSince(t0), "\(turn.state)"))
            for (n, src) in turn.sources.enumerated() { print("  [\(n + 1)] \(src.domain) — \(src.title)") }
            print("---\n\(turn.answer.text)")
            finish(0)
        }
        return true
    }
}
