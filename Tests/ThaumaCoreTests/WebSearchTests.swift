import Foundation
import Testing
@testable import ThaumaCore

@Suite struct DuckDuckGoParserTests {
    // Trimmed from a real html.duckduckgo.com response (structure as of 2026-11).
    let html = """
    <div class="results">
    <div class="result results_links results_links_deep result--ad ">
      <h2 class="result__title"><a rel="nofollow" class="result__a" href="https://ads.example.com/x">Sponsored</a></h2>
    </div>
    <div class="result results_links results_links_deep web-result ">
      <h2 class="result__title"><a rel="nofollow" class="result__a" href="https://developer.apple.com/documentation/swift/actor">Actor | Apple Developer &amp; Docs</a></h2>
      <a class="result__snippet" href="https://developer.apple.com/documentation/swift/actor">The <b>Actor</b> protocol generalizes over all <b>actor</b> types.</a>
    </div>
    <div class="result results_links results_links_deep web-result ">
      <h2 class="result__title"><a rel="nofollow" class="result__a" href="//duckduckgo.com/l/?uddg=https%3A%2F%2Fdocs.swift.org%2Fconcurrency%2F&amp;rut=abc">Concurrency</a></h2>
      <a class="result__snippet" href="x">Swift has built&#x27;in support.</a>
    </div>
    </div>
    """

    @Test func parsesOrganicResultsAndSkipsAds() {
        let r = DuckDuckGoSearch.parse(html)
        #expect(r.count == 2)
        #expect(r[0].title == "Actor | Apple Developer & Docs")
        #expect(r[0].snippet == "The Actor protocol generalizes over all actor types.")
        #expect(r[0].domain == "developer.apple.com")
    }

    @Test func resolvesRedirectLinks() {
        let r = DuckDuckGoSearch.parse(html)
        #expect(r[1].url.absoluteString == "https://docs.swift.org/concurrency/")
        #expect(r[1].snippet == "Swift has built'in support.")
    }
}

@Suite struct SearXNGParserTests {
    @Test func parsesJSONResults() {
        let json = #"{"results":[{"title":"A","url":"https://a.example/x","content":"alpha"},{"title":"bad"},{"title":"rel","url":"http:///go/v1/AcGeo"},{"title":"rel2","url":"/go/v1/x"}]}"#
        let r = SearXNGSearch.parse(Data(json.utf8))
        #expect(r == [SearchResult(title: "A", url: URL(string: "https://a.example/x")!, snippet: "alpha")])
    }
}

@Suite struct BraveParserTests {
    @Test func parsesWebResultsAndStripsHighlights() {
        let json = #"{"type":"search","web":{"results":[{"title":"Ollama <strong>Releases</strong>","url":"https://github.com/ollama/ollama/releases","description":"Get up &amp; running with <strong>Ollama</strong>."}]}}"#
        #expect(BraveSearch.parse(Data(json.utf8)) == [SearchResult(
            title: "Ollama Releases", url: URL(string: "https://github.com/ollama/ollama/releases")!,
            snippet: "Get up & running with Ollama.")])
        #expect(BraveSearch.parse(Data(#"{"type":"search"}"#.utf8)).isEmpty)
    }
}

@Suite struct PageReaderTests {
    @Test func extractsArticleTextWithoutScriptsOrNav() {
        let html = """
        <html><nav>Home About Contact Pricing Login and other long menu text here</nav>
        <script>var x = "do not include this script content at all please";</script>
        <article><h1>Rayleigh scattering explains the colour of the sky</h1>
        <p>Short.</p><p>Sunlight scatters off nitrogen and oxygen molecules, and shorter wavelengths scatter far more strongly.</p>
        """ + String(repeating: "<p>Filler paragraph that is long enough to be kept by the reader heuristics.</p>", count: 10) + "</article></html>"
        let text = PageReader.readableText(html)
        #expect(text.contains("Sunlight scatters off nitrogen"))
        #expect(text.contains("## Rayleigh scattering"))
        #expect(!text.contains("do not include"))
        #expect(!text.contains("Home About"))
        #expect(text.components(separatedBy: "Filler paragraph").count == 2)   // repeats collapse to one
    }

