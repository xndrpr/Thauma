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

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}
