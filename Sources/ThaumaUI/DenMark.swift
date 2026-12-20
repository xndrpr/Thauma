import AppKit

public enum DenMark {
    public static func template(size: CGFloat) -> NSImage {
        let image = NSImage(size: CGSize(width: size, height: size), flipped: false) { rect in
            draw(in: rect, color: .black, compact: true)
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "den"
        return image
    }

    public static func draw(in rect: CGRect, color: NSColor, compact: Bool) {
        let ctx = NSGraphicsContext.current!.cgContext
        ctx.saveGState()
        defer { ctx.restoreGState() }
        // Top-down coordinates. Punch the face out of an isolated layer for template tinting.
        let scale = min(rect.width, rect.height) / 540
        ctx.translateBy(x: rect.midX - 208 * scale, y: rect.midY + 270 * scale)
        ctx.scaleBy(x: scale, y: -scale)
        ctx.setFillColor(color.cgColor)
        ctx.beginTransparencyLayer(auxiliaryInfo: nil)
        ctx.fillEllipse(in: CGRect(x: 0, y: 144, width: 416, height: 396))
        ctx.move(to: CGPoint(x: 330, y: 345))
        ctx.addLine(to: CGPoint(x: 330, y: 96))
        ctx.addCurve(to: CGPoint(x: 410, y: 1), control1: CGPoint(x: 330, y: 41), control2: CGPoint(x: 372, y: -4))
        ctx.addCurve(to: CGPoint(x: 435, y: 72), control1: CGPoint(x: 460, y: 6), control2: CGPoint(x: 470, y: 54))
        ctx.addQuadCurve(to: CGPoint(x: 416, y: 110), control: CGPoint(x: 416, y: 82))
        ctx.addLine(to: CGPoint(x: 416, y: 345))
        ctx.fillPath()

        ctx.setBlendMode(.clear)
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)
        ctx.setLineWidth(compact ? 32 : 9)
        ctx.move(to: CGPoint(x: 56, y: 311))
        ctx.addQuadCurve(to: CGPoint(x: 129, y: 284), control: CGPoint(x: 55, y: 232))
        ctx.addQuadCurve(to: CGPoint(x: 229, y: 279), control: CGPoint(x: 180, y: 277))
        ctx.addQuadCurve(to: CGPoint(x: 302, y: 296), control: CGPoint(x: 296, y: 218))
        for x: CGFloat in [98, 220] {
            ctx.move(to: CGPoint(x: x, y: 366))
            ctx.addQuadCurve(to: CGPoint(x: x + 55, y: 363), control: CGPoint(x: x + 28, y: 392))
        }
        ctx.move(to: CGPoint(x: 112, y: 526))
        ctx.addQuadCurve(to: CGPoint(x: 380, y: 417), control: CGPoint(x: 210, y: 374))
        ctx.strokePath()
        ctx.endTransparencyLayer()
    }
}
