// Draws Thauma's app icon and writes Resources/AppIcon.icns.
// Usage: swift scripts/make-icon.swift   (run from the repo root)
//
// A four-point sparkle ("thauma": wonder) on a deep indigo-to-violet squircle with a soft glass
// highlight. Drawn from paths only (SF Symbols may not be used in app icons).
import AppKit

func drawIcon(size: CGFloat) -> NSBitmapImageRep {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size), pixelsHigh: Int(size),
                               bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let ctx = NSGraphicsContext.current!.cgContext
    let s = size / 1024  // design on a 1024 grid

    // macOS icon grid: 824×824 body centered, continuous corners.
    let body = CGRect(x: 100 * s, y: 100 * s, width: 824 * s, height: 824 * s)
    let squircle = NSBezierPath(roundedRect: body, xRadius: 185 * s, yRadius: 185 * s)

    // Drop shadow.
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -12 * s), blur: 28 * s, color: NSColor.black.withAlphaComponent(0.35).cgColor)
    NSColor.black.setFill()
    squircle.fill()
    ctx.restoreGState()

    // Background gradient.
    ctx.saveGState()
    squircle.addClip()
    NSGradient(colors: [NSColor(srgbRed: 0.09, green: 0.07, blue: 0.24, alpha: 1),
                        NSColor(srgbRed: 0.27, green: 0.16, blue: 0.62, alpha: 1),
                        NSColor(srgbRed: 0.55, green: 0.30, blue: 0.86, alpha: 1)],
               atLocations: [0, 0.55, 1], colorSpace: .sRGB)!.draw(in: body, angle: -60)
    // Glow behind the sparkle.
    NSGradient(colors: [NSColor(srgbRed: 0.80, green: 0.70, blue: 1, alpha: 0.55), NSColor(srgbRed: 0.5, green: 0.4, blue: 1, alpha: 0)])!
        .draw(fromCenter: CGPoint(x: 512 * s, y: 500 * s), radius: 0, toCenter: CGPoint(x: 512 * s, y: 500 * s), radius: 360 * s, options: [])
    // Glass highlight across the top.
    let sheen = NSBezierPath(ovalIn: CGRect(x: 40 * s, y: 560 * s, width: 944 * s, height: 560 * s))
    NSGradient(colors: [NSColor.white.withAlphaComponent(0.20), NSColor.white.withAlphaComponent(0)])!.draw(in: sheen, angle: -90)
    ctx.restoreGState()

    // Rim.
    NSColor.white.withAlphaComponent(0.22).setStroke()
    let rim = NSBezierPath(roundedRect: body.insetBy(dx: 2 * s, dy: 2 * s), xRadius: 183 * s, yRadius: 183 * s)
    rim.lineWidth = 4 * s
    rim.stroke()

    // Sparkles.
    func sparkle(center c: CGPoint, radius r: CGFloat, pinch: CGFloat) -> NSBezierPath {
        let p = NSBezierPath()
        let k = r * pinch
        p.move(to: CGPoint(x: c.x, y: c.y + r))
        p.curve(to: CGPoint(x: c.x + r, y: c.y), controlPoint1: CGPoint(x: c.x + k * 0.3, y: c.y + k), controlPoint2: CGPoint(x: c.x + k, y: c.y + k * 0.3))
        p.curve(to: CGPoint(x: c.x, y: c.y - r), controlPoint1: CGPoint(x: c.x + k, y: c.y - k * 0.3), controlPoint2: CGPoint(x: c.x + k * 0.3, y: c.y - k))
        p.curve(to: CGPoint(x: c.x - r, y: c.y), controlPoint1: CGPoint(x: c.x - k * 0.3, y: c.y - k), controlPoint2: CGPoint(x: c.x - k, y: c.y - k * 0.3))
        p.curve(to: CGPoint(x: c.x, y: c.y + r), controlPoint1: CGPoint(x: c.x - k, y: c.y + k * 0.3), controlPoint2: CGPoint(x: c.x - k * 0.3, y: c.y + k))
        p.close()
        return p
    }
    let big = sparkle(center: CGPoint(x: 492 * s, y: 482 * s), radius: 250 * s, pinch: 0.16)
    let small = sparkle(center: CGPoint(x: 714 * s, y: 712 * s), radius: 78 * s, pinch: 0.18)
    for (path, alpha) in [(big, 1.0), (small, 0.9)] {
        ctx.saveGState()
        ctx.setShadow(offset: .zero, blur: 40 * s, color: NSColor(srgbRed: 0.85, green: 0.78, blue: 1, alpha: 0.9).cgColor)
        NSColor.white.withAlphaComponent(alpha).setFill()
        path.fill()
        ctx.restoreGState()
        ctx.saveGState()
        path.addClip()
        NSGradient(colors: [NSColor.white, NSColor(srgbRed: 0.86, green: 0.82, blue: 1, alpha: 1)])!.draw(in: path.bounds, angle: -90)
        ctx.restoreGState()
    }

    NSGraphicsContext.restoreGraphicsState()
    return rep
}

let fm = FileManager.default
let iconset = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("AppIcon.iconset")
try? fm.removeItem(at: iconset)
try! fm.createDirectory(at: iconset, withIntermediateDirectories: true)
for base in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let px = CGFloat(base * scale)
        let name = scale == 1 ? "icon_\(base)x\(base).png" : "icon_\(base)x\(base)@2x.png"
        try! drawIcon(size: px).representation(using: .png, properties: [:])!.write(to: iconset.appendingPathComponent(name))
    }
}
try! drawIcon(size: 1024).representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "docs/images/icon.png"))
let task = Process()
task.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
task.arguments = ["-c", "icns", iconset.path, "-o", "Resources/AppIcon.icns"]
try! task.run()
task.waitUntilExit()
print(task.terminationStatus == 0 ? "wrote Resources/AppIcon.icns and docs/images/icon.png" : "iconutil failed")
