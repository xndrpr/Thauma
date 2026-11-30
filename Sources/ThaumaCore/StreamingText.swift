import Foundation

/// Accumulates streamed text as immutable completed blocks plus a growing tail.
///
/// A block is committed at a blank line that is *outside* a fenced code block, so the UI can
/// render committed blocks once and only re-lay out the tail on each token. This keeps per-token
/// work proportional to the current paragraph, not the whole answer.
public struct StreamingText: Sendable, Hashable {
    public struct Block: Identifiable, Sendable, Hashable {
        public let id: Int
        public let text: String
    }

    public private(set) var blocks: [Block] = []
    public private(set) var tail: String = ""
    public private(set) var text: String = ""

    public init() {}

    public init(_ text: String) {
        append(text)
    }

    public var isEmpty: Bool { text.isEmpty }

    public mutating func append(_ chunk: String) {
        guard !chunk.isEmpty else { return }
        text += chunk
        tail += chunk
        while let split = Self.blockBoundary(in: tail) {
            let head = tail[..<split.lowerBound]
            if !head.allSatisfy(\.isNewline) {
                blocks.append(Block(id: blocks.count, text: String(head)))
            }
            tail = String(tail[split.upperBound...])
        }
    }

    /// First "\n\n" outside a code fence, considering only complete lines.
    /// The tail never starts inside a fence, because we never split inside one.
    static func blockBoundary(in s: String) -> Range<String.Index>? {
        var inFence = false
        var lineStart = s.startIndex
        while let newline = s[lineStart...].firstIndex(of: "\n") {
            let line = s[lineStart..<newline].drop(while: { $0 == " " })
            if line.hasPrefix("```") || line.hasPrefix("~~~") { inFence.toggle() }
            let next = s.index(after: newline)
            if !inFence, next < s.endIndex, s[next] == "\n" {
                return newline..<s.index(after: next)
            }
            lineStart = next
        }
        return nil
    }
}
