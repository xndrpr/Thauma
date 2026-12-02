import Foundation

/// Detects a model stuck repeating itself (more likely at low temperature) so the stream can be
/// stopped: one benchmark answer generated ~12k tokens of the same lines and timed out.
public enum LoopGuard {
    static let chunk = 200       // the tail compared against the text before it
    static let window = 8_000    // how far back to look
    static let repeats = 5       // a real runaway repeats dozens of times; lists of similar lines don't

    /// True when the last `chunk` characters already occur `repeats` times in the recent text.
    public static func isLooping(_ text: String) -> Bool {
        guard text.count >= chunk * (repeats + 1) else { return false }
        let recent = text.suffix(window)
        let tail = String(recent.suffix(chunk))
        guard tail.filter(\.isLetter).count >= 40 else { return false }   // table rules, separators
        var count = 0
        var search = recent.startIndex..<recent.endIndex
        while let r = recent.range(of: tail, range: search) {
            count += 1
            if count > repeats { return true }
            search = r.upperBound..<recent.endIndex
        }
        return false
    }

    /// The text up to the end of the first copy of the repeated tail: keeps what was said once.
    public static func trimmed(_ text: String) -> String {
        let tail = String(text.suffix(chunk))
        guard let first = text.range(of: tail) else { return text }
        return String(text[..<first.upperBound]).trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
