import Foundation

public struct SearchResult: Sendable, Hashable, Codable {
    public var title: String
    public var url: URL
    public var snippet: String

    public init(title: String, url: URL, snippet: String) {
        self.title = title
        self.url = url
        self.snippet = snippet
    }

    public var domain: String {
        let host = url.host() ?? url.absoluteString
        return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
    }
}

public protocol WebSearchEngine: Sendable {
    var name: String { get }
    func search(_ query: String, limit: Int) async throws -> [SearchResult]
}

public enum WebSearchError: LocalizedError, Equatable {
    case blocked
    case http(Int)
    case noResults

    public var errorDescription: String? {
        switch self {
        case .blocked: "DuckDuckGo is rate-limiting searches right now. Try again in a minute."
        case let .http(status): "Web search failed (HTTP \(status))."
        case .noResults: "The search returned no results."
        }
    }
}

/// DuckDuckGo's plain-HTML results page: the same keyless engine Open WebUI uses by default.
/// There is no official API, so this reads `html.duckduckgo.com` and may need updating if the
/// markup changes; the parser is isolated and covered by tests.
public struct DuckDuckGoSearch: WebSearchEngine {
    public let name = "DuckDuckGo"
    private let session: URLSession

    public init() {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 8
        session = URLSession(configuration: config)
    }

    public func search(_ query: String, limit: Int = 5) async throws -> [SearchResult] {
        var request = URLRequest(url: URL(string: "https://html.duckduckgo.com/html/")!)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.setValue("Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/26.0 Safari/605.1.15",
                         forHTTPHeaderField: "User-Agent")
        var form = URLComponents()
        form.queryItems = [URLQueryItem(name: "q", value: query), URLQueryItem(name: "kl", value: "wt-wt")]
        request.httpBody = form.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B").data(using: .utf8)

        let (data, response) = try await session.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        if status == 202 || status == 403 || status == 429 { throw WebSearchError.blocked }
        guard status == 200 else { throw WebSearchError.http(status) }
        let html = String(decoding: data, as: UTF8.self)
        let results = Self.parse(html)
        if results.isEmpty, html.contains("anomaly") { throw WebSearchError.blocked }
        return Array(results.prefix(limit))
    }

    static func parse(_ html: String) -> [SearchResult] {
        var results: [SearchResult] = []
        // Each organic result is a `web-result` div; ads are `result--ad` and are skipped.
        for chunk in html.components(separatedBy: "class=\"result results_links").dropFirst() {
            if chunk.prefix(200).contains("result--ad") { continue }
            guard let title = HTML.firstMatch(in: chunk, open: "class=\"result__a\"", close: "</a>"),
                  let href = HTML.attribute("href", inTagContaining: "class=\"result__a\"", in: chunk),
                  let url = resolve(href) else { continue }
            let snippet = HTML.firstMatch(in: chunk, open: "class=\"result__snippet\"", close: "</a>") ?? ""
            results.append(SearchResult(title: HTML.text(title), url: url, snippet: HTML.text(snippet)))
        }
        return results
    }

    /// Result links are either direct or `//duckduckgo.com/l/?uddg=<encoded url>` redirects.
    static func resolve(_ href: String) -> URL? {
        let decoded = HTML.decodeEntities(href)
        if decoded.contains("duckduckgo.com/l/"),
           let comps = URLComponents(string: decoded.hasPrefix("//") ? "https:" + decoded : decoded),
           let target = comps.queryItems?.first(where: { $0.name == "uddg" })?.value {
            return URL(string: target)
        }
        guard let url = URL(string: decoded), url.scheme == "https" || url.scheme == "http" else { return nil }
        return url
    }
}

/// Fetches a page and extracts readable text: the `<article>`/`<main>` region if present, with
/// scripts, styles and navigation removed. Deliberately simple, bounded in time and size.
public struct PageReader: Sendable {
    private let session: URLSession
    public var maxCharacters = 3_000

    public init() {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 5
        config.timeoutIntervalForResource = 8
        session = URLSession(configuration: config)
    }

    public func read(_ url: URL) async -> String? {
        var request = URLRequest(url: url)
        request.setValue("Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/26.0 Safari/605.1.15",
                         forHTTPHeaderField: "User-Agent")
        guard let (data, response) = try? await session.data(for: request),
              let http = response as? HTTPURLResponse, http.statusCode == 200,
              (http.value(forHTTPHeaderField: "Content-Type") ?? "text/html").contains("html"),
              data.count < 3_000_000 else { return nil }
        let text = Self.readableText(String(decoding: data, as: UTF8.self))
        guard text.count > 200 else { return nil }
        return String(text.prefix(maxCharacters))
    }

