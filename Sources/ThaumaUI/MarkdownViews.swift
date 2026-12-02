import AppKit
import SwiftUI
import ThaumaCore

// MARK: Answer

/// Renders a streamed answer as markdown.
///
/// Committed blocks (split by `StreamingText` at blank lines outside code fences) are parsed once
/// and are `Equatable`, so SwiftUI never re-evaluates them while tokens arrive. The tail is the only
/// view that changes per token. It uses the same identity (`blocks.count`) that it will have once
/// committed, so a paragraph finishing doesn't flash or re-transition.
struct AnswerView: View {
    let text: StreamingText
    let live: Bool
    let fade: FadeTracker
    /// Web sources for this answer; `[n]` in the text links to `sources[n-1]`.
    var sources: [URL] = []

    var body: some View {
        if !text.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                ForEach(text.blocks) { block in
                    MarkdownChunkView(source: linkCitations(block.text, sources), live: false).equatable()
                        .id(block.id)
                }
                if !text.tail.isEmpty {
                    LiveTailView(source: linkCitations(text.tail, sources), live: live, fade: fade)
                        .id(text.blocks.count)
                }
            }
        }
    }
}

/// Turns citation markers into markdown links to their sources: `[2]` → `[\[2\]](url)`. Also
/// normalizes gpt-oss's native `【2†L4-L9】` style. Lines inside code fences are left alone.
func linkCitations(_ text: String, _ sources: [URL]) -> String {
    guard !sources.isEmpty, text.contains("[") || text.contains("【") else { return text }
    var inFence = false
    return text.split(separator: "\n", omittingEmptySubsequences: false).map { lineSub -> String in
        let line = String(lineSub)
        if line.trimmingCharacters(in: .whitespaces).hasPrefix("```") { inFence.toggle(); return line }
        guard !inFence else { return line }
        var out = line.replacingOccurrences(of: "【(\\d+)[^】]*】", with: "[$1]", options: .regularExpression)
        let pattern = try! NSRegularExpression(pattern: "\\[(\\d{1,2})\\](?!\\()")
        let ns = out as NSString
        var result = ""
        var last = 0
        for m in pattern.matches(in: out, range: NSRange(location: 0, length: ns.length)) {
            result += ns.substring(with: NSRange(location: last, length: m.range.location - last))
            let n = Int(ns.substring(with: m.range(at: 1))) ?? 0
            if (1...sources.count).contains(n) {
                result += "[\\[\(n)\\]](\(sources[n - 1].absoluteString))"
            } else {
                result += ns.substring(with: m.range)
            }
            last = m.range.location + m.range.length
        }
        result += ns.substring(from: last)
        out = result
        return out
    }.joined(separator: "\n")
}

// MARK: Web search UI

/// "Searching “query”…" → "Searched “query” · 5 results", one line per search.
struct SearchActivityView: View {
    let searches: [SearchActivity]

    var body: some View {
        if !searches.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                ForEach(searches) { search in
                    if search.isCheck {
                        FactCheckRow(check: search)
                    } else {
                    HStack(spacing: 6) {
                        Image(systemName: search.isFetch ? "doc.text" : "globe")
                            .symbolEffect(.pulse, options: .repeating, isActive: search.state == .searching)
                        switch search.state {
                        case .searching:
                            Text(search.isFetch ? "Reading \(search.query)" : "Searching “\(search.query)”")
                        case .done where search.isFetch:
                            Text("Read \(search.query)")
                        case let .done(count):
                            Text("Searched “\(search.query)”") + Text(count > 0 ? " · \(count) results" : "").foregroundStyle(.tertiary)
                        case let .failed(message):
                            Text(search.isFetch ? message : "Search failed: \(message)").foregroundStyle(.red.opacity(0.85))
                        }
                    }
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    }
                }
            }
            .transition(.opacity)
        }
    }
}

