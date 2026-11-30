import Foundation
import ThaumaCore

/// Perf-only provider: streams a fixed markdown file at a fixed token rate, so rendering can be
/// benchmarked repeatably without model latency. Enabled with THAUMA_PERF_REPLAY=<path>.
struct ReplayProvider: Provider {
    let id = "replay"
    let displayName = "Replay"
    let url: URL
    var tokensPerSecond: Double = 80
    var charsPerToken = 4

    func models() async throws -> [ModelInfo] {
        [ModelInfo(providerID: id, providerName: displayName, name: "replay-bench")]
    }

    func stream(_ request: ChatRequest) -> AsyncThrowingStream<StreamEvent, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                let text = (try? String(contentsOf: url, encoding: .utf8)) ?? "(missing replay file)"
                let clock = ContinuousClock()
                let interval = Duration.seconds(1 / tokensPerSecond)
                var next = clock.now
                var i = text.startIndex
                while i < text.endIndex {
                    if Task.isCancelled { break }
                    let j = text.index(i, offsetBy: charsPerToken, limitedBy: text.endIndex) ?? text.endIndex
                    continuation.yield(.text(String(text[i..<j])))
                    i = j
                    next += interval
                    try? await clock.sleep(until: next)
                }
                continuation.yield(.done(Usage(tokensPerSecond: tokensPerSecond)))
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }
}
