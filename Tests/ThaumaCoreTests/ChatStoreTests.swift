import Foundation
import Testing
@testable import ThaumaCore

@Suite struct ChatStoreTests {
    private func tempStore() -> ChatStore {
        ChatStore(directory: FileManager.default.temporaryDirectory.appending(path: "thauma-test-\(UUID().uuidString)"))
    }

    @Test func savesListsLoadsAndDeletes() {
        let store = tempStore()
        let a = StoredChat(title: "First", updated: Date(timeIntervalSince1970: 100),
                           turns: [StoredTurn(prompt: "hello", answer: "hi there", sources: [SearchResult(title: "T", url: URL(string: "https://x.example")!, snippet: "")])])
        let b = StoredChat(title: "Second", updated: Date(timeIntervalSince1970: 200), turns: [StoredTurn(prompt: "q2", answer: "a2")])
        store.save(a); store.save(b)
        #expect(store.list().map(\.title) == ["Second", "First"])   // newest first
        #expect(store.load(a.id) == a)
        #expect(store.list().first { $0.id == a.id }?.searchText.contains("hi there") == true)
        store.delete(b.id)
        #expect(store.list().map(\.id) == [a.id])
        #expect(store.load(b.id) == nil)
    }

    @Test func resavingUpdatesOneIndexEntry() {
        let store = tempStore()
        var chat = StoredChat(title: "T", turns: [StoredTurn(prompt: "p", answer: "a")])
        store.save(chat)
        chat.turns.append(StoredTurn(prompt: "p2", answer: "a2"))
        store.save(chat)
        #expect(store.list().count == 1 && store.list()[0].turnCount == 2)
    }

    @Test func rebuildsAMissingIndex() throws {
        let store = tempStore()
        store.save(StoredChat(title: "Kept", turns: []))
        try FileManager.default.removeItem(at: store.directory.appending(path: "index.json"))
        #expect(ChatStore(directory: store.directory).list().map(\.title) == ["Kept"])
    }

    @Test func imagesRoundTripAndAreDeletedWithTheChat() {
        let store = tempStore()
        let chat = StoredChat(title: "img", turns: [])
        let png = Data([0x89, 0x50, 0x4E, 0x47, 1, 2, 3])
        let name = store.saveImage(png, chat: chat.id)
        #expect(name?.hasSuffix(".png") == true)
        #expect(store.loadImage(name!, chat: chat.id) == png)
        store.save(chat); store.delete(chat.id)
        #expect(store.loadImage(name!, chat: chat.id) == nil)
    }

    @Test func titlesAreShortAndWordAligned() {
        #expect(ChatStore.title(for: "short question") == "short question")
        let long = ChatStore.title(for: String(repeating: "word ", count: 30))
        #expect(long.hasSuffix("…") && long.count <= 61 && !long.contains("wor…"))
        #expect(ChatStore.title(for: "   ") == "Image")
    }
}