/// "Checking facts…" → "Checked facts: `X` doesn't exist" (or "nothing contradicted"). The full evidence is in
/// the tooltip.
struct FactCheckRow: View {
    let check: SearchActivity

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "checkmark.shield")
                .symbolEffect(.pulse, options: .repeating, isActive: check.state == .searching)
            switch check.state {
            case .searching:
                Text("Checking facts…")
            case let .done(count) where count > 0:
                Text("Checked facts: ") + Text(check.detail).foregroundStyle(.tertiary)
            default:
                Text("Checked facts") + Text(" · nothing contradicted").foregroundStyle(.tertiary)
            }
        }
        .font(.system(size: 12, weight: .medium))
        .foregroundStyle(.secondary)
        .lineLimit(1)
        .help(check.detail.isEmpty ? "Specific names in the question were checked with tools; none was contradicted."
              : check.detail.replacingOccurrences(of: "; ", with: "\n"))
    }
}

/// Numbered source chips under an answer; clicking opens the page.
struct SourcesView: View {
    let sources: [SearchResult]

    var body: some View {
        FlowLayout(spacing: 6) {
            ForEach(Array(sources.enumerated()), id: \.offset) { i, source in
                Link(destination: source.url) {
                    HStack(spacing: 4) {
                        Text("\(i + 1)").foregroundStyle(.tertiary).monospacedDigit()
                        Text(source.domain).lineLimit(1)
                    }
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 8)
                    .frame(height: 22)
                    .background(.primary.opacity(0.06), in: .capsule)
                }
                .buttonStyle(.plain)
                .help(source.title)
            }
        }
    }
}

