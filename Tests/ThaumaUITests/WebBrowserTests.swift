import Foundation
import Testing
@testable import ThaumaUI

@Suite struct WebBrowserTests {
    private let helium = WebBrowser(id: "net.imput.helium", url: URL(filePath: "/Applications/Helium.app"))
    private let safari = WebBrowser(id: "com.apple.Safari", url: URL(filePath: "/Applications/Safari.app"))

    @Test func browserPrecedence() throws {
        let catalog = WebBrowser.Catalog(system: helium, installed: [helium, safari, safari])
        #expect(catalog.installed == [helium, safari])
        #expect(try catalog.resolve(saved: "") == helium)
        #expect(try catalog.resolve(saved: safari.id) == safari)
        #expect(try catalog.resolve(named: "helium", saved: safari.id) == helium)
        #expect(throws: (any Error).self) { try catalog.resolve(saved: "missing") }
        #expect(throws: (any Error).self) { try catalog.resolve(named: "Terminal", saved: "") }
        #expect(throws: (any Error).self) { try WebBrowser.Catalog(system: nil, installed: [safari]).resolve(saved: "") }
    }
}
