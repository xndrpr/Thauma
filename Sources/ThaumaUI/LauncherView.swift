import SwiftUI
import ThaumaCore

public struct LauncherView: View {
    @Bindable var model: LauncherModel
    @FocusState private var fieldFocused: Bool
    @Namespace private var glass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(model: LauncherModel) {
        self.model = model
    }

    private var expanded: Bool { model.isExpanded }

    public var body: some View {
        // Container spacing is smaller than the gap between card and pills, so at rest they are
        // separate shapes; during transitions the shared container lets them morph into each other.
        GlassEffectContainer(spacing: 8) {
            VStack(alignment: .leading, spacing: 10) {
                card
                if model.showsPills {
                    if model.showsEffortPicker, !model.effortIsToggle, let current = model.session.currentEffort {
                        // The effort pill morphs into the slider card (same glassEffectID).
                        EffortPicker(levels: model.session.effortLevels, selected: current,
                                     onSelect: { model.setEffort($0) }, onPick: { model.pickEffort($0) })
                        .glassEffect(.regular, in: .rect(cornerRadius: 18, style: .continuous))
                        .glassEffectID("think", in: glass)
                        .glassEffectTransition(reduceMotion ? .identity : .matchedGeometry)
                    } else {
                        pills
                    }
                }
            }
        }
        .frame(width: LauncherLayout.barWidth, alignment: .topLeading)
        // Presentation: a small rise + scale. Reduce Motion → opacity only.
        .scaleEffect(model.isPresented || reduceMotion ? 1 : 0.94, anchor: .top)
        .offset(y: model.isPresented || reduceMotion ? 0 : 6)
        .opacity(model.isPresented ? 1 : 0)
        .allowsHitTesting(model.isPresented)
        .padding(LauncherLayout.margin)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        // Focus is set once (the view is built at launch and never torn down) and kept while hidden,
        // so showing the panel never starts with an unfocused, dimmed field.
        .onAppear { fieldFocused = true }
        .onChange(of: model.isPresented) { _, presented in
            if presented { fieldFocused = true }
        }
        // The panel is only visible while key (or pinned): always draw the active control style.
        .environment(\.controlActiveState, .key)
        .environment(\.openURL, OpenURLAction { url in
            guard ["https", "http"].contains(url.scheme?.lowercased()) else { return .systemAction }
            Task { @MainActor in
                do { try await WebBrowser.Catalog().resolve().open(url) }
                catch { NSAlert(error: error).runModal() }
            }
            return .handled
        })
    }

    /// The single glass shape: a capsule when compact; on submit the same glass (same
    /// glassEffectID) grows into the conversation panel in one spring.
    private var card: some View {
        VStack(spacing: 0) {
            inputRow
                .frame(height: LauncherLayout.barHeight)
            if let image = model.previewImage {
                ImagePreviewView(model: model, data: image)
                    .transition(.opacity)
            } else if model.isSwitching {
                ModelSwitcherView(model: model)
                    .transition(.opacity)
            } else if model.isBrowsingHistory {
                HistoryView(model: model)
                    .transition(.opacity)
            } else if expanded {
                TranscriptView(model: model)
                    .frame(height: model.transcriptHeight, alignment: .top)
                    .animation(reduceMotion ? nil : LauncherMotion.grow, value: model.transcriptHeight)
                    .transition(.opacity)
            }
        }
        .frame(width: LauncherLayout.barWidth)
        .glassEffect(.regular, in: .rect(cornerRadius: expanded ? 24 : LauncherLayout.barHeight / 2, style: .continuous))
        .glassEffectID("card", in: glass)
        // With the effort slider open, a click anywhere on the card closes it.
        .simultaneousGesture(TapGesture().onEnded {
            if model.showsEffortPicker { model.toggleEffortPicker() }
        })
        // Drop images onto the panel to attach them.
        .onDrop(of: [.image, .fileURL], isTargeted: nil) { providers in
            for provider in providers {
                if provider.hasItemConformingToTypeIdentifier("public.image") {
                    _ = provider.loadDataRepresentation(for: .image) { data, _ in
                        if let data { Task { @MainActor in model.attachImage(data) } }
                    }
                } else {
                    _ = provider.loadObject(ofClass: URL.self) { url, _ in
                        if let url, let data = try? Data(contentsOf: url) { Task { @MainActor in model.attachImage(data) } }
                    }
                }
            }
            return true
        }
    }