/// Left-to-right wrapping layout for chips.
struct FlowLayout: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, rowHeight: CGFloat = 0, maxX: CGFloat = 0
        for v in subviews {
            let size = v.sizeThatFits(.unspecified)
            if x > 0, x + size.width > width { x = 0; y += rowHeight + spacing; rowHeight = 0 }
            x += size.width + spacing
            maxX = max(maxX, x - spacing)
            rowHeight = max(rowHeight, size.height)
        }
        return CGSize(width: min(maxX, width), height: y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, rowHeight: CGFloat = 0
        for v in subviews {
            let size = v.sizeThatFits(.unspecified)
            if x > bounds.minX, x + size.width > bounds.maxX { x = bounds.minX; y += rowHeight + spacing; rowHeight = 0 }
            v.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}

/// One streamed chunk, which may hold several markdown blocks (e.g. a heading and its paragraph).
struct MarkdownChunkView: View, Equatable {
    let source: String
    let live: Bool
    var lastInline: Text?

    nonisolated static func == (a: Self, b: Self) -> Bool { a.source == b.source && a.live == b.live && a.lastInline == nil && b.lastInline == nil }

    var body: some View {
        let blocks = MarkdownParser.parse(source)
        VStack(alignment: .leading, spacing: 10) {
            ForEach(Array(blocks.enumerated()), id: \.offset) { index, block in
                MDBlockView(block: block, selectable: !live,
                            overrideInline: index == blocks.count - 1 ? lastInline : nil)
            }
        }
    }
}

/// The growing end of the answer. Newly arrived characters fade in over ~0.25 s via a
/// TextRenderer; a TimelineView drives redraws only while text is arriving.
struct LiveTailView: View {
    let source: String
    let live: Bool
    let fade: FadeTracker

    var body: some View {
        if live {
            let display = closeDanglingMarkers(source)
            let blocks = MarkdownParser.parse(display)
            let inline = blocks.last.flatMap(Self.trailingInline)
            let pieces = inline.map { fade.pieces(for: $0, blockIndex: blocks.count) }
            TimelineView(.animation(minimumInterval: nil, paused: !fade.isFading)) { context in
                MarkdownChunkView(source: display, live: true,
                                  lastInline: pieces.map { fadingText($0) })
                    .textRenderer(FadeInRenderer(now: context.date.timeIntervalSinceReferenceDate))
            }
        } else {
            MarkdownChunkView(source: source, live: false)
        }
    }

    /// The inline text of the block being written (paragraph, heading, quote): the part that grows.
    static func trailingInline(_ block: MDBlock) -> String? {
        switch block {
        case let .paragraph(s), let .quote(s), let .heading(_, s): s
        default: nil
        }
    }

    private func fadingText(_ pieces: [FadeTracker.Piece]) -> Text {
        pieces.reduce(Text(verbatim: "")) { acc, piece in
            let t = Text(piece.text)
            return Text("\(acc)\(piece.arrival.map { t.customAttribute(Arrival(time: $0)) } ?? t)")
        }
    }
}

/// While streaming, close an unbalanced `**`, `` ` `` or `~~` so text is styled as it arrives
/// instead of showing raw markers that flip to formatting when the closer lands.
func closeDanglingMarkers(_ s: String) -> String {
    guard let lastLine = s.split(separator: "\n", omittingEmptySubsequences: false).last,
          !lastLine.hasPrefix("```") else { return s }
    var out = s
    let fenceCount = s.components(separatedBy: "```").count - 1
    guard fenceCount % 2 == 0 else { return s }  // inside a code fence
    let code = s.components(separatedBy: "`").count - 1
    if code % 2 == 1 { out += "`"; return out }
    if (s.components(separatedBy: "**").count - 1) % 2 == 1, !s.hasSuffix("**") { out += "**" }
    if (s.components(separatedBy: "~~").count - 1) % 2 == 1, !s.hasSuffix("~~") { out += "~~" }
    return out
}

// MARK: Fade-in

struct Arrival: TextAttribute {
    var time: TimeInterval
}

struct FadeInRenderer: TextRenderer {
    var now: TimeInterval
    static let duration: TimeInterval = 0.24

    func draw(layout: Text.Layout, in context: inout GraphicsContext) {
        for line in layout {
            for run in line {
                if let arrival = run[Arrival.self] {
                    var c = context
                    let p = max(0, min(1, (now - arrival.time) / Self.duration))
                    c.opacity = p * (2 - p)  // ease-out
                    c.draw(run)
                } else {
                    context.draw(run)
                }
            }
        }
    }
}

/// Remembers when each piece of the live block's rendered text arrived, so the renderer can fade
/// just the new characters. Lives on the Turn; not observed (it's derived per render).
final class FadeTracker {
    struct Piece {
        let text: AttributedString
        let arrival: TimeInterval?
    }

    private var blockIndex = -1
    private var settledLength = 0
    private var arrivals: [(offset: Int, time: TimeInterval)] = []
    private var lastLength = 0
    private(set) var isFading = false

    func pieces(for markdown: String, blockIndex index: Int) -> [Piece] {
        let attr = styledInline(markdown)
        let length = attr.characters.count
        let now = Date.timeIntervalSinceReferenceDate
        if index != blockIndex {
            blockIndex = index
            settledLength = 0
            arrivals = [(0, now)]
            lastLength = length
        } else if length > lastLength {
            arrivals.append((lastLength, now))
            lastLength = length
        } else if length < lastLength {
            // Markup re-flowed (e.g. a closer landed): don't fade old text again.
            lastLength = length
            arrivals = arrivals.filter { $0.offset < length }
        }
        // Arrivals older than the fade are fully opaque: fold them into the settled prefix.
        while let first = arrivals.first, now - first.time > FadeInRenderer.duration {
            arrivals.removeFirst()
            settledLength = arrivals.first?.offset ?? length
        }
        isFading = !arrivals.isEmpty

        var pieces: [Piece] = []
        let bounds = [(min(settledLength, length), nil as TimeInterval?)] + arrivals.map { (min($0.offset, length), Optional($0.time)) }
        var start = 0
        var currentArrival: TimeInterval?
        for (offset, time) in bounds {
            if offset > start { pieces.append(Piece(text: slice(attr, start, offset), arrival: currentArrival)) }
            start = max(start, offset)
            currentArrival = time
        }
        if start < length { pieces.append(Piece(text: slice(attr, start, length), arrival: currentArrival)) }
        return pieces
    }

    private func slice(_ a: AttributedString, _ from: Int, _ to: Int) -> AttributedString {
        let s = a.characters.index(a.startIndex, offsetBy: from)
        let e = a.characters.index(a.startIndex, offsetBy: to)
        return AttributedString(a[s..<e])
    }
}

// MARK: Blocks

struct MDBlockView: View {
    let block: MDBlock
    let selectable: Bool
    var overrideInline: Text?

    var body: some View {
        switch block {
        case let .heading(level, text):
            inline(text)
                .font(.system(size: [22, 19, 16, 15, 14, 13][min(level, 6) - 1], weight: .semibold))
                .padding(.top, level <= 2 ? 6 : 2)
        case let .paragraph(text):
            inline(text).font(.system(size: 15)).lineSpacing(3)
        case let .quote(text):
            HStack(alignment: .top, spacing: 10) {
                Capsule().fill(.tertiary).frame(width: 3)
                inline(text).font(.system(size: 15)).lineSpacing(3).foregroundStyle(.secondary)
            }
            .fixedSize(horizontal: false, vertical: true)
        case let .list(items):
            VStack(alignment: .leading, spacing: 5) {
                ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        marker(item).frame(minWidth: 16, alignment: .trailing)
                        styled(Text(styledInline(item.text))).font(.system(size: 15)).lineSpacing(3)
                    }
                    .padding(.leading, CGFloat(item.depth) * 18)
                }
            }
        case let .code(language, code, closed):
            CodeBlockView(language: language, code: code, closed: closed, selectable: selectable)
        case let .table(header, alignments, rows):
            TableBlockView(header: header, alignments: alignments, rows: rows, selectable: selectable)
        case .rule:
            Divider().padding(.vertical, 4)
        }
    }

    private func inline(_ s: String) -> some View {
        styled(overrideInline ?? Text(styledInline(s)))
    }

    private func styled(_ text: Text) -> some View {
        text
            .foregroundStyle(.primary)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .modifier(Selectable(enabled: selectable))
    }

    @ViewBuilder
    private func marker(_ item: MDListItem) -> some View {
        if let checked = item.checked {
            Image(systemName: checked ? "checkmark.square.fill" : "square")
                .font(.system(size: 13)).foregroundStyle(checked ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
        } else if let n = item.ordinal {
            Text("\(n).").font(.system(size: 15).monospacedDigit()).foregroundStyle(.secondary)
        } else {
            Text(["•", "◦", "▪︎", "•", "◦"][min(item.depth, 4)]).font(.system(size: 15)).foregroundStyle(.secondary)
        }
    }
}

