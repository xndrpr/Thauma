import SwiftUI
import ThaumaCore

/// ⌘K: fuzzy search across every provider's models, shown inside the expanded glass card.
struct ModelSwitcherView: View {
    let model: LauncherModel

    private let rowHeight: CGFloat = 36
    private let maxHeight: CGFloat = 360

    var body: some View {
        let results = model.switcherResults
        Group {
            if results.isEmpty {
                emptyState
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(spacing: 2) {
                            ForEach(Array(results.enumerated()), id: \.element.id) { index, info in
                                row(info, selected: index == model.switcherSelection)
                                    .id(index)
                                    .onTapGesture { model.choose(info) }
                            }
                        }
                        .padding(8)
                    }
                    .onChange(of: model.switcherSelection) { _, index in
                        proxy.scrollTo(index)
                    }
                }
                .frame(height: min(CGFloat(results.count) * (rowHeight + 2) + 16, maxHeight))
            }
        }
    }

    private func row(_ info: ModelInfo, selected: Bool) -> some View {
        HStack(spacing: 8) {
            Text(info.displayName)
                .font(.system(size: 14, weight: .medium))
                .lineLimit(1)
            if info.displayName != info.name {
                Text(info.name)
                    .font(.system(size: 12))
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
            }
            Spacer(minLength: 12)
            if let rating = ModelRatings.rating(for: info, thinking: (Effort.nearest(model.session.effort, in: info.effortLevels) ?? .off) != .off) {
                RatingBadge(rating: rating)
            }
            if info.supportsThinking {
                Image(systemName: "brain").help("Supports thinking")
            }
            if info.supportsVision {
                Image(systemName: "eye").help("Accepts images")
            }
            Text(info.providerName)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.tertiary)
            Image(systemName: "checkmark")
                .font(.system(size: 11, weight: .semibold))
                .opacity(info.id == model.session.model?.id ? 1 : 0)
        }
        .font(.system(size: 11))
        .foregroundStyle(.secondary)
        .padding(.horizontal, 12)
        .frame(height: rowHeight)
        .background(selected ? AnyShapeStyle(.primary.opacity(0.08)) : AnyShapeStyle(.clear),
                    in: .rect(cornerRadius: 10, style: .continuous))
        .contentShape(.rect)
    }

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(model.session.availableModels.isEmpty ? "No models available." : "No matching models.")
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(.secondary)
            if model.session.availableModels.isEmpty {
                Text("Start Ollama, or add an Anthropic key or OpenAI-compatible endpoint in Settings.")
                    .font(.system(size: 12))
                    .foregroundStyle(.tertiary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 22)
        .padding(.vertical, 16)
    }
}