    private var inputRow: some View {
        HStack(spacing: 12) {
            Image(nsImage: DenMark.template(size: 21))
                .foregroundStyle(.secondary)
                .frame(width: 28, height: 28)
                .contentShape(.rect)
                .onTapGesture(count: 2) { model.onResetPosition?() }
                .help("Drag to move · double-click to reset position")
                .accessibilityLabel("Drag to move; double-click to reset position")

            if !model.attachments.isEmpty && !model.isSwitching && !model.isBrowsingHistory {
                AttachmentStrip(model: model)
            }

            // The placeholder is drawn here, not by the text field: AppKit draws a field's own
            // placeholder dimmed until den becomes the active app, which the non-activating
            // panel delays, so it showed gray for about a second before turning white.
            TextField("", text: fieldText)
                .textFieldStyle(.plain)
                .font(.system(size: 22))
                .focused($fieldFocused)
                .background(alignment: .leading) {
                    if fieldText.wrappedValue.isEmpty {
                        Text(placeholder)
                            .font(.system(size: 22))
                            .foregroundStyle(.secondary)
                            .allowsHitTesting(false)
                            .accessibilityHidden(true)
                    }
                }
                .accessibilityLabel(placeholder)
                .onSubmit {
                    if model.isSwitching { model.confirmSwitch() }
                    else if model.isBrowsingHistory { model.confirmHistory() }
                    else { model.submit() }
                }

            if model.onCaptureScreen != nil && !model.isSwitching && !model.isBrowsingHistory {
                Button { model.onCaptureScreen?() } label: {
                    if model.isCapturingScreen {
                        ProgressView().controlSize(.small)
                    } else {
                        Image(systemName: model.screenCaptureError == nil ? "camera.viewfinder" : "exclamationmark.triangle")
                            .font(.system(size: 19))
                            .foregroundStyle(model.screenCaptureError == nil ? Color.secondary : Color.orange)
                    }
                }
                .buttonStyle(.plain)
                .disabled(model.isCapturingScreen)
                .help(model.screenCaptureError ?? "Attach screen (⌥⇧Space)")
                .accessibilityLabel(model.screenCaptureError ?? "Attach screen")
            }

            if model.session.isStreaming {
                Button {
                    model.session.stop()
                } label: {
                    Image(systemName: "stop.circle.fill")
                        .font(.system(size: 20))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .help("Stop (⌘.)")
                .transition(.opacity.combined(with: .scale(0.8)))
            }
        }
        .padding(.horizontal, 18)
        .contentShape(.rect)
        .gesture(WindowDragGesture())
        .animation(.smooth(duration: 0.2), value: model.session.isStreaming)
    }

    private var placeholder: String {
        if model.isSwitching { return "Switch model" }
        if model.isBrowsingHistory { return "Search chats" }
        if model.isCapturingScreen { return "Capturing screen…" }
        if model.screenCaptureError != nil { return "Screen capture failed · hover for details" }
        if !model.attachments.isEmpty { return "Ask about the image" }
        return model.session.turns.isEmpty ? "Ask anything" : "Ask a follow-up"
    }

    /// One field serves both the prompt and the ⌘K model search.
    private var fieldText: Binding<String> {
        Binding(
            get: { model.isSwitching ? model.switcherQuery : model.isBrowsingHistory ? model.historyQuery : model.query },
            set: {
                if model.isSwitching { model.switcherQuery = $0 }
                else if model.isBrowsingHistory { model.historyQuery = $0 }
                else { model.query = $0 }
            }
        )
    }

    // MARK: Pills

    /// Controls live in glass pills that morph out of the bar (same container, glassEffectIDs).
    private var pills: some View {
        HStack(spacing: 8) {
            pill(id: "model", help: "Switch model (⌘K)", action: model.toggleSwitcher) {
                Image(systemName: model.session.model?.providerID == "ollama" ? "desktopcomputer" : "cloud")
                Text(model.session.model?.displayName ?? "No model")
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .frame(maxWidth: 260)
                Image(systemName: "chevron.up.chevron.down").font(.system(size: 9, weight: .semibold))
            }
            if model.session.canToggleThinking, let current = model.session.currentEffort {
                let levels = model.session.effortLevels
                let toggle = model.effortIsToggle
                pill(id: "think", tinted: current > (levels.first ?? .off),
                     help: toggle ? "Thinking \(current == .off ? "off" : "on") (⌘T): slower first token, better on hard problems"
                                  : "Thinking effort: \(current.label(in: levels)). Click to adjust, ⌘T to step.",
                     action: model.effortPillTapped) {
                    Image(systemName: "brain")
                    Text(toggle || current == .off ? "Think" : current.label(in: levels))
                        .contentTransition(.numericText())
                    if !toggle {
                        Image(systemName: "chevron.up").font(.system(size: 8, weight: .bold))
                    }
                }
            }
            if model.session.canSearch {
                let on = model.session.searchEnabled
                pill(id: "search", tinted: on,
                     help: on ? "Web search on (⌘S): the model searches when it needs to"
                              : "Web search off (⌘S)",
                     action: { withAnimation(.smooth(duration: 0.2)) { model.toggleSearch() } }) {
                    Image(systemName: "globe")
                    Text("Search")
                }
            }
            pill(id: "history", tinted: model.isBrowsingHistory, help: "Chats (⌘Y) · ⌘↑ ⌘↓ to step through", action: model.toggleHistory) {
                Image(systemName: "clock.arrow.circlepath")
            }
            if model.isPinned {
                pill(id: "pin", tinted: true, help: "Pinned (⌘P)", action: model.togglePin) {
                    Image(systemName: "pin.fill")
                }
            }
        }
    }

    private func pill<Label: View>(id: String, tinted: Bool = false, help: String,
                                   action: @escaping () -> Void, @ViewBuilder label: () -> Label) -> some View {
        Button(action: action) {
            HStack(spacing: 6) { label() }
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(tinted ? AnyShapeStyle(.white) : AnyShapeStyle(.secondary))
                .padding(.horizontal, 12)
                .frame(height: LauncherLayout.pillHeight)
                .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .glassEffect(tinted ? .regular.tint(.accentColor.opacity(0.55)).interactive() : .regular.interactive(), in: .capsule)
        .glassEffectID(id, in: glass)
        .glassEffectTransition(reduceMotion ? .identity : .matchedGeometry)
        .help(help)
    }
}

// MARK: Transcript

struct TranscriptView: View {
    @Bindable var model: LauncherModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                ForEach(model.session.turns) { turn in
                    TurnView(turn: turn, onOpenImage: model.showImage)
                    if let shortcut = turn.shortcut {
                        VStack(alignment: .leading, spacing: 8) {
                            Label(shortcut.name, systemImage: "command")
                                .font(.headline).fixedSize(horizontal: false, vertical: true)
                            HStack {
                                Button("Cancel") { model.session.resolveShortcut(turn, approve: false) }
                                Button("Run shortcut") { model.session.resolveShortcut(turn, approve: true) }
                                    .buttonStyle(.borderedProminent)
                            }
                        }.frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
            .padding(.horizontal, 22)
            .padding(.top, 6)
            .padding(.bottom, 18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height in
                model.transcriptContentHeightChanged(height)
            }
        }
        .scrollIndicators(.automatic)
        .scrollPosition($model.scrollPosition)
        // Follow the stream unless the user scrolls away; resume when they return to the bottom.
        .onScrollPhaseChange { _, phase, context in
            guard phase == .idle else { return }
            let g = context.geometry
            model.followsTail = g.contentOffset.y + g.containerSize.height >= g.contentSize.height - 24
        }
        .scrollEdgeEffectStyle(.soft, for: .top)
    }
}

struct TurnView: View {
    let turn: Turn
    var onOpenImage: (Data) -> Void = { _ in }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(turn.prompt)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(.secondary)
                .textSelection(.enabled)
            TurnImages(images: turn.images, onOpen: onOpenImage)

            ThinkingView(turn: turn)
            SearchActivityView(searches: turn.searches)
            AnswerView(text: turn.answer, live: turn.isActive, fade: turn.fade, sources: turn.sources.map(\.url))
            if !turn.sources.isEmpty && !turn.isActive {
                SourcesView(sources: turn.sources).transition(.opacity)
            }

            switch turn.state {
            case .waiting:
                ProgressView().controlSize(.small)
            case .stopped:
                Label("Stopped", systemImage: "stop.fill")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.tertiary)
            case let .failed(message):
                Text(inlineMarkdown(message))
                    .font(.system(size: 13))
                    .foregroundStyle(.red.opacity(0.85))
                    .textSelection(.enabled)
            default:
                EmptyView()
            }

            // Model, speed, size and time of the answer; shown while hovering. The line keeps its space
            // when hidden, so hovering doesn't shift the transcript.
            if !turn.isActive, !turn.stats.line.isEmpty {
                Text(turn.stats.line)
                    .font(.system(size: 11).monospacedDigit())
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
                    .opacity(turn.hovered ? 1 : 0)
                    .animation(.easeOut(duration: 0.15), value: turn.hovered)
                    .accessibilityHidden(!turn.hovered)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .onHover { turn.hovered = $0 }
    }
}

struct ThinkingView: View {
    let turn: Turn