/// `.textSelection` is costly on text that changes every frame; enable it once text is final.
struct Selectable: ViewModifier {
    let enabled: Bool
    func body(content: Content) -> some View {
        if enabled { content.textSelection(.enabled) } else { content }
    }
}

/// Inline markdown → AttributedString, with inline `code` in SF Mono and a code tint.
func styledInline(_ s: String) -> AttributedString {
    var attr = (try? AttributedString(markdown: s, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)))
        ?? AttributedString(s)
    for run in attr.runs where run.inlinePresentationIntent?.contains(.code) == true {
        attr[run.range].font = .system(size: 13.5, design: .monospaced)
        attr[run.range].foregroundColor = CodeTheme.inlineCode
    }
    return attr
}

// MARK: Code blocks

struct CodeBlockView: View {
    let language: String?
    let code: String
    let closed: Bool
    let selectable: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(language ?? "code")
                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                    .foregroundStyle(.secondary)
                Spacer()
                CopyButton(text: code)
                    .opacity(closed ? 1 : 0)
            }
            .padding(.horizontal, 12)
            .frame(height: 30)

            // Long lines wrap. A horizontal ScrollView per code block is an NSScrollView each,
            // which measured ~90 MB extra on an answer with five code blocks.
            Text(CodeTheme.highlight(code, language: language))
                .font(.system(size: 12.5, design: .monospaced))
                .lineSpacing(2.5)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .modifier(Selectable(enabled: selectable))
                .padding(.horizontal, 12)
                .padding(.bottom, 12)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.primary.opacity(0.055), in: .rect(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(.primary.opacity(0.07)))
    }
}

