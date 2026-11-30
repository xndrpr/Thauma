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
    private let providerSettings = ProviderSettings()

    func applicationDidFinishLaunching(_ notification: Notification) {
        var providers = providerSettings.providers()
        if PerfProbe.shared.enabled, let path = ProcessInfo.processInfo.environment["THAUMA_PERF_REPLAY"] {
            providers = [ReplayProvider(url: URL(fileURLWithPath: path))]
        }
        panelController = PanelController(providers: providers)
        panelController.session.searchEngine = providerSettings.webSearchEngine()
        hotKey = GlobalHotKey()
        hotKey.onPress = { [weak self] in self?.panelController.toggle() }
        PerfProbe.shared.installRemoteControl(
            toggle: { [weak self] in self?.panelController.toggle() },
            ask: { [weak self] prompt in self?.panelController.ask(prompt) },
            action: { [weak self] name in
                guard let model = self?.panelController.model else { return }
                switch name {
                case "switcher": model.toggleSwitcher()
                case "down": model.moveSwitcherSelection(by: 1)
                case "thinking": model.toggleThinking()
                case "pin": if !model.isPinned { model.togglePin() }
                default: break
                }
            }
        )
        setUpStatusItem()
    }

    private func setUpStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.button?.image = NSImage(systemSymbolName: "sparkle", accessibilityDescription: "Thauma")

        let menu = NSMenu()
        menu.delegate = self
        openItem = menu.addItem(withTitle: "Open Thauma", action: #selector(openLauncher), keyEquivalent: "")
        openItem.target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: "Settings…", action: #selector(openSettings), keyEquivalent: ",").target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit Thauma", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        statusItem.menu = menu
    }

    @objc private func openLauncher() { panelController.show() }

    @objc private func openSettings() {
        if settingsWindow == nil {
            let recorder = HotKeyRecorderModel(hotKey: hotKey)
            let session = panelController.session
            let settings = providerSettings
            let view = SettingsView(recorder: recorder, providers: settings, session: session) {
                if settings.save() {
                    session.setProviders(settings.providers())
                    session.searchEngine = settings.webSearchEngine()
                }
            }
            let window = NSWindow(contentViewController: NSHostingController(rootView: view))
            window.title = "Thauma Settings"
            window.styleMask = [.titled, .closable]
            window.isReleasedWhenClosed = false
            window.center()
            settingsWindow = window
        }
        NSApp.activate()
        settingsWindow?.makeKeyAndOrderFront(nil)
    }
}

extension AppDelegate: NSMenuDelegate {
    func menuNeedsUpdate(_ menu: NSMenu) {
        openItem.title = "Open Thauma (\(hotKey.combo.displayString))"
    }
}

// MARK: Settings (hotkey + providers; the rest arrives in Phase 5)

@MainActor
@Observable
final class HotKeyRecorderModel {
    let hotKey: GlobalHotKey
    var isRecording = false
    var error: String?
    @ObservationIgnored private var monitor: Any?

    init(hotKey: GlobalHotKey) { self.hotKey = hotKey }

    func toggleRecording() { isRecording ? stop() : start() }

    private func start() {
        error = nil
        isRecording = true
        hotKey.suspend()
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
                guard let self else { return event }
                if event.keyCode == 53 { self.stop(); return nil }  // esc cancels
                guard let combo = HotKeyCombo(event: event) else {
                    self.error = "Include ⌘, ⌥ or ⌃."
                    return nil
                }
                if !self.hotKey.update(combo) { self.error = "\(combo.displayString) is in use by another app." }
                self.stop()
                return nil
        }
    }

    private func stop() {
        if let m = monitor { NSEvent.removeMonitor(m); monitor = nil }
        isRecording = false
        hotKey.register()
    }
}

struct SettingsView: View {
    @Bindable var recorder: HotKeyRecorderModel
    @Bindable var providers: ProviderSettings
    let session: ChatSession
    let apply: () -> Void

