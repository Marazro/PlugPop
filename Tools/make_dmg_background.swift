// Zeichnet den Hintergrund des DMG-Fensters (660 × 420 pt) in 1x und 2x:
// dunkles Petrol mit weichen Farbflecken, Seifenblasen, ein geschwungener
// Pfeil von der App zum Programme-Ordner und ein kurzer Hinweis.
// Aufruf: swift Tools/make_dmg_background.swift <ziel-ordner>
import AppKit

let outDir = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "."
let W: CGFloat = 660, H: CGFloat = 420
let german = (Locale.preferredLanguages.first ?? "en").hasPrefix("de")

func rgb(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> NSColor {
    NSColor(calibratedRed: r, green: g, blue: b, alpha: a)
}

func bubble(_ c: NSPoint, _ r: CGFloat, alpha: CGFloat = 1) {
    let rect = NSRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r)
    let circle = NSBezierPath(ovalIn: rect)
    NSGradient(colors: [rgb(0.55, 0.85, 0.92, 0.25 * alpha), rgb(0.30, 0.62, 0.76, 0.45 * alpha),
                        rgb(0.40, 0.42, 0.82, 0.65 * alpha)])?
        .draw(in: circle, relativeCenterPosition: NSPoint(x: -0.15, y: 0.2))
    rgb(1, 1, 1, 0.85 * alpha).setStroke()
    circle.lineWidth = max(1.2, r * 0.07)
    circle.stroke()
    // lila Bogen unten rechts
    let arc = NSBezierPath()
    arc.appendArc(withCenter: c, radius: r * 0.72, startAngle: -70, endAngle: -10)
    arc.lineWidth = max(1, r * 0.08); arc.lineCapStyle = .round
    rgb(0.85, 0.70, 1.0, 0.9 * alpha).setStroke(); arc.stroke()
    // Glanzpunkt oben links
    let hl = NSBezierPath(ovalIn: NSRect(x: c.x - r * 0.45, y: c.y + r * 0.28, width: r * 0.32, height: r * 0.2))
    rgb(1, 1, 1, 0.9 * alpha).setFill(); hl.fill()
}

func render(scale: CGFloat, to path: String) {
    let px = Int(W * scale), py = Int(H * scale)
    guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: py,
                                     bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                     colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { exit(1) }
    rep.size = NSSize(width: W, height: H)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)

    let full = NSRect(x: 0, y: 0, width: W, height: H)
    NSGradient(colors: [rgb(0.90, 0.97, 0.98), rgb(0.93, 0.91, 0.99)])?.draw(in: full, angle: -35)
    // weiche Farbflecken
    for (p, r, col) in [(NSPoint(x: 120, y: 330), 200.0, rgb(0.35, 0.80, 0.85, 0.30)),
                        (NSPoint(x: 560, y: 90), 230.0, rgb(0.80, 0.60, 0.98, 0.30)),
                        (NSPoint(x: 360, y: 240), 160.0, rgb(1, 1, 1, 0.5))] as [(NSPoint, CGFloat, NSColor)] {
        let rect = NSRect(x: p.x - r, y: p.y - r, width: 2 * r, height: 2 * r)
        NSGradient(colors: [col, col.withAlphaComponent(0)])?.draw(in: NSBezierPath(ovalIn: rect),
                                                                     relativeCenterPosition: .zero)
    }
    // dekorative Blasen
    bubble(NSPoint(x: 62, y: 360), 22, alpha: 0.7)
    bubble(NSPoint(x: 600, y: 352), 30, alpha: 0.8)
    bubble(NSPoint(x: 560, y: 390), 12, alpha: 0.6)
    bubble(NSPoint(x: 95, y: 60), 14, alpha: 0.5)
    bubble(NSPoint(x: 620, y: 40), 18, alpha: 0.5)

    // Titel
    let title = NSAttributedString(string: "PlugPop", attributes: [
        .font: NSFont.systemFont(ofSize: 30, weight: .bold),
        .foregroundColor: rgb(0.05, 0.27, 0.35)])
    title.draw(at: NSPoint(x: (W - title.size().width) / 2, y: H - 62))
    let sub = NSAttributedString(string: german ? "Zum Installieren PlugPop auf den Ordner „Applications“ ziehen"
                                                : "Drag PlugPop onto the Applications folder to install",
                                 attributes: [.font: NSFont.systemFont(ofSize: 13, weight: .medium),
                                              .foregroundColor: rgb(0.10, 0.25, 0.32, 0.8)])
    sub.draw(at: NSPoint(x: (W - sub.size().width) / 2, y: H - 88))

    // Geschwungener, gestrichelter Pfeil zwischen den Symbolen (App bei x 170, Programme bei x 490, y 200 von oben)
    let y = H - 205
    let arrow = NSBezierPath()
    arrow.move(to: NSPoint(x: 255, y: y))
    arrow.curve(to: NSPoint(x: 400, y: y), controlPoint1: NSPoint(x: 300, y: y + 38), controlPoint2: NSPoint(x: 355, y: y + 38))
    arrow.lineWidth = 4; arrow.lineCapStyle = .round
    arrow.setLineDash([2, 10], count: 2, phase: 0)
    rgb(0.10, 0.45, 0.55, 0.85).setStroke(); arrow.stroke()
    let head = NSBezierPath()
    head.move(to: NSPoint(x: 386, y: y + 16)); head.line(to: NSPoint(x: 404, y: y - 2)); head.line(to: NSPoint(x: 380, y: y - 6))
    head.lineWidth = 4; head.lineCapStyle = .round; head.lineJoinStyle = .round
    head.stroke()

    // Fußzeile
    let foot = NSAttributedString(string: german ? "Danach PlugPop aus dem Programme-Ordner öffnen – das Symbol erscheint oben in der Menüleiste."
                                                 : "Then open PlugPop from Applications – its icon appears in the menu bar.",
                                  attributes: [.font: NSFont.systemFont(ofSize: 11, weight: .regular),
                                               .foregroundColor: rgb(0.10, 0.25, 0.32, 0.6)])
    foot.draw(at: NSPoint(x: (W - foot.size().width) / 2, y: 30))

    NSGraphicsContext.restoreGraphicsState()
    try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
}

render(scale: 1, to: "\(outDir)/background.png")
render(scale: 2, to: "\(outDir)/background@2x.png")
