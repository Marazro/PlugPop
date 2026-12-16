// Zeichnet das PlugPop-App-Icon (1024 × 1024 PNG) im macOS-Stil:
// Squircle mit türkisem Verlauf, große Seifenblase, zwei kleine Blasen,
// eine geplatzte Blase (Ring mit Tröpfchen) und feine Luftbläschen.
// Aufruf: swift Tools/make_icon.swift <ziel.png>
import AppKit

let side = 1024
let output = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "icon_1024.png"

guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: side, pixelsHigh: side,
                                 bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                 colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { exit(1) }

NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)

func rgb(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> NSColor {
    NSColor(calibratedRed: r, green: g, blue: b, alpha: a)
}

// Squircle (macOS-Raster: 824 pt Körper, 100 pt Rand) mit weichem Schatten
let body = NSRect(x: 100, y: 100, width: 824, height: 824)
let squircle = NSBezierPath(roundedRect: body, xRadius: 186, yRadius: 186)

NSGraphicsContext.saveGraphicsState()
let shadow = NSShadow()
shadow.shadowColor = NSColor(white: 0, alpha: 0.35)
shadow.shadowBlurRadius = 28
shadow.shadowOffset = NSSize(width: 0, height: -12)
shadow.set()
rgb(0.05, 0.29, 0.37).setFill()
squircle.fill()
NSGraphicsContext.restoreGraphicsState()

NSGraphicsContext.saveGraphicsState()
squircle.addClip()

// Hintergrund: oben dunkles Petrol, unten helleres Türkis
NSGradient(colors: [rgb(0.10, 0.49, 0.59), rgb(0.05, 0.29, 0.37)])?.draw(in: body, angle: 90)
// zarter Glanz oben
NSGradient(colors: [NSColor(white: 1, alpha: 0.10), NSColor(white: 1, alpha: 0)])?
    .draw(in: NSRect(x: 100, y: 600, width: 824, height: 324), angle: 90)

// Feine Luftbläschen (nur Kontur)
func ring(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat, alpha: CGFloat = 0.28, width: CGFloat = 5) {
    let p = NSBezierPath(ovalIn: NSRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r))
    p.lineWidth = width
    NSColor(white: 1, alpha: alpha).setStroke()
    p.stroke()
}
ring(205, 330, 24)
ring(420, 845, 16)
ring(790, 840, 22)
ring(870, 520, 14)
ring(560, 180, 17)

// Seifenblase
func bubble(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat) {
    let rect = NSRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r)
    let circle = NSBezierPath(ovalIn: rect)

    // weicher Schatten der Blase
    NSGraphicsContext.saveGraphicsState()
    let s = NSShadow()
    s.shadowColor = NSColor(white: 0, alpha: 0.22)
    s.shadowBlurRadius = r * 0.12
    s.shadowOffset = NSSize(width: 0, height: -r * 0.05)
    s.set()
    rgb(0.24, 0.52, 0.62).setFill()
    circle.fill()
    NSGraphicsContext.restoreGraphicsState()

    // Film: oben links heller, zum Rand bläulich
    NSGradient(colors: [rgb(0.42, 0.64, 0.70), rgb(0.25, 0.53, 0.64), rgb(0.34, 0.50, 0.74)])?
        .draw(in: circle, relativeCenterPosition: NSPoint(x: -0.25, y: 0.30))

    // Schillernder Bogen unten rechts
    let arc = NSBezierPath()
    arc.appendArc(withCenter: NSPoint(x: x, y: y), radius: r * 0.80, startAngle: -105, endAngle: -22)
    arc.lineWidth = max(4, r * 0.045)
    arc.lineCapStyle = .round
    rgb(0.80, 0.67, 0.86).setStroke()
    arc.stroke()

    // Glanzpunkt oben links
    NSGraphicsContext.saveGraphicsState()
    let t = NSAffineTransform()
    t.translateX(by: x - r * 0.36, yBy: y + r * 0.42)
    t.rotate(byDegrees: 35)
    t.concat()
    let shine = NSBezierPath(ovalIn: NSRect(x: -r * 0.15, y: -r * 0.095, width: r * 0.30, height: r * 0.19))
    NSColor(white: 1, alpha: 0.95).setFill()
    shine.fill()
    NSGraphicsContext.restoreGraphicsState()

    // dicker weißer Rand
    let rim = NSBezierPath(ovalIn: rect.insetBy(dx: r * 0.035, dy: r * 0.035))
    rim.lineWidth = r * 0.07
    NSColor.white.setStroke()
    rim.stroke()
}

bubble(255, 690, 82)      // klein links
bubble(780, 660, 66)      // klein rechts
bubble(500, 500, 196)     // groß in der Mitte

// Geplatzte Blase: Ring mit Tröpfchen
let popX: CGFloat = 750, popY: CGFloat = 300, popR: CGFloat = 78
ring(popX, popY, popR, alpha: 0.62, width: 9)
for i in 0..<8 {
    let a = CGFloat(i) / 8 * 2 * .pi + .pi / 2
    let dx = cos(a) * (popR + 30), dy = sin(a) * (popR + 30)
    let dot = NSBezierPath(ovalIn: NSRect(x: popX + dx - 8, y: popY + dy - 8, width: 16, height: 16))
    rgb(0.70, 0.86, 0.92, 0.85).setFill()
    dot.fill()
}

NSGraphicsContext.restoreGraphicsState()   // Clip
NSGraphicsContext.restoreGraphicsState()

guard let png = rep.representation(using: .png, properties: [:]) else { exit(1) }
do {
    try png.write(to: URL(fileURLWithPath: output))
} catch {
    exit(1)
}
