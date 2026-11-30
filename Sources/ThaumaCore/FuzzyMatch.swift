import Foundation

/// Subsequence fuzzy matching for the model switcher ("op55" → "Claude Opus 5.5").
public enum FuzzyMatch {
    /// A score (higher is better), or nil if `query`'s characters don't appear in order in
    /// `candidate`. Rewards consecutive runs and matches at word starts; penalizes gaps.
    public static func score(_ query: String, in candidate: String) -> Int? {
        let q = Array(query.lowercased().filter { !$0.isWhitespace })
        guard !q.isEmpty else { return 0 }
        let original = Array(candidate)
        let c = Array(candidate.lowercased())
        guard c.count == original.count else { return nil }  // exotic case mappings: skip

        var score = 0
        var qi = 0
        var lastMatch = -1
        for (ci, ch) in c.enumerated() where qi < q.count {
            guard ch == q[qi] else { continue }
            score += 1
            if lastMatch == ci - 1 { score += 5 }
            if ci == 0 || isBoundary(previous: original[ci - 1], current: original[ci]) { score += 8 }
            if lastMatch >= 0 { score -= min(ci - lastMatch - 1, 3) }
            lastMatch = ci
            qi += 1
        }
        guard qi == q.count else { return nil }
        if c.starts(with: q) { score += 10 }
        return score
    }

    private static func isBoundary(previous: Character, current: Character) -> Bool {
        if " -_/:.".contains(previous) { return true }
        if previous.isLowercase && current.isUppercase { return true }
        if previous.isLetter && current.isNumber { return true }
        return false
    }

    /// Ranks items by best score across their searchable fields; ties keep the original order.
    public static func rank<T>(_ items: [T], query: String, fields: (T) -> [String]) -> [T] {
        guard !query.trimmingCharacters(in: .whitespaces).isEmpty else { return items }
        return items.enumerated()
            .compactMap { i, item -> (Int, Int, T)? in
                let best = fields(item).compactMap { score(query, in: $0) }.max()
                return best.map { ($0, i, item) }
            }
            .sorted { $0.0 != $1.0 ? $0.0 > $1.0 : $0.1 < $1.1 }
            .map(\.2)
    }
}
