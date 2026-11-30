import Foundation

/// Block-level markdown structure. Inline formatting (bold, italic, `code`, links, ~~strike~~)
/// stays in the strings and is rendered by Foundation's inline markdown parser in the UI.
public enum MDBlock: Hashable, Sendable {
    case heading(level: Int, text: String)
    case paragraph(String)
    /// `closed == false` while a fenced block is still streaming.
    case code(language: String?, code: String, closed: Bool)
    case list([MDListItem])
    case quote(String)
    case table(header: [String], alignments: [MDAlignment], rows: [[String]])
    case rule
}

public struct MDListItem: Hashable, Sendable {
    /// nil for bullets; the number as written for ordered items.
    public var ordinal: Int?
    public var depth: Int
    public var text: String
    /// nil unless it's a task item (`- [ ]` / `- [x]`).
    public var checked: Bool?
}

public enum MDAlignment: Hashable, Sendable { case leading, center, trailing }

/// A small, forgiving block parser for chat output: ATX headings, fenced code, lists (nested,
/// ordered, tasks), block quotes, GFM tables, rules and paragraphs. It runs on one streamed block
/// at a time, so it never sees the whole answer and costs O(block) per call.
public enum MarkdownParser {
    public static func parse(_ text: String) -> [MDBlock] {
        let lines = text.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        var blocks: [MDBlock] = []
        var i = 0
        while i < lines.count {
            let line = lines[i]
            if line.trimmingCharacters(in: .whitespaces).isEmpty { i += 1; continue }

            if let fence = fenceOpen(line) {
                var body: [String] = []
                var closed = false
                i += 1
                while i < lines.count {
                    if isFenceClose(lines[i], fence: fence.marker) { closed = true; i += 1; break }
                    body.append(lines[i])
                    i += 1
                }
                blocks.append(.code(language: fence.language, code: body.joined(separator: "\n"), closed: closed))
                continue
            }
            if let h = heading(line) {
                blocks.append(.heading(level: h.level, text: h.text)); i += 1; continue
            }
            if isRule(line) {
                blocks.append(.rule); i += 1; continue
            }
            if i + 1 < lines.count, line.contains("|"), let aligns = delimiterRow(lines[i + 1]) {
                let header = cells(line)
                var rows: [[String]] = []
                i += 2
                while i < lines.count, lines[i].contains("|"), !lines[i].trimmingCharacters(in: .whitespaces).isEmpty {
                    var row = cells(lines[i])
                    row += Array(repeating: "", count: max(0, header.count - row.count))
                    rows.append(Array(row.prefix(header.count)))
                    i += 1
                }
                let a = aligns + Array(repeating: MDAlignment.leading, count: max(0, header.count - aligns.count))
                blocks.append(.table(header: header, alignments: Array(a.prefix(header.count)), rows: rows))
                continue
            }
            if quoteContent(line) != nil {
                var parts: [String] = []
                while i < lines.count, let content = quoteContent(lines[i]) {
                    parts.append(content); i += 1
                }
                blocks.append(.quote(parts.joined(separator: "\n")))
                continue
            }
            if listItem(line) != nil {
                var items: [MDListItem] = []
                while i < lines.count {
                    let l = lines[i]
                    if let item = listItem(l) {
                        items.append(item); i += 1
                    } else if l.trimmingCharacters(in: .whitespaces).isEmpty {
                        // A blank line ends the list unless another item follows.
                        let next = lines[(i + 1)...].first { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
                        if let next, listItem(next) != nil { i += 1 } else { break }
                    } else if l.first == " " || l.first == "\t", !startsBlock(l), !items.isEmpty {
                        items[items.count - 1].text += " " + l.trimmingCharacters(in: .whitespaces)
                        i += 1
                    } else {
                        break
                    }
                }
                blocks.append(.list(items))
                continue
            }
            var para: [String] = []
            while i < lines.count, !lines[i].trimmingCharacters(in: .whitespaces).isEmpty {
                if !para.isEmpty, startsBlock(lines[i]) { break }
                if !para.isEmpty, i + 1 < lines.count, lines[i].contains("|"), delimiterRow(lines[i + 1]) != nil { break }
                para.append(lines[i])
                i += 1
            }
            blocks.append(.paragraph(para.joined(separator: "\n")))
        }
        return blocks
    }

    // MARK: Line classifiers

    static func startsBlock(_ line: String) -> Bool {
        fenceOpen(line) != nil || heading(line) != nil || isRule(line) || quoteContent(line) != nil || listItem(line) != nil
    }

    static func fenceOpen(_ line: String) -> (marker: String, language: String?)? {
        let t = line.drop(while: { $0 == " " })
        guard line.count - t.count <= 3 else { return nil }
        for marker in ["```", "~~~"] where t.hasPrefix(marker) {
            let run = String(t.prefix(while: { $0 == marker.first }))
            let info = t.dropFirst(run.count).trimmingCharacters(in: .whitespaces)
            let lang = info.split(separator: " ").first.map(String.init)
            return (run, lang?.isEmpty == false ? lang : nil)
        }
        return nil
    }

    static func isFenceClose(_ line: String, fence: String) -> Bool {
        let t = line.trimmingCharacters(in: .whitespaces)
        guard let c = fence.first, t.hasPrefix(fence) else { return false }
        return t.allSatisfy { $0 == c }
    }

    static func heading(_ line: String) -> (level: Int, text: String)? {
        let t = line.drop(while: { $0 == " " })
        let hashes = t.prefix(while: { $0 == "#" }).count
        guard (1...6).contains(hashes) else { return nil }
        let rest = t.dropFirst(hashes)
        guard rest.isEmpty || rest.first == " " else { return nil }
        var text = rest.trimmingCharacters(in: .whitespaces)
        while text.hasSuffix("#") { text.removeLast() }  // closing hashes
        return (hashes, text.trimmingCharacters(in: .whitespaces))
    }

    static func isRule(_ line: String) -> Bool {
        let t = line.filter { !$0.isWhitespace }
        guard t.count >= 3, let c = t.first, "-*_".contains(c) else { return false }
        return t.allSatisfy { $0 == c }
    }

    static func quoteContent(_ line: String) -> String? {
        let t = line.drop(while: { $0 == " " })
        guard t.first == ">" else { return nil }
        let rest = t.dropFirst()
        return String(rest.first == " " ? rest.dropFirst() : rest)
    }

    static func listItem(_ line: String) -> MDListItem? {
        let indent = line.prefix(while: { $0 == " " || $0 == "\t" })
            .reduce(0) { $0 + ($1 == "\t" ? 4 : 1) }
        let t = line.drop(while: { $0 == " " || $0 == "\t" })
        var ordinal: Int?
        var rest: Substring
        if let c = t.first, "-*+".contains(c), t.dropFirst().first == " " {
            rest = t.dropFirst(2)
        } else {
            let digits = t.prefix(while: \.isNumber)
            guard (1...9).contains(digits.count), let n = Int(digits) else { return nil }
            let after = t.dropFirst(digits.count)
            guard let d = after.first, d == "." || d == ")", after.dropFirst().first == " " else { return nil }
            ordinal = n
            rest = after.dropFirst(2)
        }
        var checked: Bool?
        if rest.hasPrefix("[ ] ") { checked = false; rest = rest.dropFirst(4) }
        else if rest.lowercased().hasPrefix("[x] ") { checked = true; rest = rest.dropFirst(4) }
        return MDListItem(ordinal: ordinal, depth: min(indent / 2, 4), text: rest.trimmingCharacters(in: .whitespaces), checked: checked)
    }

    static func cells(_ line: String) -> [String] {
        var t = line.trimmingCharacters(in: .whitespaces)
        if t.hasPrefix("|") { t.removeFirst() }
        if t.hasSuffix("|") && !t.hasSuffix("\\|") { t.removeLast() }
        var out: [String] = []
        var current = ""
        var escaped = false
        for ch in t {
            if escaped { current.append(ch); escaped = false; continue }
            if ch == "\\" { escaped = true; current.append(ch); continue }
            if ch == "|" { out.append(current.trimmingCharacters(in: .whitespaces)); current = ""; continue }
            current.append(ch)
        }
        out.append(current.trimmingCharacters(in: .whitespaces))
        return out
    }

    static func delimiterRow(_ line: String) -> [MDAlignment]? {
        let parts = cells(line)
        guard !parts.isEmpty else { return nil }
        var aligns: [MDAlignment] = []
        for p in parts {
            let core = p.trimmingCharacters(in: CharacterSet(charactersIn: ":"))
            guard !core.isEmpty, core.allSatisfy({ $0 == "-" }) else { return nil }
            switch (p.hasPrefix(":"), p.hasSuffix(":")) {
            case (true, true): aligns.append(.center)
            case (false, true): aligns.append(.trailing)
            default: aligns.append(.leading)
            }
        }
        return aligns
    }
}
