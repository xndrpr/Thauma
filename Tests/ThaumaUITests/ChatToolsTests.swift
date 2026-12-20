import Foundation
import Testing
import ThaumaCore
@testable import ThaumaUI

@Suite @MainActor struct ChatToolsTests {
    @Test(.enabled(if: ProcessInfo.processInfo.environment["DEN_TEST_CODEX"] == "1"))
    func chatGPTProposesWithoutRunning() async throws {
        let session = ChatSession(providers: [CodexProvider(fast: true)])
        session.persistsSettings = false
        session.searchEnabled = false
        session.effort = .low
        await session.refreshModels()
        let model = try #require(session.availableModels.first { $0.name == "gpt-6.1-terra" })
        session.select(model)
        let fixture = try JSONDecoder().decode(ShortcutTool.self,
            from: Data(#"{"id":"338215CB-3D21-4AAB-9D8E-3BA081ACCE00","name":"Pause playback"}"#.utf8))
        session.enabledShortcuts = [fixture]
        session.send("Please pause the music with my saved shortcut.")
        while session.isStreaming { try await Task.sleep(for: .milliseconds(50)) }
        let turn = try #require(session.turns.last)
        #expect(turn.shortcut == fixture)
        session.resolveShortcut(turn, approve: false)
        #expect(turn.shortcut == nil)
        #expect(turn.answer.text == "Shortcut cancelled.")
    }
}