    @Test func keepsShortFactsVersionsAndTables() {
        // The old reader dropped every line under 30 characters, which threw away exactly these.
        let html = "<main>" + String(repeating: "<p>Some long introduction text for the release notes page.</p>", count: 8) + """
        <h2>v0.40.19</h2><span>Latest</span><p>Nov 26</p>
        <ul><li>Faster prefill</li><li>Fix crash</li></ul>
        <table><tr><th>Plan</th><th>Price</th></tr><tr><td>Pro</td><td>$15/month</td></tr></table>
        </main>
        """
        let text = PageReader.readableText(html)
        for fact in ["## v0.40.19", "Latest", "Nov 26", "- Faster prefill", "Plan | Price", "Pro | $15/month"] {
            #expect(text.contains(fact), "missing \(fact)")
        }
    }

    @Test func truncatesLongPagesVisibly() {
        let html = "<main>" + (0..<500).map { "<p>Line number \($0) with some text.</p>" }.joined() + "</main>"
        let text = PageReader.readableText(html, limit: 1_000)
        #expect(text.count < 1_100 && text.hasSuffix("[…page truncated]"))
    }

    @Test func decodesNumericEntities() {
        #expect(HTML.decodeEntities("caf&#233; &#x1F600; &amp;") == "café 😀 &")
    }
}

@Suite struct GitHubReaderTests {
    @Test func recognisesRepoAndReleaseURLsOnly() {
        #expect(PageReader.githubRepo(URL(string: "https://github.com/ollama/ollama/releases")!) == "ollama/ollama")
        #expect(PageReader.githubRepo(URL(string: "https://github.com/ollama/ollama/releases/tag/v0.40.19")!) == "ollama/ollama")
        #expect(PageReader.githubRepo(URL(string: "https://github.com/jordanbaird/Ice")!) == "jordanbaird/Ice")
        #expect(PageReader.githubRepo(URL(string: "https://github.com/ollama/ollama/issues/1")!) == nil)
        #expect(PageReader.githubRepo(URL(string: "https://example.com/a/b")!) == nil)
    }

