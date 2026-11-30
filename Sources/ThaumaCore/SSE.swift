import Foundation

public struct SSEEvent: Sendable, Equatable {
    public var event: String?
    public var data: String

    public init(event: String? = nil, data: String) {
        self.event = event
        self.data = data
    }
}

/// Minimal Server-Sent Events parser, fed one line at a time.
///
/// Both Anthropic and OpenAI-style APIs put each event's payload on a single `data:` line, so an
/// event is emitted as soon as its `data:` line arrives, without waiting for the blank separator
/// line. That is lower latency, and doesn't depend on whether the line reader reports blank lines.
public struct SSELineParser: Sendable {
    private var pendingEvent: String?

    public init() {}

    public mutating func feed(_ line: String) -> SSEEvent? {
        if line.isEmpty { pendingEvent = nil; return nil }
        if line.hasPrefix(":") { return nil }  // comment / keep-alive
        let field: Substring
        var value: Substring
        if let colon = line.firstIndex(of: ":") {
            field = line[..<colon]
            value = line[line.index(after: colon)...]
            if value.first == " " { value = value.dropFirst() }
        } else {
            field = Substring(line)
            value = ""
        }
        switch field {
        case "event":
            pendingEvent = String(value)
            return nil
        case "data":
            defer { pendingEvent = nil }
            return SSEEvent(event: pendingEvent, data: String(value))
        default:
            return nil
        }
    }
}
