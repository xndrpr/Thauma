import AppKit
import ThaumaCore

public struct WebBrowser: Identifiable, Equatable, Sendable {
    public static let preferenceKey = "defaultBrowserBundleID"
    public let id: String
    public let url: URL
    public var name: String { url.deletingPathExtension().lastPathComponent }

    init(id: String, url: URL) { self.id = id; self.url = url }

    init?(_ url: URL) {
        guard let id = Bundle(url: url)?.bundleIdentifier else { return nil }
        self.init(id: id, url: url)
    }

    public struct Catalog {
        public let system: WebBrowser?
        public let installed: [WebBrowser]

        @MainActor public init() {
            let workspace = NSWorkspace.shared
            let link = URL(string: "https://example.com")!
            self.init(system: workspace.urlForApplication(toOpen: link).flatMap(WebBrowser.init),
                      installed: workspace.urlsForApplications(toOpen: link).compactMap(WebBrowser.init))
        }

        init(system: WebBrowser?, installed: [WebBrowser]) {
            self.system = system
            var seen = Set<String>()
            self.installed = ([system].compactMap { $0 } + installed)
                .filter { seen.insert($0.id).inserted }
                .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        }

        public func resolve(named name: String? = nil,
                            saved: String = UserDefaults.standard.string(forKey: preferenceKey) ?? "") throws -> WebBrowser {
            if let name {
                let target = name.lowercased() == "chrome" ? "Google Chrome" : name
                let matches = installed.filter { $0.name.caseInsensitiveCompare(target) == .orderedSame }
                guard matches.count == 1 else {
                    throw ProviderError.server("Couldn’t identify “\(name)” as an installed browser. Check Settings → Links.")
                }
                return matches[0]
            }
            guard let match = saved.isEmpty ? system : installed.first(where: { $0.id == saved }) else {
                throw ProviderError.server("Browser unavailable. Choose a browser in Settings → Links.")
            }
            return match
        }
    }

    @MainActor @discardableResult
    public func open(_ link: URL, activate: Bool = true) async throws -> NSRunningApplication {
        try Task.checkCancellation()
        guard ["https","http"].contains(link.scheme?.lowercased()), link.host != nil,
              Bundle(url: url)?.bundleIdentifier == id else { throw ProviderError.server("Cannot open this link in \(name).") }
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = activate
        return try await NSWorkspace.shared.open([link], withApplicationAt: url, configuration: configuration)
    }
}
