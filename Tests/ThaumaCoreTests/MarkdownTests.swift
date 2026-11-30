import Foundation
import Testing
@testable import ThaumaCore

@Suite struct MarkdownParserTests {
    @Test func headingThenParagraphInOneBlock() {
        #expect(MarkdownParser.parse("## Title ##\nSome **bold** text\nnext line") == [
            .heading(level: 2, text: "Title"),
            .paragraph("Some **bold** text\nnext line"),
        ])
    }

    @Test func fencedCodeKeepsBlankLinesAndLanguage() {
        #expect(MarkdownParser.parse("```swift\nlet a = 1\n\nlet b = 2\n```") == [
            .code(language: "swift", code: "let a = 1\n\nlet b = 2", closed: true),
        ])
    }

    @Test func unclosedFenceIsStreamingCode() {
        #expect(MarkdownParser.parse("```py\nprint(1)") == [.code(language: "py", code: "print(1)", closed: false)])
    }

    @Test func nestedOrderedAndTaskLists() {
        let blocks = MarkdownParser.parse("1. One\n2. Two\n   - nested\n     continued\n- [x] done")
        guard case let .list(items) = blocks.first else { Issue.record("not a list"); return }
        #expect(items.map(\.ordinal) == [1, 2, nil, nil])
        #expect(items.map(\.depth) == [0, 0, 1, 0])
        #expect(items[2].text == "nested continued")
        #expect(items[3].checked == true && items[3].text == "done")
    }

    @Test func gfmTableWithAlignment() {
        let blocks = MarkdownParser.parse("| A | B | C |\n|:--|:-:|--:|\n| 1 | 2 | 3 |\n| 4 | 5 |")
        #expect(blocks == [.table(header: ["A", "B", "C"], alignments: [.leading, .center, .trailing],
                                  rows: [["1", "2", "3"], ["4", "5", ""]])])
    }

    @Test func quoteRuleAndParagraphBoundaries() {
        #expect(MarkdownParser.parse("> quoted\n> more\n\n---\nafter") == [
            .quote("quoted\nmore"), .rule, .paragraph("after"),
        ])
    }

    @Test func paragraphStopsAtListStart() {
        #expect(MarkdownParser.parse("Steps:\n- a\n- b").count == 2)
    }

    @Test func numberedSentenceIsNotAList() {
        #expect(MarkdownParser.parse("2024.Was a year") == [.paragraph("2024.Was a year")])
    }
}

@Suite struct SyntaxHighlighterTests {
    private func kinds(_ code: String, _ lang: String?) -> [(String, SyntaxHighlighter.Kind)] {
        SyntaxHighlighter.highlight(code, language: lang).filter { $0.kind != .plain }.map { ($0.text, $0.kind) }
    }

    @Test func swiftTokens() {
        let k = kinds("let x: Int = foo(42) // hi", "swift")
        #expect(k.map(\.0) == ["let", "Int", "foo", "42", "// hi"])
        #expect(k.map(\.1) == [.keyword, .type, .call, .number, .comment])
    }

    @Test func stringsWithEscapesAndRoundTrip() {
        let code = #"print("a \"q\" b") # done"#
        let segs = SyntaxHighlighter.highlight(code, language: "python")
        #expect(segs.map(\.text).joined() == code)
        #expect(segs.contains { $0.kind == .string && $0.text == #""a \"q\" b""# })
        #expect(segs.last?.kind == .comment)
    }

    @Test func unknownLanguageOnlyStringsAndNumbers() {
        let k = kinds("if x then 'y' 3", "brainfuck")
        #expect(k.map(\.1) == [.string, .number])
    }

    @Test func identifierDigitsAreNotNumbers() {
        #expect(kinds("var x2 = 1", "js").map(\.0) == ["var", "1"])
    }
}
