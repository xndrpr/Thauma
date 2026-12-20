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

    public var isExpanded: Bool { !session.turns.isEmpty || isSwitching || isBrowsingHistory || previewImage != nil }

    // MARK: Image preview

    /// An image shown large inside the panel (click a thumbnail); nil when closed.
    public private(set) var previewImage: Data?

    public func showImage(_ data: Data) {
        withAnimation(LauncherMotion.morph) { previewImage = data }
    }

    public func closeImage() {
        withAnimation(LauncherMotion.morph) { previewImage = nil }
    }

    // MARK: History (⌘Y)

    public private(set) var isBrowsingHistory = false
    var historyQuery = "" { didSet { if oldValue != historyQuery { historySelection = 0 } } }
    var historySelection = 0

    var historyResults: [ChatSummary] {
        FuzzyMatch.rank(session.recentChats, query: historyQuery) { [$0.title, $0.searchText] }
    }

    public func toggleHistory() {
        historyQuery = ""
        if !isBrowsingHistory {
            session.reloadHistory()
            historySelection = 0
            if isSwitching { isSwitching = false }
        }
        withAnimation(LauncherMotion.morph) { isBrowsingHistory.toggle() }
    }

    public func moveHistorySelection(by delta: Int) {
        let count = historyResults.count
        guard count > 0 else { return }
        historySelection = (historySelection + delta + count) % count
    }

    func openChat(_ id: UUID) {
        cancelScreenCapture()
        session.open(id)
        historyQuery = ""
        followsTail = false
        withAnimation(LauncherMotion.morph) { isBrowsingHistory = false }
    }

    public func confirmHistory() {
        let results = historyResults
        guard results.indices.contains(historySelection) else { return }
        openChat(results[historySelection].id)
    }

    public func deleteSelectedChat() {
        let results = historyResults
        guard results.indices.contains(historySelection) else { return }
        session.deleteChat(results[historySelection].id)
        historySelection = min(historySelection, max(historyResults.count - 1, 0))
    }

    /// ⌘↑ (older) / ⌘↓ (newer) without opening the list.
    public func browseChats(_ step: Int) {
        cancelScreenCapture()
        query = ""
        withAnimation(LauncherMotion.morph) { session.browse(step) }
    }

    // MARK: Image attachments

    public struct Attachment: Identifiable, Equatable {
        public let id = UUID()
        public let data: Data
    }
    public private(set) var attachments: [Attachment] = []
    public private(set) var isCapturingScreen = false
    public private(set) var screenCaptureError: String?
    @ObservationIgnored public var onCaptureScreen: (() -> Void)?
    @ObservationIgnored private var screenCaptureTask: Task<Void, Never>?
    @ObservationIgnored private var screenAttachmentID: UUID?
    @ObservationIgnored private var submitAfterCapture = false

    public func captureScreen(using capture: @escaping @MainActor () async throws -> Data) {
        cancelScreenCapture()
        isCapturingScreen = true
        screenCaptureTask = Task {
            do {
                let data = try await capture()
                try Task.checkCancellation()
                guard let prepared = ImagePreparation.prepare(data) else {
                    throw CocoaError(.fileReadCorruptFile)
                }
                let attachment = Attachment(data: prepared)
                screenAttachmentID = attachment.id
                withAnimation(.smooth(duration: 0.25)) { attachments.append(attachment) }
            } catch {
                guard !Task.isCancelled else { return }
                screenCaptureError = error.localizedDescription
            }
            isCapturingScreen = false
            screenCaptureTask = nil
            let shouldSubmit = submitAfterCapture && screenCaptureError == nil
            submitAfterCapture = false
            if shouldSubmit { submit() }
        }
    }

    public func cancelScreenCapture() {
        screenCaptureTask?.cancel()
        screenCaptureTask = nil
        isCapturingScreen = false
        screenCaptureError = nil
        submitAfterCapture = false
        if let id = screenAttachmentID { removeAttachment(id) }
        screenAttachmentID = nil
    }

    /// Adds an image (any format NSImage reads), downscaled for upload.
    public func attachImage(_ data: Data) {
        guard let prepared = ImagePreparation.prepare(data) else { return }
        withAnimation(.smooth(duration: 0.25)) { attachments.append(Attachment(data: prepared)) }
    }

    public func removeAttachment(_ id: UUID) {
        withAnimation(.smooth(duration: 0.2)) { attachments.removeAll { $0.id == id } }
    }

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
            if isBrowsingHistory { isBrowsingHistory = false }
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

    /// Whether the effort slider is open (it replaces the pills row).
    public var showsEffortPicker = false
    /// Set by the app: double-clicking the den icon resets the panel's position.
    @ObservationIgnored public var onResetPosition: (() -> Void)?

    /// Models with only Off/On get a plain toggle; the slider is for models with real levels.
    public var effortIsToggle: Bool { session.effortLevels == [.off, .high] }

    /// Effort pill click: toggle on/off models directly, open the slider otherwise.
    public func effortPillTapped() {
        if effortIsToggle {
            withAnimation(.smooth(duration: 0.2)) { session.effort = session.currentEffort == .high ? .off : .high }
        } else {
            toggleEffortPicker()
        }
    }

    /// Choosing a level by clicking its label sets it and closes the slider.
    public func pickEffort(_ effort: Effort) {
        session.effort = effort
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(280))   // let the knob glide there first
            if showsEffortPicker { toggleEffortPicker() }
        }
    }

    /// ⌘T: step to the model's next effort level, wrapping around.
    public func toggleThinking() {
        let levels = session.effortLevels
        guard !levels.isEmpty, let current = session.currentEffort, let i = levels.firstIndex(of: current) else { return }
        session.effort = levels[(i + 1) % levels.count]
    }

    public func setEffort(_ effort: Effort) {
        session.effort = effort
    }

    public func toggleEffortPicker() {
        withAnimation(LauncherMotion.morph) { showsEffortPicker.toggle() }
    }

    func transcriptContentHeightChanged(_ height: CGFloat) {
        let clamped = min(max(height, LauncherLayout.minTranscriptHeight), LauncherLayout.maxTranscriptHeight)
        if clamped != transcriptHeight { transcriptHeight = clamped }
        if followsTail && height > LauncherLayout.maxTranscriptHeight {
            scrollPosition.scrollTo(edge: .bottom)
        }
    }

    public func submit() {
        if isCapturingScreen {
            submitAfterCapture = true
            return
        }
        screenCaptureError = nil
        var text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let images = attachments.map(\.data)
        guard !text.isEmpty || !images.isEmpty else { return }
        if text.isEmpty { text = "What's in this image?" }
        query = ""
        attachments = []
        screenAttachmentID = nil
        followsTail = true
        withAnimation(LauncherMotion.morph) { session.send(text, images: images) }
    }

    public func newChat() {
        cancelScreenCapture()
        query = ""
        attachments = []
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
    /// Room below the card: the pills row, or the taller effort slider that replaces it.
    public static let pillSpace: CGFloat = 78 + 10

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
