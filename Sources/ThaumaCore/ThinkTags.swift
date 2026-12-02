import Foundation

/// Some models write their reasoning inline as `<think>…</think>` at the start of the answer (often imported
/// GGUF models whose reasoning markers Ollama doesn't parse, e.g. Nanbeige). This splits a streamed reply into
/// reasoning and answer, even when a tag arrives split across chunks. Only a *leading* block counts: once real
/// answer text has appeared, a literal "<think>" (say, in a code example) is left alone.
public struct ThinkTagFilter: Sendable {
    static let open = "<think>"
    static let close = "</think>"

    private var pending = ""
    private var inside = false
    private var answerStarted = false

    public init() {}

    /// The reasoning and the answer text contained in this chunk.
    public mutating func feed(_ chunk: String) -> (thinking: String, text: String) {
        var s = pending + chunk
        pending = ""
        var thinking = "", text = ""
        while !s.isEmpty {
            if inside {
                if let r = s.range(of: Self.close) {
                    thinking += s[..<r.lowerBound]
                    inside = false
                    s = String(s[r.upperBound...])
                } else {
                    let keep = Self.partialSuffix(s, of: Self.close)
                    thinking += s.dropLast(keep)
                    pending = String(s.suffix(keep))
                    s = ""
                }
            } else if answerStarted {
                text += s
                s = ""
            } else {
                let lead = s.prefix { $0.isWhitespace }
                let rest = s.dropFirst(lead.count)
                if rest.hasPrefix(Self.open) {
                    inside = true
                    s = String(rest.dropFirst(Self.open.count))
                } else if rest.isEmpty || Self.open.hasPrefix(String(rest)) {
                    pending = s            // whitespace, or a partial "<thi": wait for more
                    s = ""
                } else {
                    answerStarted = true
                    text += s
                    s = ""
                }
            }
        }
        return (thinking, text)
    }

    /// Whatever was held back at the end of the stream.
    public mutating func finish() -> (thinking: String, text: String) {
        defer { pending = "" }
        return inside ? (pending, "") : ("", pending)
    }

    static func partialSuffix(_ s: String, of tag: String) -> Int {
        for n in stride(from: min(tag.count - 1, s.count), to: 0, by: -1) where tag.hasPrefix(String(s.suffix(n))) {
            return n
        }
        return 0
    }
}