/// Copy feedback without view state: a shared, observable "last copied" marker.
@MainActor
@Observable
final class CopyFeedback {
    static let shared = CopyFeedback()
    private(set) var copied: Int?
    @ObservationIgnored private var resetTask: Task<Void, Never>?

    func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        copied = text.hashValue
        resetTask?.cancel()
        resetTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(1.6))
            guard !Task.isCancelled else { return }
            withAnimation(.smooth(duration: 0.2)) { self?.copied = nil }
        }
    }
}

struct CopyButton: View {
    let text: String

    var body: some View {
        let done = CopyFeedback.shared.copied == text.hashValue
        Button {
            withAnimation(.smooth(duration: 0.2)) { CopyFeedback.shared.copy(text) }
        } label: {
            Label(done ? "Copied" : "Copy", systemImage: done ? "checkmark" : "doc.on.doc")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(done ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                .contentTransition(.symbolEffect(.replace))
        }
        .buttonStyle(.plain)
        .help("Copy code")
    }
}

enum CodeTheme {
    /// Xcode-like palette, adapting to light and dark appearance.
    static func color(light: UInt32, dark: UInt32) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            let hex = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? dark : light
            return NSColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                           blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
        })
    }

    static let keyword = color(light: 0xAD3DA4, dark: 0xFF7AB2)
    static let string = color(light: 0xD12F1B, dark: 0xFF8170)
    static let comment = color(light: 0x707F8C, dark: 0x7F8C98)
    static let number = color(light: 0x272AD8, dark: 0xD9C97C)
    static let type = color(light: 0x0B4F79, dark: 0x6BDFFF)
    static let call = color(light: 0x326D74, dark: 0x67B7A4)
    static let inlineCode = color(light: 0xB4402F, dark: 0xFF9E8A)

    static func highlight(_ code: String, language: String?) -> AttributedString {
        var out = AttributedString()
        for segment in SyntaxHighlighter.highlight(code, language: language) {
            var piece = AttributedString(segment.text)
            switch segment.kind {
            case .plain: break
            case .keyword: piece.foregroundColor = keyword
            case .string: piece.foregroundColor = string
            case .comment: piece.foregroundColor = comment
            case .number: piece.foregroundColor = number
            case .type: piece.foregroundColor = type
            case .call: piece.foregroundColor = call
            }
            out += piece
        }
        return out
    }
}

// MARK: Tables

struct TableBlockView: View {
    let header: [String]
    let alignments: [MDAlignment]
    let rows: [[String]]
    let selectable: Bool

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            Grid(alignment: .leading, horizontalSpacing: 18, verticalSpacing: 7) {
                GridRow {
                    ForEach(header.indices, id: \.self) { i in
                        cell(header[i], i).fontWeight(.semibold).gridColumnAlignment(alignment(i))
                    }
                }
                Divider().gridCellUnsizedAxes(.horizontal)
                ForEach(rows.indices, id: \.self) { r in
                    GridRow {
                        ForEach(header.indices, id: \.self) { i in
                            cell(i < rows[r].count ? rows[r][i] : "", i)
                        }
                    }
                }
            }
            .padding(.vertical, 4)
        }
        .modifier(Selectable(enabled: selectable))
    }

    private func cell(_ s: String, _ i: Int) -> Text {
        Text(styledInline(s)).font(.system(size: 14))
    }

    private func alignment(_ i: Int) -> HorizontalAlignment {
        switch alignments[safe: i] ?? .leading {
        case .leading: .leading
        case .center: .center
        case .trailing: .trailing
        }
    }
}

extension Array {
    subscript(safe i: Int) -> Element? { indices.contains(i) ? self[i] : nil }
}
