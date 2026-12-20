import AppKit
import Observation
import SwiftUI
import ThaumaCore
import ThaumaUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var panelController: PanelController!
    private var hotKey: GlobalHotKey!
    private var statusItem: NSStatusItem!
    private var settingsWindow: NSWindow?
    private var openItem: NSMenuItem!
    private var screenItem: NSMenuItem!
    private var autoScreenItem: NSMenuItem!
    private let providerSettings = ProviderSettings()

    func applicationDidFinishLaunching(_ notification: Notification) {
        quitOtherCopies()
        var providers = providerSettings.providers()
        if PerfProbe.shared.enabled, let path = ProcessInfo.processInfo.environment["THAUMA_PERF_REPLAY"] {
            providers = [ReplayProvider(url: URL(fileURLWithPath: path))]
        }
        panelController = PanelController(providers: providers)
        panelController.session.searchEngine = providerSettings.webSearchEngine()
        panelController.session.enabledShortcuts = providerSettings.enabledShortcuts
        hotKey = GlobalHotKey()
        hotKey.onPress = { [weak self] in self?.panelController.toggle() }
        hotKey.onScreenPress = { [weak self] in self?.panelController.openWithScreen() }
        PerfProbe.shared.installRemoteControl(
            toggle: { [weak self] in self?.panelController.toggle() },
            ask: { [weak self] prompt in self?.panelController.ask(prompt) },
            action: { [weak self] name in
                guard let model = self?.panelController.model else { return }
                if name.hasPrefix("query:") { model.query = String(name.dropFirst(6)); return }
                if name.hasPrefix("key:") { self?.panelController.diagnoseKey(String(name.dropFirst(4))); return }
                if name.hasPrefix("model:"), let m = model.session.availableModels.first(where: { $0.name == String(name.dropFirst(6)) }) {
                    model.session.select(m); return
                }
                switch name {
                case "state":
                    print("[state] thaumaActive=\(NSApp.isActive) frontmost=\(NSWorkspace.shared.frontmostApplication?.localizedName ?? "?")"); fflush(stdout)
                case "effort": model.toggleEffortPicker()
                case "history": model.toggleHistory()
                case "preview-test": if let a = model.attachments.first { model.showImage(a.data) }
                case "attach-test":
                    // A generated test image (never the user's clipboard).
                    let img = NSImage(size: NSSize(width: 400, height: 300), flipped: false) { r in
                        NSGradient(colors: [.systemTeal, .systemIndigo])!.draw(in: r, angle: 45)
                        return true
                    }
                    if let tiff = img.tiffRepresentation { model.attachImage(tiff) }
                case "backdrop": Showcase.showBackdrop()
                case "nobackdrop": Showcase.hideBackdrop()
                case "search-on": model.session.searchEnabled = true
                case "search-off": model.session.searchEnabled = false
                case "think-off": model.session.thinkingEnabled = false
                case "newchat": model.newChat()
                case "report":
                    let expanded = model.isExpanded
                    print("[showcase] expanded=\(expanded) transcriptHeight=\(model.transcriptHeight)"); fflush(stdout)
                case "switcher": model.toggleSwitcher()
                case "down": model.moveSwitcherSelection(by: 1)
                case "thinking": model.toggleThinking()
                case "pin": if !model.isPinned { model.togglePin() }
                default: break
                }
            }
        )
        setUpStatusItem()
        setUpEditMenu()
    }

    /// Menu-bar-only apps have no main menu, so ⌘C/⌘V/⌘A/⌘Z would do nothing in the text field.
    /// A main menu that is never shown provides them (and macOS maps menu shortcuts correctly on
    /// non-Latin keyboard layouts).
    private func setUpEditMenu() {
        let main = NSMenu()
        let editItem = NSMenuItem()
        let edit = NSMenu(title: "Edit")
        edit.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        let redo = edit.addItem(withTitle: "Redo", action: Selector(("redo:")), keyEquivalent: "z")
        redo.keyEquivalentModifierMask = [.command, .shift]
        edit.addItem(.separator())
        edit.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editItem.submenu = edit
        main.addItem(editItem)
        NSApp.mainMenu = main
    }

    private func setUpStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.button?.image = DenMark.template(size: 18)

        let menu = NSMenu()
        menu.delegate = self
        openItem = menu.addItem(withTitle: "Open den", action: #selector(openLauncher), keyEquivalent: "")
        openItem.target = self
        screenItem = menu.addItem(withTitle: "Open with Screen", action: #selector(openWithScreen), keyEquivalent: "")
        screenItem.target = self
        autoScreenItem = menu.addItem(withTitle: "Capture Screen on Open", action: #selector(toggleAutoScreen), keyEquivalent: "")
        autoScreenItem.target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: "Reset Panel Position", action: #selector(resetPosition), keyEquivalent: "").target = self
        menu.addItem(withTitle: "Settings…", action: #selector(openSettings), keyEquivalent: ",").target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit den", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        statusItem.menu = menu
    }

    @objc private func openWithScreen() { panelController.openWithScreen() }
    @objc private func toggleAutoScreen() {
        let defaults = UserDefaults.standard
        defaults.set(!defaults.bool(forKey: ScreenCapture.autoCaptureKey), forKey: ScreenCapture.autoCaptureKey)
    }

    @objc private func openLauncher() { panelController.show() }
    @objc private func resetPosition() { panelController.resetPosition() }

    /// Only one den may own ⌥Space: a newly launched copy (e.g. an update in /Applications, or
    /// a fresh dev build) quits the others. Headless runs (no menu bar item) are left alone.
    private func quitOtherCopies() {
        let me = NSRunningApplication.current
        for app in NSRunningApplication.runningApplications(withBundleIdentifier: Bundle.main.bundleIdentifier ?? "")
        where app != me && app.activationPolicy == .accessory {
            app.terminate()
        }
    }

    @objc private func openSettings() {
        // Let the status menu finish tracking and restore focus before asking for it.
        DispatchQueue.main.async { [weak self] in self?.presentSettings() }
    }

    private func presentSettings() {
        providerSettings.browsers = WebBrowser.Catalog()
        if settingsWindow == nil {
            let recorder = HotKeyRecorderModel(hotKey: hotKey)
            let session = panelController.session
            let settings = providerSettings
            let view = SettingsView(recorder: recorder, providers: settings, session: session) {
                if settings.save() {
                    session.enabledShortcuts = settings.enabledShortcuts
                    session.setProviders(settings.providers())
                    session.searchEngine = settings.webSearchEngine()
                }
            }
            // An accessory app's activation request can be declined. A nonactivating panel
            // can take keyboard focus directly, even when another app stays active.
            let window = NSPanel(contentRect: .zero, styleMask: [.titled, .closable, .nonactivatingPanel],
                                 backing: .buffered, defer: false)
            window.hidesOnDeactivate = false
            window.becomesKeyOnlyIfNeeded = false
            window.contentViewController = NSHostingController(rootView: view)
            window.title = "den Settings"
            window.isReleasedWhenClosed = false
            window.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
            window.center()
            settingsWindow = window
        }
        guard let window = settingsWindow else { return }
        if window.isMiniaturized { window.deminiaturize(nil) }
        window.orderFrontRegardless()
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
    }
}

extension AppDelegate: NSMenuDelegate {
    func menuNeedsUpdate(_ menu: NSMenu) {
        openItem.title = "Open den (\(hotKey.combo.displayString))"
        screenItem.title = hotKey.screenShortcutAvailable ? "Open with Screen (\(HotKeyCombo.screen.displayString))" : "Open with Screen"
        autoScreenItem.state = UserDefaults.standard.bool(forKey: ScreenCapture.autoCaptureKey) ? .on : .off
    }
}
