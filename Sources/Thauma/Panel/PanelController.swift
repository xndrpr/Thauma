import AppKit
import QuartzCore
import SwiftUI
import ThaumaCore
import ThaumaUI

/// Owns the single, pre-built launcher panel. Showing is orderFront + a state flip; nothing is
/// constructed on the hotkey path. Event monitors exist only while the panel is visible.
@MainActor
final class PanelController: NSObject, NSWindowDelegate {
    let session: ChatSession
    let model: LauncherModel
    private let panel: LauncherPanel
    private let hostingView: NSHostingView<LauncherView>

    /// Reopening within this window restores the conversation; after it, start fresh.
    var restoreInterval: TimeInterval = 10 * 60

    private var isShown = false
    private var hideGeneration = 0
    private var isPositioning = false
    private var globalClickMonitor: Any?
    private var localKeyMonitor: Any?

    private let perf = PerfProbe.shared

    init(providers: [any Provider]) {
        session = ChatSession(providers: providers)
        model = LauncherModel(session: session)
        let size = LauncherLayout.panelSize
        panel = LauncherPanel(contentRect: NSRect(origin: .zero, size: size))
        hostingView = NSHostingView(rootView: LauncherView(model: model))
        super.init()

        hostingView.sizingOptions = []
        hostingView.frame = NSRect(origin: .zero, size: size)
        panel.contentView = hostingView
        panel.delegate = self
        perf.attach(to: session, view: hostingView)
        prewarm()
        Task { await session.refreshModels() }
    }

    // MARK: Show / hide

    func toggle() {
        isShown ? hide() : show()
    }

    func show() {
        let t0 = CACurrentMediaTime()
        hideGeneration += 1  // cancels a pending orderOut from an in-flight hide
        if !panel.isVisible {
            session.resetIfStale(after: restoreInterval)
            position()
        }
        // Key *before* the first frame: ordering front first draws one inactive (dimmed) frame of
        // the text field before it turns active. Non-activating, so the app underneath stays front.
        panel.makeKeyAndOrderFront(nil)
        isShown = true
        installMonitors()
        // If a hide is mid-flight, this retargets the same spring: it reverses from where it is.
        withAnimation(LauncherMotion.show) { model.isPresented = true }
        // The pills follow a beat later, morphing out of the bar.
        withAnimation(reduceMotion ? LauncherMotion.show : LauncherMotion.morph.delay(0.07)) { model.showsPills = true }
        perf.measureFirstFrame(in: hostingView, since: t0)
        if session.availableModels.isEmpty {
            Task { await session.refreshModels(); session.warmUp() }
        } else {
            session.warmUp()
        }
    }

    func hide() {
        guard isShown else { return }
        isShown = false
        removeMonitors()
        hideGeneration += 1
        let generation = hideGeneration
        withAnimation(LauncherMotion.hide, completionCriteria: .removed) {
            model.isPresented = false
            model.showsPills = false
        } completion: { [weak self] in
            guard let self, generation == self.hideGeneration else { return }
            self.panel.orderOut(nil)
        }
    }

    func togglePin() { model.togglePin() }

    private var reduceMotion: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

    /// For perf runs: show and submit a prompt.
    func ask(_ prompt: String) {
        show()
        model.newChat()
        model.query = prompt
        model.submit()
    }

    // MARK: Positioning (remembered per display, as the bar's top-left corner)

    private func position() {
        let screen = NSScreen.screens.first { NSMouseInRect(NSEvent.mouseLocation, $0.frame, false) }
            ?? NSScreen.main ?? NSScreen.screens[0]
        let visible = screen.visibleFrame
        let size = panel.frame.size
        let m = LauncherLayout.margin
        // Canvas top-left from the bar's top-left. Default: bar centered, upper third.
        var topLeft = PanelPositionStore.topLeft(for: screen) ?? NSPoint(
            x: visible.midX - LauncherLayout.barWidth / 2 - m,
            y: visible.maxY - visible.height * 0.22 + m
        )
        topLeft.x = min(max(topLeft.x, visible.minX - m), visible.maxX - size.width + m)
        // Keep at least the bar fully on screen; the transparent canvas below may overhang.
        topLeft.y = min(max(topLeft.y, visible.minY + LauncherLayout.barHeight + 2 * m), visible.maxY + m)
        isPositioning = true
        panel.setFrameTopLeftPoint(topLeft)
        isPositioning = false
    }

