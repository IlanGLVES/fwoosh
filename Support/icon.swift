// Dessine l'icône : swift Support/icon.swift <dossier.iconset>
import AppKit
let out = CommandLine.arguments[1]
try FileManager.default.createDirectory(atPath: out, withIntermediateDirectories: true)
for (size, scale) in [(16,1),(16,2),(32,1),(32,2),(128,1),(128,2),(256,1),(256,2),(512,1),(512,2)] {
    let px = size * scale, s = CGFloat(px)
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8, samplesPerPixel: 4,
                               hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let box = NSRect(x: s*0.1, y: s*0.1, width: s*0.8, height: s*0.8)
    func rgb(_ h: Int) -> NSColor {
        NSColor(srgbRed: CGFloat(h >> 16 & 0xFF)/255, green: CGFloat(h >> 8 & 0xFF)/255, blue: CGFloat(h & 0xFF)/255, alpha: 1)
    }
    rgb(0x15171A).setFill()
    NSBezierPath(roundedRect: box, xRadius: s*0.18, yRadius: s*0.18).fill()
    // La carte du disque : mêmes tuiles et mêmes couleurs que la page d'accueil (repère de 0 à 100).
    let tiles: [(Int, CGFloat, CGFloat, CGFloat, CGFloat)] = [
        (0x93B8FF, 0, 0, 42, 100), (0xFF9B7A, 42, 50, 58, 50), (0x86DDA8, 42, 0, 30, 50),
        (0xFFD166, 72, 25, 28, 25), (0xCDB0FF, 72, 0, 28, 25)]
    let area = box.insetBy(dx: s*0.105, dy: s*0.105), u = area.width/100
    for (color, x, y, w, h) in tiles {
        rgb(color).setFill()
        let r = NSRect(x: area.minX + x*u, y: area.minY + y*u, width: w*u, height: h*u).insetBy(dx: s*0.011, dy: s*0.011)
        NSBezierPath(roundedRect: r, xRadius: s*0.035, yRadius: s*0.035).fill()
    }
    NSGraphicsContext.restoreGraphicsState()
    try rep.representation(using: .png, properties: [:])!
        .write(to: URL(fileURLWithPath: "\(out)/icon_\(size)x\(size)\(scale == 2 ? "@2x" : "").png"))
}
