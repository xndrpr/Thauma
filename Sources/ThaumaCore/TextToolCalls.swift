import Foundation

/// Some local models write tool calls into their text output instead of using the API's
/// structured tool-call field (Ollama only converts formats it knows for each model). This filter
/// runs over the streamed text, hides tool-call markup and turns it into `ToolCall`s.
///
/// Recognized formats:
/// - LFM:            `<|tool_call_start|>[web_search(query="…")]<|tool_call_end|>` (Python-style calls)
/// - Qwen / Hermes:  `<tool_call>{"name": "…", "arguments": {…}}</tool_call>`
/// - Mistral:        `[TOOL_CALLS][{"name": "…", "arguments": {…}}]` (to end of output)
public struct TextToolCallFilter: Sendable {
    struct Format: Sendable {
        let open: String
        let close: String?  // nil: runs to the end of the output
    }

    static let formats = [
        Format(open: "<|tool_call_start|>", close: "<|tool_call_end|>"),
        Format(open: "<tool_call>", close: "</tool_call>"),
        Format(open: "[TOOL_CALLS]", close: nil),
    ]

    private var pending = ""        // text that might be the start of a marker
    private var inside: Format?
    private var body = ""
    public private(set) var calls: [ToolCall] = []

    public init() {}

    /// Feeds a streamed chunk; returns the text that is safe to show.
    public mutating func feed(_ chunk: String) -> String {
        var visible = ""
        var input = pending + chunk
        pending = ""
        while !input.isEmpty {
            if let format = inside {
                // Search the accumulated body: the closing marker may arrive split across chunks.
                body += input
                guard let close = format.close, let end = body.range(of: close) else { return visible }
                calls += Self.parse(String(body[..<end.lowerBound]))
                input = String(body[end.upperBound...])
                body = ""
                inside = nil
                continue
            }
            // Earliest opening marker in the input.
            let hit = Self.formats
                .compactMap { f in input.range(of: f.open).map { (f, $0) } }
                .min { $0.1.lowerBound < $1.1.lowerBound }
            if let (format, range) = hit {
                visible += input[..<range.lowerBound]
                inside = format
                input = String(input[range.upperBound...])
                continue
            }
            // Hold back a trailing fragment that could still grow into a marker.
            let keep = Self.formats.map { Self.partialSuffix(of: input, prefixOf: $0.open) }.max() ?? 0
            visible += input.dropLast(keep)
            pending = String(input.suffix(keep))
            break
        }
        return visible
    }

    /// Call when the stream ends: completes an unterminated call, returns held-back text.
    public mutating func finish() -> String {
        if inside != nil {
            calls += Self.parse(body)
            body = ""
            inside = nil
        }
        defer { pending = "" }
        return pending
    }

    static func partialSuffix(of s: String, prefixOf marker: String) -> Int {
        let maxLen = min(marker.count - 1, s.count)
        guard maxLen > 0 else { return 0 }
        for len in stride(from: maxLen, through: 1, by: -1) where marker.hasPrefix(String(s.suffix(len))) {
            return len
        }
        return 0
    }

    // MARK: Parsing call bodies

    static func parse(_ raw: String) -> [ToolCall] {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.hasPrefix("{") || text.hasPrefix("["), let json = try? JSONSerialization.jsonObject(with: Data(text.utf8)) {
            let objects = (json as? [[String: Any]]) ?? [(json as? [String: Any]) ?? [:]]
            return objects.compactMap { obj in
                guard let name = (obj["name"] as? String) ?? ((obj["function"] as? [String: Any])?["name"] as? String) else { return nil }
                let args = obj["arguments"] ?? obj["parameters"] ?? (obj["function"] as? [String: Any])?["arguments"] ?? [:]
                return ToolCall(name: name, arguments: jsonText(args))
            }
        }
        return parsePythonCalls(text)
    }

    static func jsonText(_ value: Any) -> String {
        if let s = value as? String { return s }  // already a JSON string
        guard JSONSerialization.isValidJSONObject(value), let d = try? JSONSerialization.data(withJSONObject: value) else { return "{}" }
        return String(decoding: d, as: UTF8.self)
    }

    /// `[name(a="x", b=2), other(c='y')]` or a single `name(...)`.
    static func parsePythonCalls(_ text: String) -> [ToolCall] {
        var s = Substring(text)
        if s.hasPrefix("[") { s = s.dropFirst() }
        if s.hasSuffix("]") { s = s.dropLast() }
        var calls: [ToolCall] = []
        var i = s.startIndex
        func skipSpace() { while i < s.endIndex, s[i].isWhitespace || s[i] == "," { i = s.index(after: i) } }
        while true {
            skipSpace()
            guard i < s.endIndex else { break }
            let nameStart = i
            while i < s.endIndex, s[i].isLetter || s[i].isNumber || s[i] == "_" || s[i] == "." { i = s.index(after: i) }
            let name = String(s[nameStart..<i])
            guard !name.isEmpty, i < s.endIndex, s[i] == "(" else { break }
            i = s.index(after: i)
            var args: [String: Any] = [:]
            while i < s.endIndex {
                skipSpace()
                if i < s.endIndex, s[i] == ")" { i = s.index(after: i); break }
                let keyStart = i
                while i < s.endIndex, s[i] != "=" && s[i] != ")" { i = s.index(after: i) }
                let key = s[keyStart..<i].trimmingCharacters(in: .whitespaces)
                guard i < s.endIndex, s[i] == "=" else { break }
                i = s.index(after: i)
                while i < s.endIndex, s[i] == " " { i = s.index(after: i) }
                guard i < s.endIndex else { break }
                if s[i] == "\"" || s[i] == "'" {
                    let quote = s[i]
                    i = s.index(after: i)
                    var value = ""
                    while i < s.endIndex, s[i] != quote {
                        if s[i] == "\\", s.index(after: i) < s.endIndex { i = s.index(after: i) }
                        value.append(s[i])
                        i = s.index(after: i)
                    }
                    if i < s.endIndex { i = s.index(after: i) }
                    args[key] = value
                } else {
                    let vStart = i
                    while i < s.endIndex, s[i] != "," && s[i] != ")" { i = s.index(after: i) }
                    let raw = s[vStart..<i].trimmingCharacters(in: .whitespaces)
                    if let n = Int(raw) { args[key] = n }
                    else if let d = Double(raw) { args[key] = d }
                    else if raw == "True" || raw == "true" { args[key] = true }
                    else if raw == "False" || raw == "false" { args[key] = false }
                    else { args[key] = raw }
                }
            }
            calls.append(ToolCall(name: name, arguments: jsonText(args)))
        }
        return calls
    }
}