    func windowDidMove(_ notification: Notification) {
        guard !isPositioning, isShown, let screen = panel.screen else { return }
        PanelPositionStore.save(NSPoint(x: panel.frame.minX, y: panel.frame.maxY), for: screen)
    }

    func windowDidResignKey(_ notification: Notification) {
        if isShown && !model.isPinned { hide() }
    }

    // MARK: Event monitors (only while visible: zero idle cost)

    private func installMonitors() {
        if globalClickMonitor == nil {
            // Global monitors only see events destined for *other* apps: exactly "clicked outside".
            globalClickMonitor = NSEvent.addGlobalMonitorForEvents(
                matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]
            ) { [weak self] _ in
                MainActor.assumeIsolated {
                    guard let self, !self.model.isPinned else { return }
                    self.hide()
                }
            }
        }
        if localKeyMonitor == nil {
            localKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
                self?.handleKey(event) ?? event
            }
        }
    }

    private func removeMonitors() {
        if let m = globalClickMonitor { NSEvent.removeMonitor(m); globalClickMonitor = nil }
        if let m = localKeyMonitor { NSEvent.removeMonitor(m); localKeyMonitor = nil }
    }

    private func handleKey(_ event: NSEvent) -> NSEvent? {
        guard event.window === panel else { return event }
        let mods = event.modifierFlags.intersection([.command, .option, .control, .shift])
        let key = event.charactersIgnoringModifiers

        if model.isSwitching && mods.isEmpty {
            switch event.keyCode {
            case 125: model.moveSwitcherSelection(by: 1); return nil   // ↓
            case 126: model.moveSwitcherSelection(by: -1); return nil  // ↑
            case 53: model.toggleSwitcher(); return nil                 // esc closes the switcher first
            default: break
            }
        }
        if event.keyCode == 53 /* esc */ && mods.isEmpty {
            // First press stops a running generation; the next one hides.
            if !session.stop() { hide() }
            return nil
        }
        guard mods == .command else { return event }
        switch Self.shortcutKey(for: event, typed: key) {
        case ".": session.stop(); return nil
        case "p": togglePin(); return nil
        case "n": model.newChat(); return nil
        case "k": model.toggleSwitcher(); return nil
        case "t": withAnimation(.smooth(duration: 0.2)) { model.toggleThinking() }; return nil
        case "s": withAnimation(.smooth(duration: 0.2)) { model.toggleSearch() }; return nil
        default: return event
        }
    }

    /// The key a ⌘-shortcut refers to. Latin layouts (QWERTY, Dvorak, …) use the typed character,
    /// like macOS menus do. On non-Latin layouts (Russian, Greek, …) ⌘N types "т", so fall back to
    /// the physical key's US position, which is what macOS does for menu shortcuts there.
    static func shortcutKey(for event: NSEvent, typed: String?) -> String? {
        if let typed = typed?.lowercased(), typed.count == 1, typed.unicodeScalars.allSatisfy(\.isASCII) {
            return typed
        }
        let usKeys: [UInt16: String] = [45: "n", 35: "p", 40: "k", 17: "t", 1: "s", 47: "."]
        return usKeys[event.keyCode]
    }

    // MARK: Prewarm

    /// Renders the panel once offscreen at launch so the first hotkey press doesn't pay for
    /// layer/Metal setup.
    private func prewarm() {
        panel.alphaValue = 0
        panel.setFrameOrigin(NSPoint(x: -10_000, y: -10_000))
        panel.orderFrontRegardless()
        hostingView.layoutSubtreeIfNeeded()
        panel.display()
        panel.orderOut(nil)
        panel.alphaValue = 1
    }
}

enum PanelPositionStore {
    private static func key(for screen: NSScreen) -> String? {
        guard let id = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else { return nil }
        return "panelTopLeft.\(id.uint32Value)"
    }

    static func topLeft(for screen: NSScreen) -> NSPoint? {
        guard let key = key(for: screen), let s = UserDefaults.standard.string(forKey: key) else { return nil }
        let p = NSPointFromString(s)
        return p == .zero ? nil : p
    }

    static func save(_ topLeft: NSPoint, for screen: NSScreen) {
        guard let key = key(for: screen) else { return }
        UserDefaults.standard.set(NSStringFromPoint(topLeft), forKey: key)
    }
}
