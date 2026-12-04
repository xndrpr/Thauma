import Foundation
import Testing
@testable import ThaumaCore

@Suite struct SSETests {
    @Test func emitsOnDataLineWithEventName() {
        var p = SSELineParser()
        #expect(p.feed("event: content_block_delta") == nil)
        #expect(p.feed(#"data: {"x":1}"#) == SSEEvent(event: "content_block_delta", data: #"{"x":1}"#))
        #expect(p.feed("") == nil)
        #expect(p.feed("data: [DONE]") == SSEEvent(event: nil, data: "[DONE]"))
    }

    @Test func ignoresCommentsAndUnknownFields() {
        var p = SSELineParser()
        #expect(p.feed(": keep-alive") == nil)
        #expect(p.feed("id: 7") == nil)
        #expect(p.feed("data:no-space") == SSEEvent(data: "no-space"))
    }
}

@Suite struct FuzzyTests {
    @Test func matchesSubsequenceCaseInsensitively() {
        #expect(FuzzyMatch.score("op55", in: "claude-opus-5-5") != nil)
        #expect(FuzzyMatch.score("OPUS", in: "Claude Opus 5.5") != nil)
        #expect(FuzzyMatch.score("xyz", in: "claude-opus-5-5") == nil)
    }

    @Test func ranksWordStartsAndPrefixesFirst() {
        let names = ["huihui_ai/qwen3.5-abliterated:9b", "claude-sonnet-5-5", "gpt-5-nano", "claude-opus-5-5"]
        #expect(FuzzyMatch.rank(names, query: "son", fields: { [$0] }).first == "claude-sonnet-5-5")
        #expect(FuzzyMatch.rank(names, query: "qwen", fields: { [$0] }).first == "huihui_ai/qwen3.5-abliterated:9b")
        #expect(FuzzyMatch.rank(names, query: "", fields: { [$0] }) == names)
    }
}

@Suite struct AnthropicBodyTests {
    let msgs = [ChatMessage(role: .user, content: "hi")]

    @Test func thinkingOnUsesSummarizedAdaptive() {
        let body = AnthropicProvider.body(ChatRequest(model: "claude-opus-5-5", messages: msgs, thinking: true),
                                          caps: .modern, fallbacks: true)
        #expect(body["thinking"] as? [String: String] == ["type": "adaptive", "display": "summarized"])
        #expect(body["fallbacks"] as? String == "default")
        #expect(body["stream"] as? Bool == true)
    }

    @Test func effortMapsToAdaptiveThinkingNeverDisabled() {
        for (effort, expected) in [(Effort.off, "low"), (.low, "low"), (.high, "high"), (.max, "max")] {
            let body = AnthropicProvider.body(ChatRequest(model: "claude-opus-5-5", messages: msgs, effort: effort),
                                              caps: .modern, fallbacks: false)
            #expect(body["thinking"] as? [String: String] == ["type": "adaptive", "display": "summarized"])
            #expect(body["output_config"] as? [String: String] == ["effort": expected])
        }
        #expect(AnthropicProvider.Caps.modern.effortLevels == [.low, .medium, .high, .max])
    }

    @Test func olderModelsUseBudgetAndNoEffort() {
        let old = AnthropicProvider.Caps(vision: true, adaptive: false, budget: true, lowEffort: false)
        let on = AnthropicProvider.body(ChatRequest(model: "claude-haiku-4-5", messages: msgs, effort: .high), caps: old, fallbacks: false)
        #expect((on["thinking"] as? [String: Any])?["budget_tokens"] as? Int == 16_000)
        let off = AnthropicProvider.body(ChatRequest(model: "claude-haiku-4-5", messages: msgs, effort: .off), caps: old, fallbacks: false)
        #expect(off["thinking"] == nil && off["output_config"] == nil)
        #expect(old.effortLevels == [.off, .high])
    }

