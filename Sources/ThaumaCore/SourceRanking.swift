import Foundation

/// Orders search results so the pages actually read (the top few) are primary sources when there
/// are any, and drops known content farms. Search engines rank by popularity; for research the
/// question is who is authoritative for the claim.
public enum SourceRanking {
    /// SEO/aggregator sites that produced wrong facts in Thauma's benchmark, plus common patterns of
    /// auto-generated comparison pages.
    static let blocked: Set<String> = [
        "factually.co", "gitmanual.com", "saasprobe.com", "rewritepal.com", "searxncrawl.io",
        "aiintelreport.com", "modeldrops.com", "releasebot.io", "smartprix.com", "simplymac.com",
        "swappa.com", "promptquorum.com", "ollamaherd.com", "vaultpicks.net",
    ]

    /// Hosts that are primary for whatever they publish.
    static let primaryHosts = ["github.com", "wikipedia.org", "arxiv.org", "nih.gov", "who.int", "europa.eu", "gov.uk"]
    static let primaryPrefixes = ["docs.", "developer.", "support.", "help.", "learn.", "api."]

    public static func rank(_ results: [SearchResult], query: String) -> [SearchResult] {
        let words = Set(query.lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init).filter { $0.count >= 4 })
        let kept = results.filter { !isBlocked($0) }
        return kept.enumerated()
            .sorted { a, b in
                let (sa, sb) = (score(a.element, words), score(b.element, words))
                return sa != sb ? sa > sb : a.offset < b.offset     // stable: engine order breaks ties
            }
            .map(\.element)
    }

    static func isBlocked(_ r: SearchResult) -> Bool {
        let d = r.domain.lowercased()
        return blocked.contains { d == $0 || d.hasSuffix("." + $0) }
    }

    /// 2: primary (official docs, the project's own domain, GitHub, Wikipedia, standards/government);
    /// 1: established reference or news; 0: everything else.
    static func score(_ r: SearchResult, _ queryWords: Set<String>) -> Int {
        let d = r.domain.lowercased()
        if primaryHosts.contains(where: { d == $0 || d.hasSuffix("." + $0) }) { return 2 }
        if primaryPrefixes.contains(where: { d.hasPrefix($0) }) { return 2 }
        if d.hasSuffix(".gov") || d.hasSuffix(".edu") { return 2 }
        // The project's own site: its name is in the query (obsidian.md for "obsidian", kagi.com for "kagi").
        let name = d.split(separator: ".").dropLast().last.map(String.init) ?? d
        if name.count >= 4, queryWords.contains(name) { return 2 }
        if ["reuters.com", "apnews.com", "bbc.com", "bbc.co.uk", "theverge.com", "arstechnica.com",
            "macrumors.com", "9to5mac.com", "stackoverflow.com", "news.ycombinator.com"].contains(d) { return 1 }
        return 0
    }
}
