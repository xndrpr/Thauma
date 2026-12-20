import AppKit
import Observation
import SwiftUI
import ThaumaCore
import ThaumaUI

// MARK: Settings window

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
                if combo == .screen {
                    self.error = "\(combo.displayString) is reserved for Open with Screen."
                } else if !self.hotKey.update(combo) {
                    self.error = "\(combo.displayString) is in use by another app."
                }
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
                LabeledContent("Show den") {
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
                let browsers = providers.browsers
                Picker("Default browser", selection: $providers.browserID) {
                    Text(browsers.system.map { "System default · " + $0.name } ?? "System default").tag("")
                    if !providers.browserID.isEmpty && !browsers.installed.contains(where: { $0.id == providers.browserID }) {
                        Text("Unavailable · " + providers.browserID).tag(providers.browserID)
                    }
                    ForEach(browsers.installed) { Text($0.name).tag($0.id) }
                }
            } header: {
                Text("Links")
            }
            Section {
                if CodexProvider.executable == nil {
                    Text("Install Codex CLI, then run codex login and sign in with ChatGPT.")
                } else {
                    HStack {
                        if let signedIn = providers.codexSignedIn {
                            if signedIn {
                                Label("Signed in with ChatGPT", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                            } else {
                                Text("Run codex login and sign in with ChatGPT.")
                            }
                        } else {
                            Text("Checking Codex sign-in…").foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button("Refresh") { Task { await checkCodex(); await session.refreshModels() } }
                    }
                    .task { await checkCodex() }
                    Toggle("Fast mode", isOn: $providers.codexFast)
                }
            } header: {
                Text("Codex · ChatGPT subscription")
            } footer: {
                Text("Choose a Codex model with ⌘K. Chat history and attachments go to OpenAI. Fast mode may use more of your plan.")
            }

            shortcutSettings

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

        }
        .formStyle(.grouped)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            HStack {
                if let error = providers.saveError {
                    Text(error).foregroundStyle(.red).font(.callout)
                }
                Spacer()
                Button("Save") { apply() }
                    .keyboardShortcut(.defaultAction)
            }
            .padding()
            .background(.bar)
        }
        .frame(width: 540, height: min(660, (NSScreen.main?.visibleFrame.height ?? 800) - 100))
    }

    private var shortcutSettings: some View {
        Section {
            ForEach(providers.enabledShortcuts) { shortcut in
                LabeledContent(shortcut.name) {
                    Button("Remove") { providers.enabledShortcuts.removeAll { $0.id == shortcut.id } }
                }
            }
            HStack {
                if let shortcuts = providers.shortcutCatalog {
                    let options = shortcuts.filter { item in
                        !providers.enabledShortcuts.contains { $0.id == item.id }
                    }
                    Menu("Add shortcut…") {
                        ForEach(options) { shortcut in
                            Button(shortcut.name) { providers.enabledShortcuts.append(shortcut) }
                        }
                    }.disabled(options.isEmpty)
                }
                Button(providers.shortcutCatalog == nil ? "Choose shortcuts…" : "Refresh") {
                    Task {
                        providers.shortcutError = nil
                        do {
                            let items = try await ShortcutTool.available()
                            providers.shortcutCatalog = items
                            if items.isEmpty { providers.shortcutError = "Create a shortcut in Shortcuts first." }
                        } catch { providers.shortcutError = error.localizedDescription }
                    }
                }
            }
            if let error = providers.shortcutError { Text(error).foregroundStyle(.secondary) }
        } header: {
            Text("Chat tools")
        } footer: {
            Text("Saved shortcut names go to the chat model. Each run needs your approval. Choose shortcuts you trust that work without input.")
        }
    }

    private func checkCodex() async {
        providers.codexSignedIn = nil
        providers.codexSignedIn = await CodexProvider.signedIn()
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
