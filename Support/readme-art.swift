// Draws the pictures of the GitHub page: swift Support/readme-art.swift docs
import AppKit

let out = URL(fileURLWithPath: CommandLine.arguments[1])
func color(_ hex: Int) -> NSColor {
    NSColor(srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: 1)
}
let ink = color(0x15171A), canvas = color(0xF1F3EF)
let coral = color(0xFF9B7A), blue = color(0x93B8FF), green = color(0x86DDA8), yellow = color(0xFFD166), violet = color(0xCDB0FF), teal = color(0x7ED9D6)

/// Same wide, heavy SF as the app's titles.
func display(_ points: CGFloat) -> NSFont {
    let base = NSFont.systemFont(ofSize: points, weight: .bold)
    let traits: [NSFontDescriptor.TraitKey: Any] = [.width: 0.3, .weight: NSFont.Weight.bold.rawValue]
    return NSFont(descriptor: base.fontDescriptor.addingAttributes([.traits: traits]), size: points) ?? base
}

func text(_ s: String, _ font: NSFont, _ color: NSColor, x: CGFloat, y: CGFloat, kern: CGFloat = 0) {
    (s as NSString).draw(at: NSPoint(x: x, y: y), withAttributes: [.font: font, .foregroundColor: color, .kern: kern])
}
func tile(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ c: NSColor, _ radius: CGFloat = 32) {
    c.setFill(); NSBezierPath(roundedRect: NSRect(x: x, y: y, width: w, height: h), xRadius: radius, yRadius: radius).fill()
}

/// Draws at twice the size, with coordinates starting at the top left.
func save(_ name: String, _ size: NSSize, _ draw: () -> Void) throws {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size.width) * 2, pixelsHigh: Int(size.height) * 2, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    rep.size = size
    let flipped = NSGraphicsContext(cgContext: NSGraphicsContext(bitmapImageRep: rep)!.cgContext, flipped: true)
    NSGraphicsContext.current = flipped
    let flip = NSAffineTransform(); flip.translateX(by: 0, yBy: size.height); flip.scaleX(by: 1, yBy: -1); flip.concat()
    draw()
    flipped.flushGraphics()
    try rep.representation(using: .png, properties: [:])!.write(to: out.appendingPathComponent(name))
}

// The banner is the app's own map of a disk: the name takes the biggest tile,
// and the gust blows the small ones away to the right.
func banner(_ line1: String, _ line2: String, _ main: NSColor = ink) {
    tile(0, 0, 748, 400, main)
    text("Fwoosh", display(130), .white, x: 41, y: 30, kern: -2)
    text(line1, .systemFont(ofSize: 29, weight: .semibold), .white, x: 50, y: 286)
    text(line2, .systemFont(ofSize: 29), NSColor.white.withAlphaComponent(0.66), x: 50, y: 324)
    tile(760, 0, 270, 240, coral)
    tile(760, 252, 170, 148, green)
    tile(942, 252, 88, 148, yellow, 26)
    tile(1042, 0, 118, 128, blue, 28)
    tile(1042, 140, 118, 100, violet, 28)
    tile(1042, 252, 76, 76, teal, 22)
    tile(1042, 340, 40, 40, coral, 13)
    tile(1136, 262, 48, 48, blue, 15)
    tile(1100, 346, 26, 26, violet, 9)
    tile(1180, 30, 56, 56, yellow, 17)
    tile(1182, 150, 36, 36, green, 12)
    tile(1204, 222, 22, 22, coral, 8)
    tile(1252, 78, 24, 24, teal, 8)
    tile(1156, 346, 14, 14, ink.blended(withFraction: 0.35, of: .white)!, 5)
    tile(1244, 170, 14, 14, violet, 5)
}

func button(_ title: String, _ detail: String) {
    tile(0, 0, 420, 76, coral, 24)
    let l = NSBezierPath(); l.lineWidth = 5; l.lineCapStyle = .round; l.lineJoinStyle = .round
    l.move(to: NSPoint(x: 42, y: 22)); l.line(to: NSPoint(x: 42, y: 44))
    l.move(to: NSPoint(x: 32, y: 35)); l.line(to: NSPoint(x: 42, y: 45)); l.line(to: NSPoint(x: 52, y: 35))
    l.move(to: NSPoint(x: 29, y: 55)); l.line(to: NSPoint(x: 55, y: 55)); ink.setStroke(); l.stroke()
    text(title, .systemFont(ofSize: 21, weight: .bold), ink, x: 76, y: 14)
    text(detail, .systemFont(ofSize: 14, weight: .medium), ink.withAlphaComponent(0.78), x: 76, y: 42)
}

for (suffix, a, b, title, detail) in [
    ("", "See what fills your Mac. Clear it out.", "Free cleaner and disk explorer for macOS", "Download for Mac", "macOS 14 or later, Apple silicon and Intel"),
    (".fr", "Vois ce qui remplit ton Mac. Fais le tri.", "Nettoyeur et explorateur de disque gratuit", "Télécharger pour Mac", "macOS 14 ou plus récent, Apple Silicon et Intel")] {
    try save("banner\(suffix).png", NSSize(width: 1280, height: 400)) { banner(a, b) }
    // GitHub's dark page is almost the same shade as the main tile.
    try save("banner\(suffix).dark.png", NSSize(width: 1280, height: 400)) { banner(a, b, color(0x2A2F35)) }
    try save("download\(suffix).png", NSSize(width: 420, height: 76)) { button(title, detail) }
}
// Shared links: add it under Settings > General > Social preview.
try save("social.png", NSSize(width: 1360, height: 680)) {
    canvas.setFill(); NSRect(x: 0, y: 0, width: 1360, height: 680).fill()
    let move = NSAffineTransform(); move.translateX(by: 40, yBy: 140); move.concat()
    banner("See what fills your Mac. Clear it out.", "Free cleaner and disk explorer for macOS")
}
