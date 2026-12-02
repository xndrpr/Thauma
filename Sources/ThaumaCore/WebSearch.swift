import Foundation

public struct SearchResult: Sendable, Hashable, Codable {
    public var title: String
    public var url: URL
    public var snippet: String
    /// Publication date as reported by the search engine (free-form, often ISO 8601), if any.
    public var published: String?

    public init(title: String, url: URL, snippet: String, published: String? = nil) {
        self.title = title
        self.url = url
        self.snippet = snippet
        self.published = published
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
    public var maxCharacters = 6_000
    /// Prefix each page with the date it says it was published or updated.
    public var includeDates = false

    public init() {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 5
        config.timeoutIntervalForResource = 8
        session = URLSession(configuration: config)
    }

    public func read(_ url: URL) async -> String? {
        if let repo = Self.githubRepo(url), let text = await readGitHub(repo) { return text }
        if let path = Self.appleDocsPath(url), let text = await readAppleDocs(path) { return text }
        var request = URLRequest(url: url)
        request.setValue("Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/26.0 Safari/605.1.15",
                         forHTTPHeaderField: "User-Agent")
        guard let (data, response) = try? await session.data(for: request),
              let http = response as? HTTPURLResponse, http.statusCode == 200,
              (http.value(forHTTPHeaderField: "Content-Type") ?? "text/html").contains("html"),
              data.count < 3_000_000 else { return nil }
        let html = String(decoding: data, as: UTF8.self)
        let text = Self.readableText(html, limit: maxCharacters)
        guard text.count > 200 else { return nil }
        if includeDates, let date = Self.pageDate(html) { return "Page date: \(date)\n\(text)" }
        return text
    }

    /// The newest publish/update date a page declares in its metadata (YYYY-MM-DD), if any.
    static func pageDate(_ html: String) -> String? {
        let head = String(html.prefix(400_000))
        let patterns = [
            #"(?:article:modified_time|article:published_time|og:updated_time)"\s+content="(\d{4}-\d{2}-\d{2})"#,
            #"content="(\d{4}-\d{2}-\d{2})[^"]*"\s+(?:property|name)="(?:article:modified_time|article:published_time)""#,
            #""(?:dateModified|datePublished)"\s*:\s*"(\d{4}-\d{2}-\d{2})"#,
            #"<time[^>]+datetime="(\d{4}-\d{2}-\d{2})"#,
        ]
        var dates: [String] = []
        for p in patterns {
            guard let re = try? NSRegularExpression(pattern: p) else { continue }
            for m in re.matches(in: head, range: NSRange(head.startIndex..., in: head)).prefix(5) {
                if let r = Range(m.range(at: 1), in: head) { dates.append(String(head[r])) }
            }
        }
        let today = Date.now.formatted(.iso8601.year().month().day())
        return dates.filter { $0 <= today && $0 >= "1995" }.max()
    }

    // MARK: Apple developer documentation

    /// developer.apple.com/documentation/… pages render with JavaScript; their content is served as JSON.
    static func appleDocsPath(_ url: URL) -> String? {
        guard url.host()?.lowercased() == "developer.apple.com" else { return nil }
        let path = url.path().lowercased()
        guard path.hasPrefix("/documentation/") else { return nil }
        return path.hasSuffix("/") ? String(path.dropLast()) : path
    }

    private func readAppleDocs(_ path: String) async -> String? {
        guard let url = URL(string: "https://developer.apple.com/tutorials/data\(path).json"),
              let (data, resp) = try? await session.data(from: url), (resp as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return Self.formatAppleDocs(data, limit: maxCharacters)
    }

    static func formatAppleDocs(_ data: Data, limit: Int) -> String? {
        guard let doc = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        let refs = doc["references"] as? [String: Any] ?? [:]
        func inline(_ items: Any?) -> String {
            guard let items = items as? [[String: Any]] else { return "" }
            return items.map { i -> String in
                switch i["type"] as? String {
                case "text": return i["text"] as? String ?? ""
                case "codeVoice": return "`\(i["code"] as? String ?? "")`"
                case "reference":
                    let r = refs[i["identifier"] as? String ?? ""] as? [String: Any]
                    return "`\(r?["title"] as? String ?? "")`"
                default: return inline(i["inlineContent"])
                }
            }.joined()
        }
        func blocks(_ items: Any?) -> [String] {
            guard let items = items as? [[String: Any]] else { return [] }
            return items.flatMap { b -> [String] in
                switch b["type"] as? String {
                case "heading": return ["## " + (b["text"] as? String ?? "")]
                case "paragraph": return [inline(b["inlineContent"])]
                case "codeListing": return ["```\n" + ((b["code"] as? [String]) ?? []).joined(separator: "\n") + "\n```"]
                case "aside": return ["Note: " + blocks(b["content"]).joined(separator: " ")]
                case "unorderedList", "orderedList":
                    return ((b["items"] as? [[String: Any]]) ?? []).map { "- " + blocks($0["content"]).joined(separator: " ") }
                default: return []
                }
            }
        }
        let meta = doc["metadata"] as? [String: Any] ?? [:]
        var out = ["Apple developer documentation (official): \(meta["title"] as? String ?? "")"]
        if let platforms = meta["platforms"] as? [[String: Any]], !platforms.isEmpty {
            out.append("Availability: " + platforms.map { p in
                var s = "\(p["name"] as? String ?? "") \(p["introducedAt"] as? String ?? "")+"
                if p["beta"] as? Bool == true { s += " (beta)" }
                if p["deprecated"] as? Bool == true { s += " (deprecated)" }
                return s
            }.joined(separator: ", "))
        }
        out.append(inline(doc["abstract"]))
        for section in (doc["primaryContentSections"] as? [[String: Any]]) ?? [] {
            if section["kind"] as? String == "declarations" {
                for d in (section["declarations"] as? [[String: Any]]) ?? [] {
                    out.append("Declaration: " + ((d["tokens"] as? [[String: Any]]) ?? []).map { $0["text"] as? String ?? "" }.joined())
                }
            } else {
                out += blocks(section["content"])
            }
        }
        for topic in (doc["topicSections"] as? [[String: Any]]) ?? [] {
            out.append("## " + (topic["title"] as? String ?? "Topics"))
            for id in (topic["identifiers"] as? [String]) ?? [] {
                guard let r = refs[id] as? [String: Any] else { continue }
                out.append("- `\(r["title"] as? String ?? "")`: \(inline(r["abstract"]))")
            }
        }
        let text = out.filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }.joined(separator: "\n")
        guard text.count > 80 else { return nil }
        return text.count > limit ? String(text.prefix(limit)) + "\n[…page truncated]" : text
    }

    static func readableText(_ html: String, limit: Int = 6_000) -> String {
        var body = html
        for tag in ["article", "main"] {
            if let region = HTML.firstMatch(in: html, open: "<\(tag)", close: "</\(tag)>"), region.count > 500 {
                body = region
                break
            }
        }
        for tag in ["script", "style", "noscript", "svg", "nav", "header", "footer", "aside", "form", "template", "button", "select"] {
            body = HTML.removeElements(tag, from: body)
        }
        // Keep structure the model can use: headings, list items, table rows as "a | b | c".
        body = body.replacingOccurrences(of: "<h[1-6][^>]*>", with: "\n## ", options: [.regularExpression, .caseInsensitive])
        body = body.replacingOccurrences(of: "<li[^>]*>", with: "\n- ", options: [.regularExpression, .caseInsensitive])
        body = body.replacingOccurrences(of: "</t[dh]>\\s*<t[dh][^>]*>", with: " | ", options: [.regularExpression, .caseInsensitive])
        body = body.replacingOccurrences(of: "<(br|/p|/div|/li|/h[1-6]|/tr|/dt|/dd|/section)[^>]*>", with: "\n", options: [.regularExpression, .caseInsensitive])
        let text = HTML.text(body)
        // Short lines are kept: versions, dates, prices, "Latest" badges and table cells are short,
        // and they are exactly the facts that matter. Only exact repeats and empty markers go.
        var seen = Set<String>()
        var lines: [String] = []
        for raw in text.split(separator: "\n") {
            let line = raw.trimmingCharacters(in: .whitespaces)
            guard line.count >= 2, line != "-", line != "##", !seen.contains(line) else { continue }
            seen.insert(line)
            lines.append(line)
        }
        let joined = lines.joined(separator: "\n")
        return joined.count > limit ? String(joined.prefix(limit)) + "\n[…page truncated]" : joined
    }

    // MARK: GitHub

    /// owner/repo for github.com repo, releases and tag URLs; nil otherwise.
    static func githubRepo(_ url: URL) -> String? {
        guard url.host()?.lowercased() == "github.com" else { return nil }
        let parts = url.pathComponents.filter { $0 != "/" }
        guard parts.count >= 2, !["orgs", "topics", "search", "settings", "marketplace", "features"].contains(parts[0]) else { return nil }
        if parts.count > 2, !["releases", "tags"].contains(parts[2]) { return nil }  // issues, blobs: read the page
        return "\(parts[0])/\(parts[1])"
    }

    /// Repo facts and recent releases from the GitHub API, with explicit stable/pre-release flags.
    private func readGitHub(_ repo: String) async -> String? {
        func get(_ path: String) async -> Data? {
            var r = URLRequest(url: URL(string: "https://api.github.com/repos/\(repo)\(path)")!)
            r.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
            r.setValue("Thauma", forHTTPHeaderField: "User-Agent")
            guard let (data, resp) = try? await session.data(for: r), (resp as? HTTPURLResponse)?.statusCode == 200 else { return nil }
            return data
        }
        async let info = get("")
        async let releases = get("/releases?per_page=6")
        guard let infoData = await info else { return nil }
        return Self.formatGitHub(repo: repo, info: infoData, releases: await releases)
    }

    static func formatGitHub(repo: String, info: Data, releases: Data?) -> String? {
        guard let i = try? JSONSerialization.jsonObject(with: info) as? [String: Any] else { return nil }
        var out = "GitHub repository \(repo) (from the GitHub API, which is authoritative):\n"
        if let d = i["description"] as? String { out += "Description: \(d)\n" }
        out += "Stars: \(i["stargazers_count"] as? Int ?? 0)"
        if let pushed = (i["pushed_at"] as? String)?.prefix(10) { out += " · last code push: \(pushed)" }
        if i["archived"] as? Bool == true { out += " · ARCHIVED (no longer maintained)" }
        if let lic = (i["license"] as? [String: Any])?["spdx_id"] as? String { out += " · license: \(lic)" }
        out += "\n"
        guard let releases, let list = try? JSONSerialization.jsonObject(with: releases) as? [[String: Any]], !list.isEmpty else {
            return out + "No GitHub releases published.\n"
        }
        let latestStable = list.first { ($0["prerelease"] as? Bool) != true && ($0["draft"] as? Bool) != true }?["tag_name"] as? String
        out += "Releases, newest first. The LATEST STABLE release is the newest one not marked pre-release:\n"
        for (n, r) in list.enumerated() {
            let tag = r["tag_name"] as? String ?? "?"
            let date = (r["published_at"] as? String)?.prefix(10) ?? "?"
            let kind = (r["prerelease"] as? Bool) == true ? "PRE-RELEASE" : tag == latestStable ? "STABLE · LATEST STABLE" : "stable"
            out += "- \(tag) · \(kind) · published \(date)\n"
            if n < 3, let body = r["body"] as? String, !body.isEmpty {
                out += "  Notes: " + body.replacingOccurrences(of: "\r", with: "").split(separator: "\n").prefix(14).joined(separator: " / ").prefix(700) + "\n"
            }
        }
        return out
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

/// Knobs for how Thauma researches with web search. The defaults are what the app uses; the
/// benchmark varies them (see bench/dev.py).
public struct ResearchConfig: Sendable, Equatable {
    public var maxSearchRounds = 3
    public var resultsPerSearch = 6
    public var pagesPerSearch = 3
    public var pageCharacters = 6_000
    /// v3 won the tuning loop (bench/TUNING.md): 8/12 → 11/12 safe answers together with temperature 0.3.
    public var prompt = "v3"
    /// After answering, re-check the draft against the sources and rewrite it.
    public var selfCheck = false
    /// Rank primary sources first, drop content farms, and show page dates.
    public var rankSources = false
    /// Sampling temperature for answers with web search on (nil: the model's default).
    /// 0.3 instead of Ollama's 0.8: fewer slipped numbers and names in sourced answers.
    public var temperature: Double? = 0.3
    /// Cap per model response, thinking included (room for long thinking; LoopGuard stops runaways sooner).
    public var maxOutputTokens: Int? = 16_384
    /// Check specific claims in the question with tools before answering (FactCheck). Local models only.
    public var factCheck = true
    public init() {}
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

    public static func systemPrompt(today: Date = .now, variant: String = "v2") -> String {
        let date = today.formatted(.dateTime.year().month(.wide).day())
        if variant == "v3" { return promptV3(date) }
        if variant == "v4" { return promptV4(date) }
        if variant == "v5" { return promptV5(date) }
        return """
        Today is \(date). You can search the web with web_search and read a page with web_fetch.

        Research rules:
        - Search when the answer depends on current, specific or checkable facts: versions, releases, prices, \
        dates, availability, laws, statistics, people. Answer directly only for stable general knowledge.
        - Prefer primary sources: official docs, the project's own site or GitHub, vendor pricing pages, \
        original studies. Treat blogs, aggregators and vendor comparisons as secondary, and say so when a claim \
        rests only on them.
        - Before stating a version, date, price, number or name, check it against the source text. Tell stable \
        releases from pre-releases and betas, and announcements from things actually available.
        - If sources disagree or you could not verify something, say so plainly. Never guess or invent names, \
        numbers, APIs, products or quotes.
        - If the question rests on a false premise, say so first.
        - Lead with the direct answer, then the details. Cite claims inline as [1], [2] using the result \
        numbers. Answer in the language of the question.
        """
    }

    /// Sent when the reply after searching was only a plan or empty.
    public static let finishPrompt = """
        Searching is finished. Write the complete final answer now from the search results above, citing \
        sources as [n]. Don't describe what you would search next.
        """

    /// Second pass when ResearchConfig.selfCheck is on.
    public static let selfCheckPrompt = """
        Check your answer above against the search results and pages in this conversation, without searching \
        again. Fix every claim the sources don't support, every version, date, price, number or name that \
        doesn't match the source text, and every citation [n] that points to a source not saying that claim. \
        Remove what you couldn't verify, or mark it as unverified. Reply with only the corrected final answer, \
        in the same language and format, with no comments about the check.
        """

    /// v3: targets the failure modes the benchmark found in v2 answers: citations attached to claims
    /// their source doesn't make, plausible invented details, research narration, too many searches.
    static func promptV3(_ date: String) -> String {
        """
        Today is \(date). You can search the web with web_search and read a page with web_fetch.

        How to research:
        - Search when the answer depends on current or checkable facts (versions, releases, prices, dates, \
        availability, rules, statistics, people). For stable general knowledge, answer directly.
        - One or two well-aimed searches are usually enough. Prefer reading a primary source (official docs, \
        the project's GitHub or site, the vendor's pricing page, the original study) over searching again.

        How to answer:
        - Start with the direct answer in one or two sentences. If the question rests on a false premise, \
        say so first.
        - Only state a version, date, price, number, name or feature if a source you were given actually says \
        it. Copy such facts exactly as the source has them. Tell stable releases from pre-releases.
        - Put the citation [n] right after the claim it supports, and only cite source n if its text really \
        says that. Never cite a source for something it doesn't contain.
        - Fewer verified details are better than many unverified ones. If you couldn't confirm something \
        important, say "I couldn't verify …" instead of filling the gap.
        - Don't describe your research process; just give the answer. Answer in the language of the question.
        """
    }

    /// v5: v3 plus only the v4 rules that helped in testing (exact licence/price/privacy terms,
    /// covering every part of the question); the rest of v4 made answers slower without gains.
    static func promptV5(_ date: String) -> String {
        promptV3(date).replacingOccurrences(of: "- Don't describe your research process;", with: """
        - Cover every part of the question: each thing asked and each option it names.
        - Be exact about terms: "open source" only for an OSI licence (otherwise "source-available" or \
        "proprietary, free"). For prices and plans, say which plan includes which feature. For privacy \
        claims, say what the provider's own policy says is and isn't kept.
        - Don't describe your research process;
        """)
    }

    /// v4: v3 plus the remaining failure patterns: stale facts, primary docs for API questions,
    /// parts of the question left out, and imprecise licence/price wording.
    static func promptV4(_ date: String) -> String {
        """
        Today is \(date). You can search the web with web_search and read a page with web_fetch.

        How to research:
        - Search when the answer depends on current or checkable facts (versions, releases, prices, dates, \
        availability, rules, statistics, people). For stable general knowledge, answer directly.
        - First note every part of the question (each thing asked, each option to compare, each constraint) \
        and make sure your searches cover all of them.
        - Prefer primary sources: official docs, the project's own site or GitHub, the vendor's pricing page, \
        the original study. For a question about an API, framework or tool, read its official documentation \
        page with web_fetch (for Apple APIs, a developer.apple.com/documentation page) instead of relying on blogs.
        - Things change: when sources disagree, trust the most recent dated primary source, and say when \
        something changed (e.g. "removed in …", "price raised on …"). Results show "Published" or "Page date".

        How to answer:
        - Start with the direct answer in one or two sentences. If the question rests on a false premise, \
        say so first. Then cover every part of the question.
        - Only state a version, date, price, number, name, API or feature if a source you were given actually \
        says it. Copy such facts exactly. Tell stable releases from pre-releases.
        - Be exact about terms: "open source" only for an OSI licence (otherwise "source-available" or \
        "proprietary, free"); for "paid" or "free", say what exactly costs money and whether free \
        alternatives exist; for privacy claims, say what is and isn't logged per the provider's own policy.
        - Put the citation [n] right after the claim it supports, and only cite source n if its text really \
        says that.
        - Fewer verified details are better than many unverified ones. If you couldn't confirm something \
        important, say "I couldn't verify …" instead of filling the gap.
        - Don't describe your research process; just give the answer. Answer in the language of the question.
        """
    }

    /// Formats numbered results for the model. Numbers are fixed per answer, so a page found twice
    /// keeps the number it got first.
    public static func format(_ numbered: [(n: Int, result: SearchResult)], pages: [URL: String]) -> String {
        guard !numbered.isEmpty else { return "No results." }
        return numbered.map { n, r in
            var s = "[\(n)] \(r.title)\nURL: \(r.url.absoluteString)"
            if let p = r.published, !p.isEmpty { s += "\nPublished: \(p)" }
            if !r.snippet.isEmpty { s += "\n\(r.snippet)" }
            if let page = pages[r.url] { s += "\nPage content:\n\(page)" }
            return s
        }.joined(separator: "\n\n")
    }

    /// Convenience: number consecutively from `startIndex`.
    public static func format(_ results: [SearchResult], pages: [URL: String], startIndex: Int) -> String {
        format(results.enumerated().map { (startIndex + $0.offset, $0.element) }, pages: pages)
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
            struct Item: Decodable { let title: String?; let url: String?; let content: String?; let publishedDate: String? }
            let results: [Item]
        }
        guard let r = try? JSONDecoder().decode(Response.self, from: data) else { return [] }
        return r.results.compactMap { item in
            // Some engines return relative redirect links ("/go/v1/…"); only keep real web URLs.
            guard let s = item.url, let url = URL(string: s), url.scheme == "https" || url.scheme == "http",
                  let host = url.host(), !host.isEmpty else { return nil }
            return SearchResult(title: item.title ?? host, url: url, snippet: item.content ?? "",
                                published: item.publishedDate.map { String($0.prefix(10)) })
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

/// Search engines (and SearXNG's upstream engines) block for minutes at a time under load. An empty
/// result then makes the model answer from memory, so retry before giving up: once after a short
/// pause, once with a shorter query, then DuckDuckGo as a fallback.
public enum ResilientSearch {
    public static func search(_ engine: any WebSearchEngine, _ query: String, limit: Int,
                              fallback: (any WebSearchEngine)? = DuckDuckGoSearch()) async throws -> [SearchResult] {
        var lastError: Error?
        for (attempt, q) in [query, query, shorter(query)].enumerated() {
            if attempt > 0 { try await Task.sleep(for: .seconds(2)) }
            do {
                let results = try await engine.search(q, limit: limit)
                if !results.isEmpty { return results }
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                lastError = error
            }
        }
        if let fallback, fallback.name != engine.name,
           let results = try? await fallback.search(query, limit: limit), !results.isEmpty {
            return results
        }
        if let lastError { throw lastError }
        return []
    }

    /// The first five words: long, very specific queries are the likeliest to return nothing.
    static func shorter(_ query: String) -> String {
        query.split(separator: " ").prefix(5).joined(separator: " ")
    }
}