    static func readableText(_ html: String) -> String {
        var body = html
        for tag in ["article", "main"] {
            if let region = HTML.firstMatch(in: html, open: "<\(tag)", close: "</\(tag)>"), region.count > 500 {
                body = region
                break
            }
        }
        for tag in ["script", "style", "noscript", "svg", "nav", "header", "footer", "aside", "form", "template"] {
            body = HTML.removeElements(tag, from: body)
        }
        // Block-level tags become line breaks so paragraphs stay separate.
        body = body.replacingOccurrences(of: "<(br|/p|/div|/li|/h[1-6]|/tr)[^>]*>", with: "\n", options: [.regularExpression, .caseInsensitive])
        let text = HTML.text(body)
        return text.split(separator: "\n")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { $0.count > 30 }  // drop menu items, buttons, captions
            .joined(separator: "\n")
    }
}

/// Small HTML helpers: enough for search result pages and article text, not a general parser.
enum HTML {
    static func firstMatch(in s: String, open: String, close: String) -> String? {
        guard let start = s.range(of: open, options: .caseInsensitive),
              let tagEnd = s[start.upperBound...].firstIndex(of: ">"),
              let end = s[s.index(after: tagEnd)...].range(of: close, options: .caseInsensitive) else { return nil }
        return String(s[s.index(after: tagEnd)..<end.lowerBound])
    }

    static func attribute(_ name: String, inTagContaining marker: String, in s: String) -> String? {
        guard let m = s.range(of: marker),
              let tagStart = s[..<m.lowerBound].lastIndex(of: "<"),
              let tagEnd = s[m.upperBound...].firstIndex(of: ">") else { return nil }
        let tag = s[tagStart..<tagEnd]
        guard let a = tag.range(of: "\(name)=\"") , let e = tag[a.upperBound...].firstIndex(of: "\"") else { return nil }
        return String(tag[a.upperBound..<e])
    }

    static func removeElements(_ tag: String, from s: String) -> String {
        s.replacingOccurrences(of: "<\(tag)\\b[^>]*>[\\s\\S]*?</\(tag)>", with: " ", options: [.regularExpression, .caseInsensitive])
    }

