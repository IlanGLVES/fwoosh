// Draws the background of the DMG window: swift dmg-background.swift <output folder>
import AppKit

let out = URL(fileURLWithPath: CommandLine.arguments[1])
let size = NSSize(width: 680, height: 460)
func color(_ hex: Int) -> NSColor {
    NSColor(srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: 1)
}
let ink = color(0x15171A), canvas = color(0xF1F3EF), coral = color(0xFF9B7A), blue = color(0x93B8FF)

/// Same wide, heavy SF as the app's titles.
func display(_ points: CGFloat) -> NSFont {
    let base = NSFont.systemFont(ofSize: points, weight: .bold)
    let traits: [NSFontDescriptor.TraitKey: Any] = [.width: 0.3, .weight: NSFont.Weight.bold.rawValue]
    return NSFont(descriptor: base.fontDescriptor.addingAttributes([.traits: traits]), size: points) ?? base
}

// Coordinates start at the top left, as in Finder.
func draw() {
    canvas.setFill(); NSRect(origin: .zero, size: size).fill()
    func text(_ s: String, _ font: NSFont, _ color: NSColor, x: CGFloat, y: CGFloat) {
        (s as NSString).draw(at: NSPoint(x: x, y: y), withAttributes: [.font: font, .foregroundColor: color])
    }
    func tile(_ r: NSRect, _ c: NSColor, _ radius: CGFloat = 26) { c.setFill(); NSBezierPath(roundedRect: r, xRadius: radius, yRadius: radius).fill() }

    text("Drag Fwoosh to Applications", display(27), ink, x: 28, y: 24)
    text("Glisse Fwoosh dans le dossier Applications", .systemFont(ofSize: 14), ink.withAlphaComponent(0.68), x: 29, y: 61)

    let left = NSRect(x: 24, y: 98, width: 311, height: 250), right = NSRect(x: 345, y: 98, width: 311, height: 250)
    tile(left, coral); tile(right, blue)

    // The gust: streaks leaving the app and crossing into the folder's tile.
    for (y, from, to, width) in [(178.0, 262.0, 316.0, 5.0), (203.0, 244.0, 310.0, 5.0), (228.0, 262.0, 316.0, 5.0)] {
        let line = NSBezierPath(); line.lineWidth = width; line.lineCapStyle = .round
        line.move(to: NSPoint(x: from, y: y)); line.line(to: NSPoint(x: to, y: y))
        ink.withAlphaComponent(0.9).setStroke(); line.stroke()
    }
    canvas.setFill(); NSBezierPath(ovalIn: NSRect(x: 304, y: 167, width: 72, height: 72)).fill()
    ink.setFill(); NSBezierPath(ovalIn: NSRect(x: 310, y: 173, width: 60, height: 60)).fill()
    let arrow = NSBezierPath(); arrow.lineWidth = 5; arrow.lineCapStyle = .round; arrow.lineJoinStyle = .round
    arrow.move(to: NSPoint(x: 326, y: 203)); arrow.line(to: NSPoint(x: 354, y: 203))
    arrow.move(to: NSPoint(x: 343, y: 192)); arrow.line(to: NSPoint(x: 354, y: 203)); arrow.line(to: NSPoint(x: 343, y: 214))
    NSColor.white.setStroke(); arrow.stroke()

    tile(NSRect(x: 24, y: 358, width: 632, height: 78), ink, 22)
    text("Blocked the first time? System Settings > Privacy & Security > Open Anyway", .systemFont(ofSize: 13, weight: .semibold), .white, x: 44, y: 376)
    text("Bloquée au premier lancement ? Réglages Système > Confidentialité et sécurité > Ouvrir quand même", .systemFont(ofSize: 12),
         NSColor.white.withAlphaComponent(0.72), x: 44, y: 400)
}

for scale in [1, 2] {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size.width) * scale, pixelsHigh: Int(size.height) * scale, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    rep.size = size
    let context = NSGraphicsContext(bitmapImageRep: rep)!
    let flip = NSAffineTransform(); flip.translateX(by: 0, yBy: size.height); flip.scaleX(by: 1, yBy: -1)
    let flipped = NSGraphicsContext(cgContext: context.cgContext, flipped: true)
    NSGraphicsContext.current = flipped
    flip.concat()
    draw()
    flipped.flushGraphics()
    try rep.representation(using: .png, properties: [:])!.write(to: out.appendingPathComponent(scale == 1 ? "background.png" : "background@2x.png"))
}
