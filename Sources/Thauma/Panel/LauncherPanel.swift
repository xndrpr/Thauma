import AppKit

/// Borderless, non-activating floating panel. It becomes key (so the text field gets keystrokes)
/// without activating Thauma, so the app underneath stays frontmost.
final class LauncherPanel: NSPanel {
    init(contentRect: NSRect) {
        super.init(
            contentRect: contentRect,
            styleMask: [.borderless, .nonactivatingPanel, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        isFloatingPanel = true
        level = .floating
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false            // Liquid Glass draws its own depth; a window shadow of a clear canvas looks wrong.
        hidesOnDeactivate = false
        animationBehavior = .none    // All motion is SwiftUI springs.
        isReleasedWhenClosed = false
        becomesKeyOnlyIfNeeded = false
    }

    /// Handles key presses at the window level, before the text field sees them. Returning true
    /// consumes the event. This runs whether or not Thauma is the active app; menu shortcuts and
    /// local event monitors are unreliable for a non-activating panel of an inactive app.
    var keyHandler: ((NSEvent) -> Bool)?

    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown, keyHandler?(event) == true { return }
        super.sendEvent(event)
    }

    /// Called when no responder handled a key event: this is where the system beep comes from.
    var onUnhandled: ((Selector) -> Void)?
    override func noResponder(for eventSelector: Selector) {
        onUnhandled?(eventSelector)
        super.noResponder(for: eventSelector)
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}