    /// Strips tags, decodes entities, collapses runs of spaces (keeps newlines).
    static func text(_ s: String) -> String {
        let noTags = s.replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
        return decodeEntities(noTags)
            .replacingOccurrences(of: "[ \\t\\u00A0]+", with: " ", options: .regularExpression)
            .replacingOccurrences(of: "\\n\\s*\\n+", with: "\n", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func decodeEntities(_ s: String) -> String {
        guard s.contains("&") else { return s }
        var out = s
        for (entity, char) in [("&amp;", "&"), ("&lt;", "<"), ("&gt;", ">"), ("&quot;", "\""), ("&#x27;", "'"),
                               ("&#39;", "'"), ("&apos;", "'"), ("&nbsp;", " "), ("&mdash;", "—"), ("&ndash;", "–"),
                               ("&hellip;", "…"), ("&rsquo;", "’"), ("&lsquo;", "‘"), ("&rdquo;", "”"), ("&ldquo;", "“")] {
            out = out.replacingOccurrences(of: entity, with: char)
        }
        // Numeric entities: &#123; and &#x1F600;
        let pattern = try! NSRegularExpression(pattern: "&#(x?)([0-9a-fA-F]+);")
        let ns = out as NSString
        var result = ""
        var last = 0
        for m in pattern.matches(in: out, range: NSRange(location: 0, length: ns.length)) {
            result += ns.substring(with: NSRange(location: last, length: m.range.location - last))
            let hex = ns.substring(with: m.range(at: 1)) == "x"
            let digits = ns.substring(with: m.range(at: 2))
            if let v = UInt32(digits, radix: hex ? 16 : 10), let scalar = Unicode.Scalar(v) {
                result.append(Character(scalar))
            } else {
                result += ns.substring(with: m.range)
            }
            last = m.range.location + m.range.length
        }
        result += ns.substring(from: last)
        return result
    }
}

// MARK: The tool given to models

public enum WebSearchTool {
    public static let name = "web_search"
    public static let description = "Search the web for current or factual information. Returns numbered results with titles, URLs, snippets and page excerpts. Use concise keyword queries."
    public static var parameters: [String: Any] { [
        "type": "object",
        "properties": ["query": ["type": "string", "description": "The search query"]],
        "required": ["query"],
    ] }

    /// The function definition in the OpenAI / Ollama `tools` format.
    public static var functionSpec: [String: Any] {
        ["type": "function", "function": ["name": name, "description": description, "parameters": parameters]]
    }

    /// Companion tool: read one page (e.g. a search result) in more depth.
    public static let fetchName = "web_fetch"
    public static var fetchSpec: [String: Any] {
        ["type": "function", "function": [
            "name": fetchName,
            "description": "Fetch a web page and return its readable text. Use it to read a search result in full.",
            "parameters": ["type": "object",
                           "properties": ["url": ["type": "string", "description": "The http(s) URL to read"]],
                           "required": ["url"]],
        ]]
    }

    /// Every tool offered to models that use client-side tools.
    public static var functionSpecs: [[String: Any]] { [functionSpec, fetchSpec] }

    public static func systemPrompt(today: Date = .now) -> String {
        let date = today.formatted(.dateTime.year().month(.wide).day())
        return """
        Today is \(date). You can search the web with the web_search tool and read a page with \
        web_fetch. Search when the question needs current, recent or specific factual information; \
        answer directly otherwise. After searching, answer from the results and cite them inline as \
        [1], [2] using the result numbers.
        """
    }

    /// Formats results for the model, numbering from `startIndex` so citations stay unique per turn.
    public static func format(_ results: [SearchResult], pages: [URL: String], startIndex: Int) -> String {
        guard !results.isEmpty else { return "No results." }
        return results.enumerated().map { i, r in
            var s = "[\(startIndex + i)] \(r.title)\nURL: \(r.url.absoluteString)\n\(r.snippet)"
            if let page = pages[r.url] { s += "\nPage excerpt: \(page)" }
            return s
        }.joined(separator: "\n\n")
    }
}

/// A self-hosted SearXNG instance via its JSON API (`search.formats` must include `json`).
public struct SearXNGSearch: WebSearchEngine {
    public let name = "SearXNG"
    public let baseURL: URL
    private let session: URLSession

    public init(baseURL: URL) {
        self.baseURL = baseURL
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 10
        session = URLSession(configuration: config)
    }

    public func search(_ query: String, limit: Int = 5) async throws -> [SearchResult] {
        var comps = URLComponents(url: baseURL.appending(path: "search"), resolvingAgainstBaseURL: false)!
        comps.queryItems = [URLQueryItem(name: "q", value: query), URLQueryItem(name: "format", value: "json")]
        let (data, response) = try await session.data(from: comps.url!)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        if status == 403 {
            throw ProviderError.server("SearXNG refused JSON output. Add `json` to `search.formats` in its settings.yml.")
        }
        guard status == 200 else { throw WebSearchError.http(status) }
        return Array(Self.parse(data).prefix(limit))
    }

    static func parse(_ data: Data) -> [SearchResult] {
        struct Response: Decodable {
            struct Item: Decodable { let title: String?; let url: String?; let content: String? }
            let results: [Item]
        }
        guard let r = try? JSONDecoder().decode(Response.self, from: data) else { return [] }
        return r.results.compactMap { item in
            // Some engines return relative redirect links ("/go/v1/…"); only keep real web URLs.
            guard let s = item.url, let url = URL(string: s), url.scheme == "https" || url.scheme == "http",
                  let host = url.host(), !host.isEmpty else { return nil }
            return SearchResult(title: item.title ?? host, url: url, snippet: item.content ?? "")
        }
    }
}

/// Brave Search's official Web Search API. Needs a subscription token from
/// https://api-dashboard.search.brave.com (stored in Keychain by the app).
public struct BraveSearch: WebSearchEngine {
    public let name = "Brave Search"
    let apiKey: String
    private let session: URLSession

    public init(apiKey: String) {
        self.apiKey = apiKey
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 8
        session = URLSession(configuration: config)
    }

    public func search(_ query: String, limit: Int = 5) async throws -> [SearchResult] {
        var comps = URLComponents(string: "https://api.search.brave.com/res/v1/web/search")!
        comps.queryItems = [URLQueryItem(name: "q", value: query), URLQueryItem(name: "count", value: String(limit))]
        var request = URLRequest(url: comps.url!)
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue(apiKey, forHTTPHeaderField: "X-Subscription-Token")
        let (data, response) = try await session.data(for: request)
        switch (response as? HTTPURLResponse)?.statusCode ?? 0 {
        case 200: return Array(Self.parse(data).prefix(limit))
        case 401, 403: throw ProviderError.server("Brave Search rejected the API key. Check it in Settings → Web Search.")
        case 429: throw ProviderError.server("Brave Search rate limit or monthly quota reached.")
        case let status: throw WebSearchError.http(status)
        }
    }

    static func parse(_ data: Data) -> [SearchResult] {
        struct Response: Decodable {
            struct Web: Decodable {
                struct Item: Decodable { let title: String?; let url: String?; let description: String? }
                let results: [Item]
            }
            let web: Web?
        }
        guard let r = try? JSONDecoder().decode(Response.self, from: data) else { return [] }
        return (r.web?.results ?? []).compactMap { item in
            guard let s = item.url, let url = URL(string: s) else { return nil }
            // Titles and descriptions carry <strong> highlights and entities.
            return SearchResult(title: HTML.text(item.title ?? s), url: url, snippet: HTML.text(item.description ?? ""))
        }
    }
}
