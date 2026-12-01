import SwiftUI
import ThaumaCore

/// The thinking-effort control: level labels over a dark track of twinkling dots that glow toward
/// a draggable white knob. Shows only the levels the current model supports.
struct EffortPicker: View {
    let levels: [Effort]
    let selected: Effort
    let onSelect: (Effort) -> Void
    /// A click on a label: select and close.
    var onPick: ((Effort) -> Void)?

    static let width: CGFloat = 320
    static let height: CGFloat = 78
    private let knobWidth: CGFloat = 30

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            GeometryReader { geo in
                ForEach(Array(levels.enumerated()), id: \.offset) { i, level in
                    Text(level.label(in: levels))
                        .font(.system(size: 11, weight: level == selected ? .semibold : .regular))
                        .foregroundStyle(level == selected ? AnyShapeStyle(.primary) : AnyShapeStyle(.secondary))
                        .fixedSize()
                        .position(x: labelX(i, width: geo.size.width), y: geo.size.height / 2)
                        .contentShape(.rect.inset(by: -6))
                        .onTapGesture { (onPick ?? onSelect)(level) }
                }
            }
            .frame(height: 14)

            GeometryReader { geo in
                let x = knobX(index(of: selected), width: geo.size.width)
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(.black.opacity(0.6))
                    TimelineView(.animation(minimumInterval: nil, paused: reduceMotion)) { timeline in
                        DotField(knobCenter: x, time: reduceMotion ? 0 : timeline.date.timeIntervalSinceReferenceDate)
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(.white)
                        .shadow(color: .black.opacity(0.35), radius: 3, y: 1)
                        .frame(width: knobWidth, height: geo.size.height - 4)
                        .offset(x: x - knobWidth / 2)
                }
                .animation(reduceMotion ? nil : .spring(duration: 0.32, bounce: 0.22), value: selected)
                .contentShape(.rect)
                .gesture(DragGesture(minimumDistance: 0).onChanged { value in
                    let level = nearestLevel(atX: value.location.x, width: geo.size.width)
                    if level != selected { onSelect(level) }
                })
            }
            .frame(height: 30)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
        .frame(width: Self.width, height: Self.height)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Thinking effort")
        .accessibilityValue(selected.label(in: levels))
        .accessibilityAdjustableAction { direction in
            let i = index(of: selected)
            switch direction {
            case .increment: if i + 1 < levels.count { onSelect(levels[i + 1]) }
            case .decrement: if i > 0 { onSelect(levels[i - 1]) }
            @unknown default: break
            }
        }
    }

    private func index(of level: Effort) -> Int { levels.firstIndex(of: level) ?? 0 }

    /// Knob centers spread evenly; the ends sit flush with the track.
    private func knobX(_ i: Int, width: CGFloat) -> CGFloat {
        guard levels.count > 1 else { return width - knobWidth / 2 - 2 }
        let usable = width - knobWidth - 4
        return 2 + knobWidth / 2 + usable * CGFloat(i) / CGFloat(levels.count - 1)
    }

    private func labelX(_ i: Int, width: CGFloat) -> CGFloat {
        // Labels align with the knob stops, nudged inward at the ends so they don't overhang.
        let x = knobX(i, width: width)
        if i == 0 { return max(x, 12) }
        if i == levels.count - 1 { return min(x, width - 12) }
        return x
    }

    private func nearestLevel(atX x: CGFloat, width: CGFloat) -> Effort {
        levels.indices.min { abs(knobX($0, width: width) - x) < abs(knobX($1, width: width) - x) }
            .map { levels[$0] } ?? selected
    }
}

/// A grid of small dots: sparse and dim at the left, denser and brighter toward the knob, each
/// twinkling on its own phase. Right of the knob only a faint grid remains.
private struct DotField: View {
    let knobCenter: CGFloat
    let time: TimeInterval

    var body: some View {
        Canvas { context, size in
            let step: CGFloat = 4.5, dot: CGFloat = 2.4
            let cols = Int(size.width / step), rows = Int(size.height / step)
            let edge = max(knobCenter - 14, 1)
            for c in 0..<cols {
                let x = CGFloat(c) * step + 2
                for r in 0..<rows {
                    let y = CGFloat(r) * step + 2.5
                    let seed = Double(((c &* 73_856_093) ^ (r &* 19_349_663)) & 0xFFFF) / 65_535
                    let rect = CGRect(x: x, y: y, width: dot, height: dot)
                    if x < edge {
                        let t = Double(x / edge)                     // 0 at the left, 1 at the knob
                        let density = pow(t, 1.6)
                        guard seed < density * 0.95 + 0.04 else { continue }
                        let twinkle = 0.55 + 0.45 * sin(time * (1.4 + seed * 2.2) + seed * 40)
                        let alpha = (0.18 + 0.82 * density) * twinkle
                        // Violet at the far end, warming to lilac-white close to the knob.
                        let color = Color(red: 0.62 + 0.38 * t, green: 0.45 + 0.5 * t * t, blue: 1.0)
                        context.fill(Path(rect), with: .color(color.opacity(alpha)))
                    } else {
                        context.fill(Path(rect), with: .color(.white.opacity(0.05)))
                    }
                }
            }
        }
    }
}
