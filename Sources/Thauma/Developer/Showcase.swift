import AppKit
import SwiftUI

/// Developer tool for README screenshots (THAUMA_PERF=1 THAUMA_SHOWCASE=1): puts a drawn wallpaper
/// behind the panel so screenshots show Liquid Glass over a known, neutral backdrop instead of
/// whatever is on the user's screen.
@MainActor
enum Showcase {
    static let enabled = ProcessInfo.processInfo.environment["THAUMA_SHOWCASE"] == "1"
    private static var backdrop: NSWindow?

    static func showBackdrop() {
        guard enabled, backdrop == nil, let screen = NSScreen.main else { return }
        // A non-activating panel, so the backdrop never makes Thauma the active app.
        let window = NSPanel(contentRect: screen.frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        window.level = NSWindow.Level(rawValue: NSWindow.Level.floating.rawValue - 1)  // just below the panel
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        window.ignoresMouseEvents = true
        window.contentView = NSHostingView(rootView: Wallpaper())
        window.setFrame(screen.frame, display: true)
        window.orderFrontRegardless()
        backdrop = window
    }

    static func hideBackdrop() {
        backdrop?.orderOut(nil)
        backdrop = nil
    }
}

private struct Wallpaper: View {
    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(red: 0.07, green: 0.09, blue: 0.22), Color(red: 0.22, green: 0.16, blue: 0.45),
                                    Color(red: 0.55, green: 0.30, blue: 0.62)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
            GeometryReader { g in
                let w = g.size.width, h = g.size.height
                Circle().fill(Color(red: 1.0, green: 0.55, blue: 0.35)).frame(width: w * 0.42).position(x: w * 0.78, y: h * 0.30).blur(radius: 120)
                Circle().fill(Color(red: 0.25, green: 0.75, blue: 0.95)).frame(width: w * 0.38).position(x: w * 0.18, y: h * 0.62).blur(radius: 120)
                Circle().fill(Color(red: 0.95, green: 0.35, blue: 0.65)).frame(width: w * 0.30).position(x: w * 0.55, y: h * 0.85).blur(radius: 110)
                Circle().fill(Color(red: 0.55, green: 0.45, blue: 1.0)).frame(width: w * 0.28).position(x: w * 0.40, y: h * 0.18).blur(radius: 100)
            }
        }
        .ignoresSafeArea()
    }
}