    @Test func imagesBecomeBase64BlocksBeforeText() {
        let png = Data([0x89, 0x50, 0x4E, 0x47, 1, 2])
        let m = AnthropicProvider.message(ChatMessage(role: .user, content: "what's this", images: [png]))
        let content = m["content"] as! [[String: Any]]
        #expect(content.first?["type"] as? String == "image")
        #expect((content.first?["source"] as? [String: String])?["media_type"] == "image/png")
        #expect(content.last?["text"] as? String == "what's this")
    }

    @Test func decodesStreamEvents() throws {
        let delta = #"{"type":"content_block_delta","index":0,"delta":{"type":"thinking_delta","thinking":"Hmm"}}"#
        let e = try JSONDecoder().decode(AnthropicProvider.Event.self, from: Data(delta.utf8))
        #expect(e.delta?.thinking == "Hmm")
        let stop = #"{"type":"message_delta","delta":{"stop_reason":"refusal"},"usage":{"output_tokens":3}}"#
        let s = try JSONDecoder().decode(AnthropicProvider.Event.self, from: Data(stop.utf8))
        #expect(s.delta?.stopReason == "refusal" && s.usage?.outputTokens == 3)
    }
}

@Suite struct OpenAIBodyTests {
    @Test func systemFirstAndImagesAsDataURLs() {
        let req = ChatRequest(model: "gpt-x", messages: [ChatMessage(role: .user, content: "hi", images: [Data([0xFF, 0xD8, 0])])],
                              systemPrompt: "be brief")
        let body = OpenAICompatibleProvider.body(req)
        let messages = body["messages"] as! [[String: Any]]
        #expect(messages[0]["role"] as? String == "system")
        let parts = messages[1]["content"] as! [[String: Any]]
        let url = (parts[1]["image_url"] as? [String: String])?["url"]
        #expect(url?.hasPrefix("data:image/jpeg;base64,") == true)
    }

    @Test func thinkingOffSendsReasoningEffortNone() {
        let off = OpenAICompatibleProvider.body(ChatRequest(model: "m", messages: [], thinking: false))
        #expect(off["reasoning_effort"] as? String == "none")
        let on = OpenAICompatibleProvider.body(ChatRequest(model: "m", messages: [], effort: .medium))
        #expect(on["reasoning_effort"] as? String == "medium")
        let rejected = OpenAICompatibleProvider.body(ChatRequest(model: "m", messages: [], thinking: false), reasoningEffort: false)
        #expect(rejected["reasoning_effort"] == nil)
    }