    var body: some View {
        Form {
            Section("Shortcut") {
                LabeledContent("Show Thauma") {
                    Button(recorder.isRecording ? "Type shortcut…" : recorder.hotKey.combo.displayString) {
                        recorder.toggleRecording()
                    }
                    .monospaced()
                }
                if let error = recorder.error {
                    Text(error).foregroundStyle(.red).font(.callout)
                }
            }

            Section {
                TextField("Server", text: $providers.ollamaURL)
                status(for: "ollama", label: "Ollama")
            } header: {
                Text("Ollama")
            }

            Section {
                if providers.hasAnthropicKey {
                    LabeledContent("API key") {
                        HStack {
                            Text("Saved in Keychain").foregroundStyle(.secondary)
                            Button("Remove", role: .destructive) {
                                providers.removeAnthropicKey()
                                apply()
                            }
                        }
                    }
                } else {
                    SecureField("API key", text: $providers.anthropicKeyDraft, prompt: Text("sk-ant-…"))
                }
                status(for: "anthropic", label: "Anthropic")
            } header: {
                Text("Anthropic")
            }

            Section {
                ForEach($providers.endpoints) { $endpoint in
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            TextField("Name", text: $endpoint.name).fontWeight(.medium)
                            Button(role: .destructive) {
                                providers.removeEndpoint(endpoint)
                                apply()
                            } label: { Image(systemName: "minus.circle") }
                            .buttonStyle(.borderless)
                            .help("Remove endpoint")
                        }
                        TextField("Base URL", text: $endpoint.baseURL, prompt: Text("https://…/v1"))
                        SecureField("API key", text: Binding(
                            get: { providers.keyDraft(for: endpoint.id) },
                            set: { providers.setKeyDraft($0, for: endpoint.id) }
                        ), prompt: Text(providers.hasKey(endpoint.id) ? "Saved in Keychain" : "Optional for local servers"))
                        status(for: "openai:\(endpoint.id.uuidString)", label: endpoint.name)
                    }
                    .padding(.vertical, 4)
                }
                Menu("Add Endpoint") {
                    ForEach(OpenAIEndpoint.presets) { preset in
                        Button(preset.name) { providers.addEndpoint(preset) }
                    }
                    Divider()
                    Button("Custom") { providers.addEndpoint(OpenAIEndpoint(name: "Custom", baseURL: "")) }
                }
            } header: {
                Text("OpenAI-compatible")
            }

            Section {
                Picker("Engine", selection: $providers.searchEngine) {
                    Text("Brave Search").tag("brave")
                    Text("SearXNG (self-hosted)").tag("searxng")
                    Text("DuckDuckGo").tag("duckduckgo")
                }
                if providers.searchEngine == "brave" {
                    if providers.hasBraveKey {
                        LabeledContent("API key") {
                            HStack {
                                Text("Saved in Keychain").foregroundStyle(.secondary)
                                Button("Remove", role: .destructive) {
                                    providers.removeBraveKey()
                                    apply()
                                }
                            }
                        }
                    } else {
                        SecureField("API key", text: $providers.braveKeyDraft, prompt: Text("From api-dashboard.search.brave.com"))
                        Text("Get a key at [api-dashboard.search.brave.com](https://api-dashboard.search.brave.com), paste it here, and click Save.")
                            .font(.callout).foregroundStyle(.secondary)
                    }
                } else if providers.searchEngine == "searxng" {
                    TextField("SearXNG URL", text: $providers.searxngURL, prompt: Text("http://127.0.0.1:8888"))
                    Text("The instance must allow JSON output (`json` in `search.formats`).")
                        .font(.callout).foregroundStyle(.secondary)
                } else {
                    Text("No key needed, but DuckDuckGo often blocks automated searches.")
                        .font(.callout).foregroundStyle(.secondary)
                }
            } header: {
                Text("Web Search")
            }

            Section {
                HStack {
                    if let error = providers.saveError {
                        Text(error).foregroundStyle(.red).font(.callout)
                    }
                    Spacer()
                    Button("Save") { apply() }
                        .keyboardShortcut(.defaultAction)
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 520)
        .fixedSize(horizontal: false, vertical: true)
    }

    /// "12 models" or the provider's last error, from the most recent model refresh.
    @ViewBuilder
    private func status(for providerID: String, label: String) -> some View {
        let count = session.availableModels.filter { $0.providerID == providerID }.count
        if let error = session.providerErrors[providerID] {
            Label(error, systemImage: "exclamationmark.triangle")
                .font(.callout).foregroundStyle(.secondary)
        } else if count > 0 {
            Label("\(count) model\(count == 1 ? "" : "s") available", systemImage: "checkmark.circle")
                .font(.callout).foregroundStyle(.secondary)
        }
    }
}
