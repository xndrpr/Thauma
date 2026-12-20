import AppKit
import Carbon.HIToolbox
import Observation

/// A key combination in Carbon terms, plus a display label captured at record time.
struct HotKeyCombo: Codable, Equatable {
    var keyCode: UInt32
    var carbonModifiers: UInt32
    var keyLabel: String

    static let `default` = HotKeyCombo(keyCode: UInt32(kVK_Space), carbonModifiers: UInt32(optionKey), keyLabel: "Space")

    static let screen = HotKeyCombo(keyCode: UInt32(kVK_Space), carbonModifiers: UInt32(optionKey | shiftKey), keyLabel: "Space")

    var displayString: String {
        var s = ""
        if carbonModifiers & UInt32(controlKey) != 0 { s += "⌃" }
        if carbonModifiers & UInt32(optionKey) != 0 { s += "⌥" }
        if carbonModifiers & UInt32(shiftKey) != 0 { s += "⇧" }
        if carbonModifiers & UInt32(cmdKey) != 0 { s += "⌘" }
        return s + keyLabel
    }

    init(keyCode: UInt32, carbonModifiers: UInt32, keyLabel: String) {
        self.keyCode = keyCode
        self.carbonModifiers = carbonModifiers
        self.keyLabel = keyLabel
    }

    /// Builds a combo from a keyDown; nil unless it has ⌘, ⌥ or ⌃ (a bare key can't be global).
    init?(event: NSEvent) {
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        var mods: UInt32 = 0
        if flags.contains(.command) { mods |= UInt32(cmdKey) }
        if flags.contains(.option) { mods |= UInt32(optionKey) }
        if flags.contains(.control) { mods |= UInt32(controlKey) }
        guard mods != 0 else { return nil }
        if flags.contains(.shift) { mods |= UInt32(shiftKey) }
        let label: String = switch Int(event.keyCode) {
        case kVK_Space: "Space"
        case kVK_Return: "↩"
        case kVK_Tab: "⇥"
        default: (event.charactersIgnoringModifiers ?? "?").uppercased()
        }
        self.init(keyCode: UInt32(event.keyCode), carbonModifiers: mods, keyLabel: label)
    }
}

/// Registers the launcher and screen shortcuts via Carbon. Event-driven: no polling, no run-loop timers.
@MainActor
@Observable
final class GlobalHotKey {
    private(set) var combo: HotKeyCombo
    @ObservationIgnored var onPress: (() -> Void)?
    @ObservationIgnored var onScreenPress: (() -> Void)?
    @ObservationIgnored private var screenHotKeyRef: EventHotKeyRef?
    private(set) var screenShortcutAvailable = false
    @ObservationIgnored private var hotKeyRef: EventHotKeyRef?
    @ObservationIgnored private var handlerRef: EventHandlerRef?
    private static let defaultsKey = "hotKey"

    init() {
        if let data = UserDefaults.standard.data(forKey: Self.defaultsKey),
           let saved = try? JSONDecoder().decode(HotKeyCombo.self, from: data), saved != .screen {
            combo = saved
        } else {
            combo = .default
        }
        installHandler()
        register()
    }

    /// Returns false if the system refused the combo (e.g. already taken by another app).
    @discardableResult
    func update(_ newCombo: HotKeyCombo) -> Bool {
        let old = combo
        combo = newCombo
        guard register() else {
            combo = old
            register()
            return false
        }
        if let data = try? JSONEncoder().encode(newCombo) {
            UserDefaults.standard.set(data, forKey: Self.defaultsKey)
        }
        return true
    }

    /// Release both shortcuts so recording the screen combo cannot trigger a capture.
    func suspend() {
        if let ref = hotKeyRef { UnregisterEventHotKey(ref); hotKeyRef = nil }
        if let ref = screenHotKeyRef { UnregisterEventHotKey(ref); screenHotKeyRef = nil }
        screenShortcutAvailable = false
    }

    @discardableResult
    func register() -> Bool {
        if screenHotKeyRef == nil {
            let screen = HotKeyCombo.screen
            let id = EventHotKeyID(signature: OSType(0x5448_554D), id: 2)
            screenShortcutAvailable = RegisterEventHotKey(screen.keyCode, screen.carbonModifiers, id,
                                                          GetApplicationEventTarget(), 0, &screenHotKeyRef) == noErr
        }
        if let ref = hotKeyRef { UnregisterEventHotKey(ref); hotKeyRef = nil }
        let id = EventHotKeyID(signature: OSType(0x5448_554D) /* 'THUM' */, id: 1)
        let status = RegisterEventHotKey(combo.keyCode, combo.carbonModifiers, id,
                                         GetApplicationEventTarget(), 0, &hotKeyRef)
        return status == noErr
    }

    private func installHandler() {
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, userData in
            guard let event, let userData else { return OSStatus(eventNotHandledErr) }
            var id = EventHotKeyID()
            guard GetEventParameter(event, OSType(kEventParamDirectObject), OSType(typeEventHotKeyID),
                                    nil, MemoryLayout<EventHotKeyID>.size, nil, &id) == noErr,
                  id.signature == OSType(0x5448_554D) else { return OSStatus(eventNotHandledErr) }
            let hotKey = Unmanaged<GlobalHotKey>.fromOpaque(userData).takeUnretainedValue()
            MainActor.assumeIsolated {
                if id.id == 2 { hotKey.onScreenPress?() }
                else { hotKey.onPress?() }
            }
            return noErr
        }, 1, &spec, Unmanaged.passUnretained(self).toOpaque(), &handlerRef)
    }
}