    @Test func marksLatestStableAndPreReleases() {
        let info = Data(#"{"description":"Run models","stargazers_count":170000,"pushed_at":"2026-11-30T10:00:00Z","archived":false,"license":{"spdx_id":"MIT"}}"#.utf8)
        let releases = Data(#"[{"tag_name":"v0.40.20-rc0","prerelease":true,"published_at":"2026-11-28T00:00:00Z","body":"rc"},{"tag_name":"v0.40.19","prerelease":false,"published_at":"2026-11-26T00:00:00Z","body":"- inkling2 faster\r\n- llama-server bump"},{"tag_name":"v0.40.18","prerelease":false,"published_at":"2026-11-24T00:00:00Z","body":""}]"#.utf8)
        let text = PageReader.formatGitHub(repo: "ollama/ollama", info: info, releases: releases)!
        #expect(text.contains("v0.40.20-rc0 · PRE-RELEASE · published 2026-11-28"))
        #expect(text.contains("v0.40.19 · STABLE · LATEST STABLE · published 2026-11-26"))
        #expect(text.contains("v0.40.18 · stable · published 2026-11-24"))
        #expect(text.contains("Stars: 170000") && text.contains("license: MIT"))
        #expect(text.contains("inkling2 faster / - llama-server bump"))
    }

    @Test func flagsArchivedRepos() {
        let info = Data(#"{"stargazers_count":12,"archived":true}"#.utf8)
        #expect(PageReader.formatGitHub(repo: "a/b", info: info, releases: Data("[]".utf8))!.contains("ARCHIVED"))
    }
}

@Suite struct ToolCallWireTests {
    @Test func ollamaToolCallsAndToolMessages() {
        let line = #"{"message":{"role":"assistant","content":"","tool_calls":[{"function":{"name":"web_search","arguments":{"query":"swift 6.4"}}}]},"done":false}"#
        let calls = OllamaProvider.toolCalls(inLine: line)
        #expect(calls.count == 1 && calls[0].name == "web_search" && calls[0].string("query") == "swift 6.4")

        let req = ChatRequest(model: "gpt-oss:20b", messages: [
            ChatMessage(role: .user, content: "q"),
            ChatMessage(role: .assistant, content: "", toolCalls: calls, thinking: "need to search"),
            ChatMessage(role: .tool, content: "[1] result", toolCallID: calls[0].id, toolName: "web_search"),
        ], webSearch: true)
        let body = OllamaProvider.body(req)
        let msgs = body["messages"] as! [[String: Any]]
        let fn = ((msgs[1]["tool_calls"] as! [[String: Any]])[0]["function"] as! [String: Any])
        #expect((fn["arguments"] as? [String: String]) == ["query": "swift 6.4"])
        #expect(msgs[1]["thinking"] as? String == "need to search")
        #expect(msgs[2]["role"] as? String == "tool" && msgs[2]["tool_name"] as? String == "web_search")
        #expect((body["tools"] as? [[String: Any]])?.count == 2)
    }

    @Test func openAIStreamedToolCallFragmentsAccumulate() throws {
        var acc = OpenAICompatibleProvider.ToolCallAccumulator()
        for raw in [#"{"choices":[{"delta":{"tool_calls":[{"index":0,"id":"call_1","function":{"name":"web_search","arguments":""}}]}}]}"#,
                    #"{"choices":[{"delta":{"tool_calls":[{"index":0,"function":{"arguments":"{\"query\":"}}]}}]}"#,
                    #"{"choices":[{"delta":{"tool_calls":[{"index":0,"function":{"arguments":"\"mac\"}"}}]}}]}"#] {
            let chunk = try JSONDecoder().decode(OpenAICompatibleProvider.Chunk.self, from: Data(raw.utf8))
            for part in chunk.choices?.first?.delta?.toolCalls ?? [] { acc.add(part) }
        }
        #expect(acc.calls == [ToolCall(id: "call_1", name: "web_search", arguments: #"{"query":"mac"}"#)])
    }

    @Test func openAIEchoesToolCallsAndResults() {
        let call = ToolCall(id: "c1", name: "web_search", arguments: #"{"query":"x"}"#)
        let body = OpenAICompatibleProvider.body(ChatRequest(model: "m", messages: [
            ChatMessage(role: .assistant, content: "", toolCalls: [call]),
            ChatMessage(role: .tool, content: "r", toolCallID: "c1", toolName: "web_search"),
        ], webSearch: true))
        let msgs = body["messages"] as! [[String: Any]]
        #expect((msgs[0]["tool_calls"] as? [[String: Any]])?.first?["id"] as? String == "c1")
        #expect(msgs[1]["tool_call_id"] as? String == "c1")
    }

    @Test func anthropicUsesServerSideSearch() throws {
        let body = AnthropicProvider.body(ChatRequest(model: "claude-opus-5-5", messages: [ChatMessage(role: .user, content: "q")], webSearch: true),
                                          caps: .modern, fallbacks: false)
        let tool = (body["tools"] as? [[String: Any]])?.first
        #expect(tool?["type"] as? String == "web_search_20260209")
        #expect(AnthropicProvider.webSearchToolType("claude-haiku-4-5") == "web_search_20250305")

        let start = #"{"type":"content_block_start","index":2,"content_block":{"type":"web_search_tool_result","tool_use_id":"x","content":[{"type":"web_search_result","url":"https://a.example","title":"A"}]}}"#
        let e = try JSONDecoder().decode(AnthropicProvider.Event.self, from: Data(start.utf8))
        #expect(e.contentBlock?.results?.first?.url == "https://a.example")
        let failed = #"{"type":"content_block_start","index":2,"content_block":{"type":"web_search_tool_result","content":{"type":"web_search_tool_result_error","error_code":"max_uses_exceeded"}}}"#
        #expect(try JSONDecoder().decode(AnthropicProvider.Event.self, from: Data(failed.utf8)).contentBlock?.results == nil)
    }

    @Test func formatsNumberedResultsWithDatesForTheModel() {
        let r = SearchResult(title: "T", url: URL(string: "https://t.example")!, snippet: "s", published: "2026-11-26")
        let text = WebSearchTool.format([(n: 3, result: r)], pages: [r.url: "page"])
        #expect(text == "[3] T\nURL: https://t.example\nPublished: 2026-11-26\ns\nPage content:\npage")
    }
}