    var body: some View {
        if turn.state == .thinking {
            VStack(alignment: .leading, spacing: 4) {
                Label("Thinking", systemImage: "brain")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.secondary)
                    .symbolEffect(.pulse, options: .repeating)
                // A 3-line window pinned to the newest text: new words land on the bottom line and
                // older lines scroll up under a soft fade (a lineLimit would show the oldest lines
                // and truncate the newest, which reads as text flowing backwards).
                Text(String(turn.thinking.suffix(600)).trimmingCharacters(in: .whitespacesAndNewlines))
                    .font(.system(size: 12))
                    .foregroundStyle(.tertiary)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, minHeight: 48, maxHeight: 48, alignment: .bottomLeading)
                    .clipped()
                    .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.45)],
                                         startPoint: .top, endPoint: .bottom))
            }
        } else if let duration = turn.thinkingDuration, !turn.thinking.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                Button {
                    withAnimation(.smooth(duration: 0.25)) { turn.showsThinking.toggle() }
                } label: {
                    Label("Thought for \(Self.format(duration))",
                          systemImage: turn.showsThinking ? "chevron.down" : "chevron.right")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.secondary)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                if turn.showsThinking {
                    Text(turn.thinking.trimmingCharacters(in: .whitespacesAndNewlines))
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                }
            }
        }
    }

    static func format(_ t: TimeInterval) -> String {
        t < 60 ? "\(Int(t.rounded()))s" : "\(Int(t) / 60)m \(Int(t) % 60)s"
    }
}

func inlineMarkdown(_ s: String) -> AttributedString {
    (try? AttributedString(markdown: s, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)))
        ?? AttributedString(s)
}
