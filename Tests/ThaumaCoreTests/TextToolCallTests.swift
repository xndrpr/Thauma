import Foundation
import Testing
@testable import ThaumaCore

@Suite struct TextToolCallTests {
    /// Streams `text` in small chunks, like a model does.
    private func run(_ text: String, chunk: Int = 3) -> (visible: String, calls: [ToolCall]) {
        var f = TextToolCallFilter()
        var visible = ""
        var i = text.startIndex
        while i < text.endIndex {
            let j = text.index(i, offsetBy: chunk, limitedBy: text.endIndex) ?? text.endIndex
            visible += f.feed(String(text[i..<j]))
            i = j
        }
        visible += f.finish()
        return (visible, f.calls)
    }

    @Test func lfmPythonStyleCallIsHiddenAndParsed() {
        let r = run("Let me check.<|tool_call_start|>[web_fetch(url='https://github.com/ollama/ollama/releases/tag/v0.40.18', max_chars=15000)]<|tool_call_end|>")
        #expect(r.visible == "Let me check.")
        #expect(r.calls.count == 1)
        #expect(r.calls[0].name == "web_fetch")
        #expect(r.calls[0].string("url") == "https://github.com/ollama/ollama/releases/tag/v0.40.18")
    }

    @Test func multiplePythonCallsAndEscapes() {
        let r = run(#"<|tool_call_start|>[web_search(query="swift \"actors\""), web_search(query='ollama')]<|tool_call_end|>"#)
        #expect(r.calls.map { $0.string("query") } == [#"swift "actors""#, "ollama"])
        #expect(r.visible.isEmpty)
    }

    @Test func qwenHermesJSONCall() {
        let r = run("<tool_call>\n{\"name\": \"web_search\", \"arguments\": {\"query\": \"tallest building\"}}\n</tool_call>", chunk: 5)
        #expect(r.calls.first?.name == "web_search" && r.calls.first?.string("query") == "tallest building")
        #expect(r.visible.isEmpty)
    }

    @Test func mistralCallRunsToEnd() {
        let r = run(#"[TOOL_CALLS][{"name": "web_search", "arguments": {"query": "mac"}}]"#)
        #expect(r.calls.first?.string("query") == "mac")
    }

    @Test func ordinaryTextWithAngleBracketsPassesThrough() {
        let text = "Use <T> generics and a < b, or `<tool>` in prose. Done."
        let r = run(text, chunk: 2)
        #expect(r.visible == text)
        #expect(r.calls.isEmpty)
    }
}
