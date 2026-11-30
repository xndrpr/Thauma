import AppKit
import QuartzCore
import ThaumaCore
import ThaumaUI

/// Opt-in instrumentation, enabled only with THAUMA_PERF=1. When disabled it installs nothing
/// (no display links, no observers, no session hooks), so idle cost is zero.
@MainActor
final class PerfProbe: NSObject {
    static let shared = PerfProbe()
    let enabled = ProcessInfo.processInfo.environment["THAUMA_PERF"] == "1"

    private weak var view: NSView?

    // Show latency
    private var showLink: CADisplayLink?
    private var showT0: CFTimeInterval = 0

    // Streaming
    private var requestT0: CFTimeInterval = 0
    private var firstTokenT: CFTimeInterval = 0
    private var firstFramePending = false
    private var streamLink: CADisplayLink?
    private var lastTick: CFTimeInterval = 0
    private var frames = 0
    private var dropped = 0
    private var hitches = 0
    private var maxGap: CFTimeInterval = 0

    // Main run-loop busy time per iteration (afterWaiting → beforeWaiting).
    private var runLoopObserver: CFRunLoopObserver?
    private var iterStart: CFTimeInterval = 0
    private var busyIterations = 0
    private var slowIterations = 0      // > 8.33 ms: can't make a 120 Hz frame
    private var busyTotal: CFTimeInterval = 0
    private var busyMax: CFTimeInterval = 0

    private func log(_ s: String) {
        print("[perf] " + s)
        fflush(stdout)
    }

    // MARK: Show latency

    /// Logs time from hotkey handling to the first display-link tick after orderFront, i.e. the
    /// first frame the compositor can show the panel in.
    func measureFirstFrame(in view: NSView, since t0: CFTimeInterval) {
        guard enabled else { return }
        showT0 = t0
        showLink?.invalidate()
        let l = view.displayLink(target: self, selector: #selector(showTick(_:)))
        l.add(to: .main, forMode: .common)
        showLink = l
    }

    @objc private func showTick(_ l: CADisplayLink) {
        log(String(format: "show: handler→frame on glass %.2f ms", (l.targetTimestamp - showT0) * 1000))
        l.invalidate()
        showLink = nil
    }

    // MARK: Streaming

    func attach(to session: ChatSession, view: NSView) {
        guard enabled else { return }
        self.view = view
        session.onRequestStart = { [weak self] in self?.requestStarted() }
        session.onFirstToken = { [weak self] in self?.firstToken() }
        session.onFinish = { [weak self] turn in self?.finished(turn) }
    }

    private func requestStarted() {
        requestT0 = CACurrentMediaTime()
        frames = 0; dropped = 0; hitches = 0; maxGap = 0; lastTick = 0
        firstFramePending = false
        guard let view else { return }
        streamLink?.invalidate()
        let l = view.displayLink(target: self, selector: #selector(streamTick(_:)))
        l.preferredFrameRateRange = CAFrameRateRange(minimum: 120, maximum: 120, preferred: 120)
        l.add(to: .main, forMode: .common)
        streamLink = l
        startRunLoopObserver()
    }

    private func startRunLoopObserver() {
        busyIterations = 0; slowIterations = 0; busyTotal = 0; busyMax = 0; iterStart = 0
        if let o = runLoopObserver { CFRunLoopRemoveObserver(CFRunLoopGetMain(), o, .commonModes) }
        let o = CFRunLoopObserverCreateWithHandler(nil, CFRunLoopActivity([.afterWaiting, .beforeWaiting]).rawValue, true, 0) { [weak self] _, activity in
            MainActor.assumeIsolated {
                guard let self else { return }
                let now = CACurrentMediaTime()
                if activity == .afterWaiting {
                    self.iterStart = now
                } else if self.iterStart > 0 {
                    let busy = now - self.iterStart
                    self.busyIterations += 1
                    self.busyTotal += busy
                    self.busyMax = max(self.busyMax, busy)
                    if busy > 1.0 / 120 { self.slowIterations += 1 }
                    self.iterStart = 0
                }
            }
        }
        CFRunLoopAddObserver(CFRunLoopGetMain(), o, .commonModes)
        runLoopObserver = o
    }

    private func firstToken() {
        firstTokenT = CACurrentMediaTime()
        firstFramePending = true
        log(String(format: "stream: request→first answer token %.0f ms (model/network)", (firstTokenT - requestT0) * 1000))
    }

    /// Main-thread hitch detector: the display link is serviced on the main run loop, so any
    /// tick that arrives more than 1.5 frames late means the main thread (SwiftUI layout of
    /// streamed text) missed a frame.
    @objc private func streamTick(_ l: CADisplayLink) {
        let now = l.timestamp
        let frame = l.targetTimestamp - l.timestamp
        if firstFramePending {
            firstFramePending = false
            log(String(format: "stream: first token→frame on glass %.2f ms", (l.targetTimestamp - firstTokenT) * 1000))
        }
        if lastTick > 0, frame > 0 {
            let gap = now - lastTick
            maxGap = max(maxGap, gap)
            if gap > frame * 1.5 {
                hitches += 1
                dropped += Int((gap / frame).rounded()) - 1
            }
        }
        lastTick = now
        frames += 1
    }

    private func finished(_ turn: Turn) {
        streamLink?.invalidate()
        streamLink = nil
        if let o = runLoopObserver { CFRunLoopRemoveObserver(CFRunLoopGetMain(), o, .commonModes); runLoopObserver = nil }
        let seconds = CACurrentMediaTime() - requestT0
        let hz = seconds > 0 ? Double(frames) / seconds : 0
        log(String(format: "stream: %@ in %.1fs · %d chars · %d blocks · %@ tok/s",
                   "\(turn.state)", seconds, turn.answer.text.count, turn.answer.blocks.count,
                   turn.usage?.tokensPerSecond.map { String(format: "%.0f", $0) } ?? "?"))
        log(String(format: "stream: display ticks %d (%.0f Hz) · hitches %d · dropped frames %d · worst gap %.1f ms",
                   frames, hz, hitches, dropped, maxGap * 1000))
        log(String(format: "main thread: %d iterations · busy %.1f%% · avg %.2f ms · max %.1f ms · >8.3 ms: %d",
                   busyIterations, seconds > 0 ? busyTotal / seconds * 100 : 0,
                   busyIterations > 0 ? busyTotal / Double(busyIterations) * 1000 : 0, busyMax * 1000, slowIterations))
    }

    // MARK: Remote control (perf runs only)

    func installRemoteControl(toggle: @escaping @MainActor () -> Void, ask: @escaping @MainActor (String) -> Void,
                              action: @escaping @MainActor (String) -> Void = { _ in }) {
        guard enabled else { return }
        let center = DistributedNotificationCenter.default()
        center.addObserver(forName: .init("app.thauma.perf.action"), object: nil, queue: .main) { note in
            let name = note.object as? String ?? ""
            MainActor.assumeIsolated { action(name) }
        }
        center.addObserver(forName: .init("app.thauma.perf.toggle"), object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { toggle() }
        }
        center.addObserver(forName: .init("app.thauma.perf.ask"), object: nil, queue: .main) { note in
            let prompt = note.object as? String ?? "Hello"
            MainActor.assumeIsolated { ask(prompt) }
        }
    }
}
