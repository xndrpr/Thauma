import Foundation
import SwiftUI
import ThaumaCore

/// Research ratings from Thauma's benchmark (bench/), shipped as model-ratings.json in the app's
/// Resources. Models that weren't benchmarked simply show no rating.
struct ModelRating: Decodable {
    let score: Int            // 0-100, weighted: accuracy 40%, completeness 30%, sourcing 20%, clarity 10%
    let stars: Double         // 1-5, half steps
    let label: String         // "Excellent", "Good", "Fair", "Poor"
    let summary: String       // one plain-language sentence
    let medianSeconds: Int
    let strengths: [String]
    let weaknesses: [String]
}

enum ModelRatings {
    private struct File: Decodable {
        let generated: String
        let benchmark: String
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

    /// Looks up by exact model name, then by family (e.g. "claude-opus-5-5" also matches
    /// "claude-opus-5-5-20261101").
    static func rating(for model: ModelInfo) -> ModelRating? {
        guard let models = file?.models else { return nil }
        if let r = models[model.name] { return r }
        return models.first { model.name.hasPrefix($0.key) }?.value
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
        .accessibilityLabel("Research rating \(rating.label), \(rating.score) out of 100")
    }

    private var color: Color {
        switch rating.score {
        case 80...: .green
        case 65..<80: .yellow
        case 50..<65: .orange
        default: .red
        }
    }

    private var tooltip: String {
        var lines = ["Research: \(rating.label) · \(rating.score)/100 · ~\(rating.medianSeconds) s per answer", rating.summary]
        if !rating.strengths.isEmpty { lines.append("+ " + rating.strengths.joined(separator: "\n+ ")) }
        if !rating.weaknesses.isEmpty { lines.append("− " + rating.weaknesses.joined(separator: "\n− ")) }
        if let b = ModelRatings.benchmarkDescription { lines.append(b) }
        return lines.joined(separator: "\n")
    }
}
