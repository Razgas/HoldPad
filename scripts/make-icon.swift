// Draws the app icon (same style as Ord's and Dictate's) and writes build/HoldPad.iconset + docs/logo.png.
// Run: swift scripts/make-icon.swift && iconutil -c icns build/HoldPad.iconset -o Resources/HoldPad.icns
import AppKit

func draw(_ px: Int) -> Data {
    let s = CGFloat(px)
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8, samplesPerPixel: 4,
                               hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    // macOS icon grid: the shape fills ~80% of the canvas, centred.
    let inset = s * 0.1
    let rect = NSRect(x: inset, y: inset, width: s - 2 * inset, height: s - 2 * inset)
    let shape = NSBezierPath(roundedRect: rect, xRadius: rect.width * 0.225, yRadius: rect.width * 0.225)

    NSGraphicsContext.current?.saveGraphicsState()
    let shadow = NSShadow()
    shadow.shadowColor = NSColor(white: 0, alpha: 0.28)
    shadow.shadowOffset = NSSize(width: 0, height: -s * 0.01)
    shadow.shadowBlurRadius = s * 0.025
    shadow.set()
    NSColor.white.setFill(); shape.fill()
    NSGraphicsContext.current?.restoreGraphicsState()

    NSGradient(colors: [NSColor(srgbRed: 0.70, green: 0.50, blue: 1.00, alpha: 1),
                        NSColor(srgbRed: 0.38, green: 0.15, blue: 0.82, alpha: 1)])!.draw(in: shape, angle: -90)
    // a soft highlight on the top half
    NSGraphicsContext.current?.saveGraphicsState()
    shape.addClip()
    NSGradient(colors: [NSColor(white: 1, alpha: 0.18), NSColor(white: 1, alpha: 0)])!
        .draw(in: NSRect(x: rect.minX, y: rect.midY, width: rect.width, height: rect.height / 2), angle: -90)
    NSGraphicsContext.current?.restoreGraphicsState()

    // The mark: a trackpad with a slider down each side and a fingertip drawing a circle, all white.
    let mid = s * 0.5
    let padW = s * 0.56, padH = s * 0.42, line = s * 0.042
    let pad = NSBezierPath(roundedRect: NSRect(x: mid - padW / 2, y: mid - padH / 2, width: padW, height: padH), xRadius: s * 0.085, yRadius: s * 0.085)
    pad.lineWidth = line
    NSColor.white.setStroke(); pad.stroke()
    NSColor.white.setFill()
    let barW = s * 0.05, barH = s * 0.25
    for x in [mid - padW / 2 + s * 0.095, mid + padW / 2 - s * 0.095] {
        NSBezierPath(roundedRect: NSRect(x: x - barW / 2, y: mid - barH / 2, width: barW, height: barH), xRadius: barW / 2, yRadius: barW / 2).fill()
    }
    let r = s * 0.088, end = CGFloat(35)
    let trail = NSBezierPath()
    trail.appendArc(withCenter: NSPoint(x: mid, y: mid), radius: r, startAngle: 110, endAngle: end, clockwise: false)
    trail.lineWidth = s * 0.036; trail.lineCapStyle = .round
    trail.stroke()
    let dot = s * 0.092, a = end * .pi / 180
    NSBezierPath(ovalIn: NSRect(x: mid + r * cos(a) - dot / 2, y: mid + r * sin(a) - dot / 2, width: dot, height: dot)).fill()
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

let dir = URL(fileURLWithPath: "build/HoldPad.iconset")
try? FileManager.default.removeItem(at: dir)
try! FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
for pt in [16, 32, 128, 256, 512] {
    for sc in [1, 2] {
        let name = sc == 1 ? "icon_\(pt)x\(pt).png" : "icon_\(pt)x\(pt)@2x.png"
        try! draw(pt * sc).write(to: dir.appendingPathComponent(name))
    }
}
try! draw(256).write(to: URL(fileURLWithPath: "docs/logo.png"))
