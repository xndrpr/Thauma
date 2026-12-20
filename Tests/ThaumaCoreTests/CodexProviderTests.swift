import Foundation
import Testing
@testable import ThaumaCore

@Suite struct CodexProviderTests {
    @Test func catalogAndLogin() throws {
        #expect(CodexProvider.usesChatGPT("Logged in using ChatGPT\n"))
        #expect(!CodexProvider.usesChatGPT("Logged in using an API key"))
        let data = Data("""
        {"models":[{"slug":"example","visibility":"list","display_name":"Example",
            "supported_reasoning_levels":[{"effort":"low"},{"effort":"medium"}],"input_modalities":["text","image"]},
            {"slug":"hidden","visibility":"hide"},{"slug":"example","visibility":"list"},
            {"slug":"--config","visibility":"list"}]}
        """.utf8)
        let models = CodexProvider().catalogModels(data)
        #expect(models.map(\.id) == ["codex/example"])
        #expect(models.first?.effortLevels == [.low, .medium])
        #expect(models.first?.supportsVision == true)
    }

    @Test func preservesContextAndRespectsSearch() throws {
        let provider = CodexProvider(fast: true)
        var chat = ChatRequest(model: "example", messages: [
            .init(role: .user, content: "Remember pear"), .init(role: .assistant, content: "Okay"),
            .init(role: .user, content: "Which fruit?", images: [Data([1,2,3])])
        ], effort: .medium)
        let prompt = try CodexProvider.prompt(chat)
        #expect(prompt.contains("Remember pear") && prompt.contains("Which fruit?"))
        #expect(!prompt.contains("AQID"))
        let url = URL(fileURLWithPath: "/nonexistent")
        let options = provider.modelOptions(chat, catalog: url)
        #expect(options.contains(#"web_search="disabled""#))
        #expect(options.contains(#"service_tier="fast""#))
        #expect(options.contains(#"model_reasoning_effort="medium""#))
        #expect(CodexProvider.arguments.contains("read-only"))
        #expect(CodexProvider.arguments.contains("--ephemeral"))
        chat.webSearch = true
        #expect(provider.modelOptions(chat, catalog: url).contains(#"web_search="live""#))
    }

    @Test func eventsRequireSuccessfulFinalAnswer() throws {
        var events = CodexProvider.Events()
        let item = #"{"type":"item.completed","item":{"type":"agent_message","phase":"final_answer","text":"answer"}}"# + "\n"
        let done = Data((#"{"type":"turn.completed"}"# + "\n").utf8)
        #expect(try events.receive(Data(item.replacingOccurrences(of: "final_answer", with: "commentary").utf8)) == nil)
        #expect(try events.receive(Data(item.utf8.prefix(16))) == nil)
        #expect(try events.receive(Data(item.utf8.dropFirst(16))) == nil)
        #expect(try events.receive(done) == "answer")
        var missing = CodexProvider.Events()
        #expect(throws: (any Error).self) { try missing.receive(done) }
    }

    @Test func shortcutsOnlyUseApprovedIndices() throws {
        let id = UUID()
        let tools = ShortcutTool.parseList("Play music (test) (\(id))\nInvalid\nOther (123)")
        #expect(tools.count == 1)
        #expect(tools.first?.name == "Play music (test)")
        #expect(ShortcutTool.instructions([]) == nil)
        #expect(ShortcutTool.instructions(tools)?.contains(id.uuidString) == false)
        #expect(ShortcutTool.proposal(#"{"den_shortcut":0}"#, enabled: tools)?.id == id)
        for input in [#"{"den_shortcut":-1}"#, #"{"den_shortcut":1}"#, #"{"den_shortcut":true}"#,
                      #"{"den_shortcut":0,"args":"foo"}"#, #"{"den_shortcut":"other"}"#,
                      #"Try {"den_shortcut":0}"#] {
            #expect(ShortcutTool.proposal(input, enabled: tools) == nil)
        }
    }
}
