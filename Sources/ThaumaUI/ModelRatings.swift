import Foundation
import SwiftUI
import ThaumaCore

/// Model ratings from Thauma's benchmarks (bench/), shipped as model-ratings.json in the app's Resources.
/// `quality` comes from the fast benchmark (Claude Opus = 100 in every category); the other fields from the
/// slower web-research benchmark. Either may be missing; models that weren't benchmarked show no rating.
struct ModelRating: Decodable {
    let score: Int?           // research benchmark, 0-100
    let label: String?
    let summary: String?
    let medianSeconds: Int?
    let strengths: [String]?
    let weaknesses: [String]?
    var quality: Quality?
    /// The same benchmark with thinking on (local models), shown while thinking is on.
    let qualityThinking: Quality?
    /// Set when `quality` is the thinking-on result (not in the file).
    var showsThinking: Bool?

    struct Quality: Decodable {
        let overall: Int                  // weighted, Opus = 100
        let categories: [Category]        // in display order
        let hallucinationRate: Int        // % of invented/unknowable questions it made an answer up for
        let cavesRate: Int?               // % of right answers given up under pushback
        let staleRate: Int                // % of changed facts stated in their outdated form
        let minutes: Double?              // time for the whole fast benchmark
        let summary: String
    }

    struct Category: Decodable {
        let name: String
        let score: Int
    }

    /// The headline number: quality vs Opus when known, else the research score.
    var headline: Int { quality?.overall ?? score ?? 0 }
    var stars: Double { max(1, (Double(headline) / 20 * 2).rounded() / 2) }
}

enum ModelRatings {
    private struct File: Decodable {
        let generated: String
        let benchmark: String
        let qualityBenchmark: String?
        let models: [String: ModelRating]
    }

    private static let file: File? = {
        guard let url = Bundle.main.url(forResource: "model-ratings", withExtension: "json"),
              let data = try? Data(contentsOf: url) else { return nil }
        let d = JSONDecoder()
        d.keyDecodingStrategy = .convertFromSnakeCase
        return try? d.decode(File.self, from: data)
    }()

    static var benchmarkDescription: String? { file.map { "\($0.benchmark) (\($0.generated))" } }
    static var qualityDescription: String? { file?.qualityBenchmark }

    /// Looks up by exact model name, then by family (e.g. "claude-opus-5-5" also matches
    /// "claude-opus-5-5-20261101").
    /// `thinking`: whether the model would think at the current effort; picks the matching result.
    static func rating(for model: ModelInfo, thinking: Bool = false) -> ModelRating? {
        guard let models = file?.models else { return nil }
        guard var r = models[model.name] ?? models.first(where: { model.name.hasPrefix($0.key) })?.value else { return nil }
        if thinking, let q = r.qualityThinking {
            r.quality = q
            r.showsThinking = true
        }
        return r
    }
}

/// Compact "★★★★☆" badge with the details in its tooltip.
struct RatingBadge: View {
    let rating: ModelRating

    var body: some View {
        HStack(spacing: 1) {
            ForEach(0..<5, id: \.self) { i in
                Image(systemName: Double(i) + 1 <= rating.stars ? "star.fill"
                                  : Double(i) + 0.5 <= rating.stars ? "star.leadinghalf.filled" : "star")
            }
        }
        .font(.system(size: 8))
        .foregroundStyle(color)
        .help(tooltip)
        .accessibilityLabel(rating.quality != nil
            ? "Quality \(rating.headline) out of 100, where Claude Opus is 100"
            : "Research rating \(rating.label ?? ""), \(rating.headline) out of 100")
    }

    private var color: Color {
        switch rating.headline {
        case 90...: .green
        case 80..<90: .yellow
        case 65..<80: .orange
        default: .red
        }
    }

    private var tooltip: String {
        var lines: [String] = []
        if let q = rating.quality {
            lines.append("Quality\(rating.showsThinking == true ? " with thinking on" : ""): \(q.overall)/100 (Claude Opus = 100)")
            lines.append(q.categories.map { "\($0.name) \($0.score)" }.joined(separator: " · "))
            var trust = ["Makes up answers about things that don't exist: \(q.hallucinationRate)%"]
            if let c = q.cavesRate { trust.append("Gives up right answers under pushback: \(c)%") }
            trust.append("States outdated facts: \(q.staleRate)%")
            lines += trust
            lines.append(q.summary)
            if let d = ModelRatings.qualityDescription { lines.append(d) }
        }
        if let score = rating.score {
            if !lines.isEmpty { lines.append("") }
            lines.append("Web research: \(rating.label ?? "") · \(score)/100" + (rating.medianSeconds.map { " · ~\($0) s per answer" } ?? ""))
            if let s = rating.summary { lines.append(s) }
            if let s = rating.strengths, !s.isEmpty { lines.append("+ " + s.joined(separator: "\n+ ")) }
            if let w = rating.weaknesses, !w.isEmpty { lines.append("− " + w.joined(separator: "\n− ")) }
            if let b = ModelRatings.benchmarkDescription { lines.append(b) }
        }
        return lines.joined(separator: "\n")
    }
}
