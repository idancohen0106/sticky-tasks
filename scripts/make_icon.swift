// Renders the app icon into an .iconset folder, following Apple's macOS icon grid:
// a continuous-corner "squircle" (824pt inside a 1024pt canvas) with a soft drop shadow.
// The squircle itself is the note: white paper, a macOS-blue header, and a checklist.
// Usage: make_icon <output.iconset> [preview.png]
import AppKit

func color(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> NSColor {
    NSColor(srgbRed: r, green: g, blue: b, alpha: a)
}

/// Superellipse (n = 5) approximates Apple's continuous-corner icon shape.
func squircle(in r: NSRect, n: CGFloat = 5) -> NSBezierPath {
    let path = NSBezierPath()
    let a = r.width / 2, b = r.height / 2, cx = r.midX, cy = r.midY
    let steps = 720
    for i in 0...steps {
        let t = CGFloat(i) / CGFloat(steps) * 2 * .pi
        let c = cos(t), s = sin(t)
        let x = cx + a * (c < 0 ? -1 : 1) * pow(abs(c), 2 / n)
        let y = cy + b * (s < 0 ? -1 : 1) * pow(abs(s), 2 / n)
        i == 0 ? path.move(to: NSPoint(x: x, y: y)) : path.line(to: NSPoint(x: x, y: y))
    }
    path.close()
    return path
}

func render(_ px: Int) -> NSBitmapImageRep {
    let S = CGFloat(px)
    let u = S / 1024  // one unit on Apple's 1024 grid
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    let ctx = NSGraphicsContext(bitmapImageRep: rep)!
    ctx.imageInterpolation = .high
    NSGraphicsContext.current = ctx

    // MARK: Body: the whole squircle is the note (white paper, macOS blue header)
    let bodyRect = NSRect(x: 100 * u, y: 100 * u + 10 * u, width: 824 * u, height: 824 * u)
    let body = squircle(in: bodyRect)

    NSGraphicsContext.saveGraphicsState()
    let drop = NSShadow()
    drop.shadowColor = color(0, 0, 0, 0.30)
    drop.shadowBlurRadius = 28 * u
    drop.shadowOffset = NSSize(width: 0, height: -12 * u)
    drop.set()
    NSColor.white.setFill()
    body.fill()
    NSGraphicsContext.restoreGraphicsState()

    NSGraphicsContext.saveGraphicsState()
    body.addClip()

    // Paper: white fading to a cool light gray.
    NSGradient(colors: [color(1, 1, 1), color(0.955, 0.962, 0.975)])!.draw(in: body, angle: -90)

    // Header band in macOS system blue.
    let bandH: CGFloat = 230 * u
    let band = NSRect(x: bodyRect.minX, y: bodyRect.maxY - bandH, width: bodyRect.width, height: bandH)
    NSGradient(colors: [color(0.25, 0.63, 1.0), color(0.0, 0.48, 1.0), color(0.0, 0.40, 0.90)],
               atLocations: [0, 0.6, 1], colorSpace: .sRGB)!.draw(in: band, angle: -90)
    // Gloss on the header.
    NSGradient(colors: [color(1, 1, 1, 0.28), color(1, 1, 1, 0)])!
        .draw(in: NSRect(x: band.minX, y: band.midY, width: band.width, height: band.height / 2), angle: -90)
    // Soft shadow the header casts on the paper.
    NSGradient(colors: [color(0.0, 0.20, 0.50, 0.18), color(0.0, 0.20, 0.50, 0)])!
        .draw(in: NSRect(x: band.minX, y: band.minY - 26 * u, width: band.width, height: 26 * u), angle: -90)

    // Binding dots along the header edge, like a notepad.
    for i in 0..<5 {
        let x = bodyRect.midX + (CGFloat(i) - 2) * 120 * u
        let hole = NSRect(x: x - 15 * u, y: band.minY + 46 * u, width: 30 * u, height: 30 * u)
        color(0.0, 0.30, 0.72, 0.45).setFill()
        NSBezierPath(ovalIn: hole).fill()
        color(1, 1, 1, 0.35).setFill()
        NSBezierPath(ovalIn: hole.offsetBy(dx: 0, dy: -3 * u).insetBy(dx: 6 * u, dy: 6 * u)).fill()
    }

    // Checklist rows.
    let accentTop = color(0.20, 0.60, 1.0), accentBottom = color(0.0, 0.42, 0.95)
    let rowsTop = band.minY - 120 * u
    for row in 0..<3 {
        let cy = rowsTop - CGFloat(row) * 150 * u
        let d: CGFloat = 96 * u
        let circle = NSRect(x: bodyRect.minX + 150 * u, y: cy - d / 2, width: d, height: d)
        let circlePath = NSBezierPath(ovalIn: circle)
        let checked = row < 2

        if checked {
            NSGraphicsContext.saveGraphicsState()
            let glow = NSShadow()
            glow.shadowColor = color(0.0, 0.40, 0.95, 0.30)
            glow.shadowBlurRadius = 12 * u
            glow.shadowOffset = NSSize(width: 0, height: -4 * u)
            glow.set()
            accentBottom.setFill()
            circlePath.fill()
            NSGraphicsContext.restoreGraphicsState()
            NSGradient(colors: [accentTop, accentBottom])!.draw(in: circlePath, angle: -90)
            let check = NSBezierPath()
            check.move(to: NSPoint(x: circle.minX + d * 0.27, y: circle.minY + d * 0.52))
            check.line(to: NSPoint(x: circle.minX + d * 0.44, y: circle.minY + d * 0.34))
            check.line(to: NSPoint(x: circle.minX + d * 0.74, y: circle.minY + d * 0.68))
            check.lineWidth = 11 * u
            check.lineCapStyle = .round
            check.lineJoinStyle = .round
            NSColor.white.setStroke()
            check.stroke()
        } else {
            let ring = NSBezierPath(ovalIn: circle.insetBy(dx: 4 * u, dy: 4 * u))
            ring.lineWidth = 8 * u
            color(0.74, 0.77, 0.83).setStroke()
            ring.stroke()
        }

        let lineX = circle.maxX + 44 * u
        let lengths: [CGFloat] = [370, 300, 250]
        let bar = NSRect(x: lineX, y: cy - 16 * u, width: lengths[row] * u, height: 32 * u)
        (checked ? color(0.83, 0.86, 0.90) : color(0.55, 0.60, 0.68)).setFill()
        NSBezierPath(roundedRect: bar, xRadius: 16 * u, yRadius: 16 * u).fill()
    }

    // Fine rim light around the whole note.
    let rim = squircle(in: bodyRect.insetBy(dx: 1.5 * u, dy: 1.5 * u))
    rim.lineWidth = 3 * u
    color(0, 0, 0, 0.06).setStroke()
    rim.stroke()
    NSGraphicsContext.restoreGraphicsState()

    NSGraphicsContext.restoreGraphicsState()
    return rep
}

let out = CommandLine.arguments[1]
try? FileManager.default.createDirectory(atPath: out, withIntermediateDirectories: true)
for base in [16, 32, 128, 256, 512] {
    try! render(base).representation(using: .png, properties: [:])!
        .write(to: URL(fileURLWithPath: "\(out)/icon_\(base)x\(base).png"))
    try! render(base * 2).representation(using: .png, properties: [:])!
        .write(to: URL(fileURLWithPath: "\(out)/icon_\(base)x\(base)@2x.png"))
}
if CommandLine.arguments.count > 2 {
    try! render(1024).representation(using: .png, properties: [:])!
        .write(to: URL(fileURLWithPath: CommandLine.arguments[2]))
}