    @Test func decodesReasoningVariants() throws {
        let a = try JSONDecoder().decode(OpenAICompatibleProvider.Chunk.self,
                                         from: Data(#"{"choices":[{"delta":{"reasoning_content":"r1"}}]}"#.utf8))
        let b = try JSONDecoder().decode(OpenAICompatibleProvider.Chunk.self,
                                         from: Data(#"{"choices":[{"delta":{"reasoning":"r2","content":"c"}}]}"#.utf8))
        #expect(a.choices?.first?.delta?.reasoningContent == "r1")
        #expect(b.choices?.first?.delta?.reasoning == "r2" && b.choices?.first?.delta?.content == "c")
    }
}

@Suite struct OllamaThinkTests {
    @Test func sendsThinkAndKeepAliveOnlyWhenSet() throws {
        let on = OllamaProvider.body(ChatRequest(model: "m", messages: [], thinking: false), keepAlive: "30m")
        #expect(on["think"] as? Bool == false)
        #expect(on["keep_alive"] as? String == "30m")
        let none = OllamaProvider.body(ChatRequest(model: "m", messages: []))
        #expect(none["think"] == nil)
    }

    @Test func gptOssGetsEffortLevelsInsteadOfOff() throws {
        func think(_ on: Bool) throws -> Any? {
            OllamaProvider.body(ChatRequest(model: "gpt-oss:20b", messages: [], thinking: on))["think"]
        }
        #expect(try think(false) as? String == "low")
        #expect(try think(true) as? String == "high")
        let medium = OllamaProvider.body(ChatRequest(model: "gpt-oss:20b", messages: [], effort: .medium))["think"]
        #expect(medium as? String == "medium")
        #expect(OllamaProvider.effortLevels(model: "gpt-oss:20b", thinking: true) == [.low, .medium, .high])
        #expect(OllamaProvider.effortLevels(model: "qwen3.8:27b", thinking: true) == [.off, .high])
    }

    @Test func reportedLevelsComeFromShow() throws {
        let json = #"{"capabilities":["thinking"],"thinking":{"values":[false,"low","medium","high","xhigh","max","turbo"],"default":"high"}}"#
        let show = try JSONDecoder().decode(OllamaProvider.Show.self, from: Data(json.utf8))
        let levels = try #require(show.thinking?.levels)
        #expect(levels == [.off, .low, .medium, .high, .xhigh, .max])
        #expect(OllamaProvider.effortLevels(model: "qwen4", thinking: true, reported: levels) == levels)
        let plain = try JSONDecoder().decode(OllamaProvider.Show.self, from: Data(#"{"capabilities":["thinking"]}"#.utf8))
        #expect(plain.thinking == nil)
    }

    @Test func leveledModelsGetLevelNamesAndFalseForOff() throws {
        let levels: [Effort] = [.off, .low, .high, .xhigh]
        func think(_ e: Effort) -> Any? {
            OllamaProvider.body(ChatRequest(model: "qwen4", messages: [], effort: e), levels: levels)["think"]
        }
        #expect(think(.off) as? Bool == false)
        #expect(think(.low) as? String == "low")
        #expect(think(.high) as? String == "high")
        #expect(think(.xhigh) as? String == "xhigh")
        #expect(think(.max) as? String == "xhigh")    // nearest supported
        #expect(think(.medium) as? String == "low")   // ties go to the faster level
        #expect(Effort.xhigh.label(in: levels) == "XHigh")
    }

    @Test func nearestEffortAndLabels() {
        #expect(Effort.nearest(.off, in: [.low, .medium, .high]) == .low)
        #expect(Effort.nearest(.max, in: [.low, .medium, .high]) == .high)
        #expect(Effort.nearest(.low, in: [.off, .high]) == .off)
        #expect(Effort.nearest(.medium, in: [.low, .high]) == .low)   // ties go to the faster level
        #expect(Effort.nearest(.low, in: []) == nil)
        #expect(Effort.high.label(in: [.off, .high]) == "On")
        #expect(Effort.high.label(in: [.low, .medium, .high]) == "High")
    }
}

@Suite struct ModelProfileTests {
    @Test func qwen4GetsTunedProfileOthersNone() {
        #expect(ModelProfile.forModel("qwen4:latest") == .qwen4)
        #expect(ModelProfile.forModel("Qwen4:27b") == .qwen4)
        #expect(ModelProfile.forModel("qwen3.8:27b") == nil)
        #expect(ModelProfile.forModel("inkling-2-mini:latest") == nil)
    }

    @Test func promptSaysNoWebOnlyWithoutSearch() {
        let day = Date(timeIntervalSince1970: 1_796_400_000)
        let offline = ModelProfile.qwen4.systemPrompt(today: day, searching: false)
        let online = ModelProfile.qwen4.systemPrompt(today: day, searching: true)
        #expect(offline.contains("You have no web access") && offline.contains("Today is"))
        #expect(!online.contains("no web access") && !online.contains("Today is"))
        #expect(online.contains("Put the answer first"))
    }

    @Test func samplingReachesOllamaOptions() {
        var r = ChatRequest(model: "qwen4:latest", messages: [])
        r.temperature = 0.3; r.topP = 0.8; r.minP = 0.05; r.maxOutputTokens = 16_000
        let options = OllamaProvider.body(r)["options"] as? [String: Any]
        #expect(options?["top_p"] as? Double == 0.8)
        #expect(options?["min_p"] as? Double == 0.05)
        #expect(options?["temperature"] as? Double == 0.3)
        #expect(options?["num_predict"] as? Int == 16_000)
    }
}
