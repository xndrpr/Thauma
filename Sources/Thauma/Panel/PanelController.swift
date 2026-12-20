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

    private let perf = PerfProbe.shared

    init(providers: [any Provider]) {
        session = ChatSession(providers: providers)
        session.store = ChatStore()
        model = LauncherModel(session: session)
        let size = LauncherLayout.panelSize
        panel = LauncherPanel(contentRect: NSRect(origin: .zero, size: size))
        hostingView = NSHostingView(rootView: LauncherView(model: model))
        super.init()

        hostingView.sizingOptions = []
        hostingView.frame = NSRect(origin: .zero, size: size)
        panel.contentView = hostingView
        panel.delegate = self
        panel.keyHandler = { [weak self] event in self?.handleKey(event) ?? false }
        model.onResetPosition = { [weak self] in self?.resetPosition() }
        model.onCaptureScreen = { [weak self] in self?.captureScreen() }
        perf.attach(to: session, view: hostingView)
        prewarm()
        Task { await session.refreshModels() }
    }

    // MARK: Show / hide

    func toggle() {
        isShown ? hide() : show()
    }

    func show(captureOnOpen: Bool = true) {
        let wasShown = isShown
        let t0 = CACurrentMediaTime()
        hideGeneration += 1  // cancels a pending orderOut from an in-flight hide
        if !panel.isVisible {
            session.resetIfStale(after: restoreInterval)
            position()
            // Pin the panel to the system's light/dark mode before the first frame. Left to adapt,
            // the glass starts in light-mode colors and switches about a second later, which
            // shows as gray text turning white on a dark Mac.
            let dark = NSApp.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            panel.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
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
        if !wasShown && captureOnOpen && UserDefaults.standard.bool(forKey: ScreenCapture.autoCaptureKey)
            && session.model?.supportsVision != false {
            captureScreen()
        }
        if session.availableModels.isEmpty {
            Task { await session.refreshModels(); session.warmUp() }
        } else {
            session.warmUp()
        }
    }

    func hide() {
        guard isShown else { return }
        isShown = false
        model.cancelScreenCapture()
        removeMonitors()
        hideGeneration += 1
        let generation = hideGeneration
        model.showsEffortPicker = false
        withAnimation(LauncherMotion.hide, completionCriteria: .removed) {
            model.isPresented = false
            model.showsPills = false
        } completion: { [weak self] in
            guard let self, generation == self.hideGeneration else { return }
            self.panel.orderOut(nil)
        }
    }

    func openWithScreen() {
        if !isShown { show(captureOnOpen: false) }
        if model.isSwitching { model.toggleSwitcher() }
        if model.isBrowsingHistory { model.toggleHistory() }
        captureScreen()
    }

    private func captureScreen() {
        guard !model.isSwitching, !model.isBrowsingHistory else { return }
        let screen = panel.screen ?? NSScreen.main
        guard let id = screen?.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else { return }
        model.captureScreen { try await ScreenCapture.capture(displayID: id.uint32Value) }
    }

    func togglePin() { model.togglePin() }

    private var reduceMotion: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

    /// For perf runs: show and submit a prompt.
    func ask(_ prompt: String) {
        show(captureOnOpen: false)
        model.newChat()
        model.query = prompt
        model.submit()
    }

    // MARK: Positioning (remembered per display, as the bar's top-left corner)

    /// Forgets the saved position on the current display and moves the panel back to the default
    /// spot (centered, upper third). Double-click the den icon or use the menu bar item.
    func resetPosition() {
        let screen = panel.screen ?? NSScreen.screens.first { NSMouseInRect(NSEvent.mouseLocation, $0.frame, false) } ?? NSScreen.main
        if let screen { PanelPositionStore.clear(for: screen) }
        if panel.isVisible { position() }
    }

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

    }

    private func removeMonitors() {
        if let m = globalClickMonitor { NSEvent.removeMonitor(m); globalClickMonitor = nil }

    }

    /// Returns true if the key press was handled (and must not reach the text field).
    private func handleKey(_ event: NSEvent) -> Bool {
        let mods = event.modifierFlags.intersection([.command, .option, .control, .shift])
        let key = Self.shortcutKey(for: event, typed: event.charactersIgnoringModifiers)

        if model.isBrowsingHistory && mods.isEmpty {
            switch event.keyCode {
            case 125: model.moveHistorySelection(by: 1); return true    // ↓
            case 126: model.moveHistorySelection(by: -1); return true   // ↑
            case 53: model.toggleHistory(); return true                 // esc closes the list first
            default: break
            }
        }
        if model.isBrowsingHistory && mods == .command && event.keyCode == 51 {  // ⌘⌫ deletes the chat
            model.deleteSelectedChat(); return true
        }
        if mods == .command && (event.keyCode == 126 || event.keyCode == 125) && !model.isSwitching && !model.isBrowsingHistory {
            model.browseChats(event.keyCode == 126 ? 1 : -1); return true  // ⌘↑ older, ⌘↓ newer chat
        }
        if model.isSwitching && mods.isEmpty {
            switch event.keyCode {
            case 125: model.moveSwitcherSelection(by: 1); return true   // ↓
            case 126: model.moveSwitcherSelection(by: -1); return true  // ↑
            case 53: model.toggleSwitcher(); return true                 // esc closes the switcher first
            default: break
            }
        }
        if model.previewImage != nil && mods.isEmpty && event.keyCode == 53 {
            model.closeImage(); return true                                // esc closes the image first
        }
        if model.showsEffortPicker && mods.isEmpty && event.keyCode == 53 {
            model.toggleEffortPicker(); return true                       // esc closes the slider first
        }
        if model.showsEffortPicker && mods.isEmpty, event.keyCode == 123 || event.keyCode == 124 {
            let levels = session.effortLevels                             // ← → move the slider
            if let cur = session.currentEffort, let i = levels.firstIndex(of: cur) {
                let j = event.keyCode == 124 ? min(i + 1, levels.count - 1) : max(i - 1, 0)
                model.setEffort(levels[j])
            }
            return true
        }
        if event.keyCode == 53 /* esc */ && mods.isEmpty {
            // First press stops a running generation; the next one hides.
            if !session.stop() { hide() }
            return true
        }
        // Standard editing, sent straight to whatever has focus: the input field, or selected
        // answer text. (The app's Edit menu only works while den is the active app.)
        let edit: [String: Selector] = [
            "a": #selector(NSText.selectAll(_:)), "c": #selector(NSText.copy(_:)),
            "v": #selector(NSText.paste(_:)), "x": #selector(NSText.cut(_:)), "z": Selector(("undo:")),
        ]
        if mods == [.command, .shift], key == "z" {
            return panel.firstResponder?.tryToPerform(Selector(("redo:")), with: nil) ?? false
        }
        guard mods == .command else { return false }
        // ⌘V with an image on the clipboard attaches it instead of pasting text.
        if key == "v", !model.isSwitching, !model.isBrowsingHistory {
            let images = ImagePreparation.fromPasteboard()
            if !images.isEmpty {
                images.forEach(model.attachImage)
                return true
            }
        }
        if let key, let action = edit[key] {
            _ = panel.firstResponder?.tryToPerform(action, with: nil)
            return true  // consumed either way: an unhandled ⌘-key would beep
        }
        switch key {
        case ".": session.stop()
        case "p": togglePin()
        case "n": model.newChat()
        case "k": model.toggleSwitcher()
        case "y": model.toggleHistory()
        case "t": withAnimation(.smooth(duration: 0.2)) { model.toggleThinking() }
        case "s": withAnimation(.smooth(duration: 0.2)) { model.toggleSearch() }
        default: return false
        }
        return true
    }

    /// The key a ⌘-shortcut refers to. Latin layouts (QWERTY, Dvorak, …) use the typed character,
    /// like macOS menus do. On non-Latin layouts (Russian, Greek, …) ⌘N types "т", so fall back to
    /// the physical key's US position, which is what macOS does for menu shortcuts there.
    static func shortcutKey(for event: NSEvent, typed: String?) -> String? {
        if let typed = typed?.lowercased(), typed.count == 1, typed.unicodeScalars.allSatisfy(\.isASCII) {
            return typed
        }
        let usKeys: [UInt16: String] = [45: "n", 35: "p", 40: "k", 17: "t", 1: "s", 47: ".",
                                        0: "a", 8: "c", 9: "v", 7: "x", 6: "z", 16: "y"]
        return usKeys[event.keyCode]
    }

    // MARK: Developer diagnostics

    /// `key:<keyCode>:<char>` posts a synthetic ⌘-key press through the normal event path and logs
    /// what happened (beep, first responder, selection, pasteboard).
    func diagnoseKey(_ spec: String) {
        let parts = spec.split(separator: ":", omittingEmptySubsequences: false)
        guard parts.count == 2, let code = UInt16(parts[0]) else { return }
        let ch = String(parts[1])
        panel.onUnhandled = { sel in print("[keys] UNHANDLED (beep): \(sel)"); fflush(stdout) }
        let pbBefore = NSPasteboard.general.changeCount
        for type in [NSEvent.EventType.keyDown, .keyUp] {
            if let e = NSEvent.keyEvent(with: type, location: .zero, modifierFlags: .command, timestamp: ProcessInfo.processInfo.systemUptime,
                                        windowNumber: panel.windowNumber, context: nil, characters: ch,
                                        charactersIgnoringModifiers: ch, isARepeat: false, keyCode: code) {
                NSApp.postEvent(e, atStart: false)
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [self] in
            let responder = panel.firstResponder.map { String(describing: type(of: $0)) } ?? "nil"
            let selection = (panel.firstResponder as? NSTextView).map { "\($0.selectedRange())" } ?? "-"
            print("[keys] ⌘\(ch) code=\(code): appActive=\(NSApp.isActive) key=\(panel.isKeyWindow) responder=\(responder) selection=\(selection) switcher=\(model.isSwitching) pasteboardChanged=\(NSPasteboard.general.changeCount != pbBefore)")
            fflush(stdout)
        }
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

    static func clear(for screen: NSScreen) {
        guard let key = key(for: screen) else { return }
        UserDefaults.standard.removeObject(forKey: key)
    }

    static func save(_ topLeft: NSPoint, for screen: NSScreen) {
        guard let key = key(for: screen) else { return }
        UserDefaults.standard.set(NSStringFromPoint(topLeft), forKey: key)
    }
}
