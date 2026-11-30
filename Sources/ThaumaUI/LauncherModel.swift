import Observation
import SwiftUI
import ThaumaCore

@MainActor
@Observable
public final class LauncherModel {
    /// Drives the show/hide spring. The view is never torn down; only this flips.
    public var isPresented = false
    public var isPinned = false
    /// Pills (model, think, pin) are shown a beat after the bar, so they visibly morph out of it.
    public var showsPills = false
    public var query = ""
    public let session: ChatSession
    /// Height of the transcript area: content height clamped to the cap. Stored (not computed)
    /// so views only invalidate when the *clamped* value changes, i.e. never once the cap is hit.
    public private(set) var transcriptHeight: CGFloat = LauncherLayout.minTranscriptHeight
    /// Scroll position of the transcript, driven programmatically to follow the stream.
    var scrollPosition = ScrollPosition(edge: .bottom)
    /// True while the transcript should stick to the newest text. Cleared when the user scrolls
    /// away from the bottom; restored when they scroll back or send a new prompt.
    @ObservationIgnored var followsTail = true

    public init(session: ChatSession) {
        self.session = session
    }

    public var isExpanded: Bool { !session.turns.isEmpty || isSwitching }

    // MARK: Model switcher (⌘K)

    public private(set) var isSwitching = false
    var switcherQuery = "" { didSet { if oldValue != switcherQuery { switcherSelection = 0 } } }
    var switcherSelection = 0

    var switcherResults: [ModelInfo] {
        FuzzyMatch.rank(session.availableModels, query: switcherQuery) {
            [$0.displayName, $0.name, $0.providerName]
        }
    }

    public func toggleSwitcher() {
        switcherQuery = ""
        if !isSwitching {
            switcherSelection = session.availableModels.firstIndex { $0.id == session.model?.id } ?? 0
            Task { await session.refreshModels() }
        }
        withAnimation(LauncherMotion.morph) { isSwitching.toggle() }
    }

    public func moveSwitcherSelection(by delta: Int) {
        let count = switcherResults.count
        guard count > 0 else { return }
        switcherSelection = (switcherSelection + delta + count) % count
    }

    func choose(_ model: ModelInfo) {
        session.select(model)
        switcherQuery = ""
        withAnimation(LauncherMotion.morph) { isSwitching = false }
    }

    func confirmSwitch() {
        let results = switcherResults
        guard results.indices.contains(switcherSelection) else { return }
        choose(results[switcherSelection])
    }

    public func togglePin() {
        withAnimation(LauncherMotion.morph) { isPinned.toggle() }
    }

    public func toggleSearch() {
        guard session.canSearch else { return }
        session.searchEnabled.toggle()
    }

    public func toggleThinking() {
        guard session.canToggleThinking else { return }
        session.thinkingEnabled.toggle()
    }

    func transcriptContentHeightChanged(_ height: CGFloat) {
        let clamped = min(max(height, LauncherLayout.minTranscriptHeight), LauncherLayout.maxTranscriptHeight)
        if clamped != transcriptHeight { transcriptHeight = clamped }
        if followsTail && height > LauncherLayout.maxTranscriptHeight {
            scrollPosition.scrollTo(edge: .bottom)
        }
    }

    public func submit() {
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        query = ""
        followsTail = true
        withAnimation(LauncherMotion.morph) { session.send(text) }
    }

    public func newChat() {
        query = ""
        withAnimation(LauncherMotion.morph) { session.reset() }
    }
}

public enum LauncherLayout {
    public static let barWidth: CGFloat = 680
    public static let barHeight: CGFloat = 60
    public static let maxTranscriptHeight: CGFloat = 520
    public static let minTranscriptHeight: CGFloat = 52
    /// Clear margin around the glass so its edge highlights and shadow aren't clipped by the window.
    public static let margin: CGFloat = 24
    public static let pillHeight: CGFloat = 32
    public static let pillSpace: CGFloat = pillHeight + 10

    /// The panel is a fixed canvas sized for the expanded state. The window never resizes; all
    /// growth happens inside SwiftUI so the morph is one continuous animation. Transparent areas
    /// pass clicks through to the app below.
    public static var panelSize: CGSize {
        CGSize(width: barWidth + margin * 2,
               height: barHeight + maxTranscriptHeight + pillSpace + margin * 2)
    }
}

public enum LauncherMotion {
    // Springs are velocity-preserving: retargeting mid-flight reverses smoothly from the current state.
    public static let show = Animation.spring(duration: 0.34, bounce: 0.18)
    public static let hide = Animation.spring(duration: 0.22, bounce: 0)
    public static let morph = Animation.spring(duration: 0.42, bounce: 0.16)
    public static let grow = Animation.spring(duration: 0.3, bounce: 0)
}
