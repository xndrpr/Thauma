import Foundation
import Testing
@testable import ThaumaCore

@Suite struct StreamingTextTests {
    /// Feeds text one character at a time, the worst case for boundary detection.
    private func streamed(_ s: String) -> StreamingText {
        var t = StreamingText()
        for c in s { t.append(String(c)) }
        return t
    }

    @Test func splitsParagraphs() {
        let t = streamed("One.\n\nTwo.\n\nThree")
        #expect(t.blocks.map(\.text) == ["One.", "Two."])
        #expect(t.tail == "Three")
        #expect(t.text == "One.\n\nTwo.\n\nThree")
    }

    @Test func doesNotSplitInsideCodeFence() {
        let src = "Intro\n\n```swift\nlet a = 1\n\nlet b = 2\n```\n\nAfter"
        let t = streamed(src)
        #expect(t.blocks.map(\.text) == ["Intro", "```swift\nlet a = 1\n\nlet b = 2\n```"])
        #expect(t.tail == "After")
    }

    @Test func extraBlankLinesDoNotCreateEmptyBlocks() {
        let t = streamed("A\n\n\n\nB\n\n")
        #expect(t.blocks.map(\.text) == ["A", "B"])
        #expect(t.tail.isEmpty)
    }

    @Test func blockIDsAreStable() {
        var t = StreamingText()
        t.append("A\n\nB")
        let first = t.blocks
        t.append(" more\n\nC")
        #expect(Array(t.blocks.prefix(first.count)) == first)
        #expect(t.blocks.map(\.id) == [0, 1])
    }
}

@Suite struct OllamaWireTests {
    @Test func decodesThinkingContentAndDone() throws {
        let lines = [
            #"{"message":{"role":"assistant","content":"","thinking":"Hmm"},"done":false}"#,
            #"{"message":{"role":"assistant","content":"Hi"},"done":false}"#,
            #"{"message":{"role":"assistant","content":""},"done":true,"prompt_eval_count":12,"eval_count":40,"eval_duration":500000000}"#,
        ]
        let events = try lines.flatMap { try JSONDecoder().decode(OllamaProvider.Chunk.self, from: Data($0.utf8)).events() }
        #expect(events == [.thinking("Hmm"), .text("Hi"), .done(Usage(inputTokens: 12, outputTokens: 40, tokensPerSecond: 80))])
    }

    @Test func surfacesServerError() {
        let chunk = try! JSONDecoder().decode(OllamaProvider.Chunk.self, from: Data(#"{"error":"model not found"}"#.utf8))
        #expect(throws: ProviderError.server("model not found")) { try chunk.events() }
    }

    @Test func encodesSystemPromptAndImages() throws {
        let req = ChatRequest(model: "m", messages: [ChatMessage(role: .user, content: "hi", images: [Data([1, 2])])], systemPrompt: "be brief")
        let json = OllamaProvider.body(req)
        let messages = json["messages"] as! [[String: Any]]
        #expect(messages.count == 2)
        #expect(messages[0]["role"] as? String == "system")
        #expect(messages[1]["images"] as? [String] == ["AQI="])
        #expect(json["stream"] as? Bool == true)
    }
}
