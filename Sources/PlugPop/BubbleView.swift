import AppKit
import SwiftUI

// MARK: - Flugbahn

/// Zufällige, aber pro Blase feste Flugparameter. Die Position wird aus der Zeit
/// berechnet, deshalb wirkt der Flug unruhig, läuft aber flüssig mit 60/120 Hz.
struct BubbleFlight {
    var start: Date
    var lifetime: Double          // Zeit bis zum Platzen
    var speed: CGFloat            // Steiggeschwindigkeit in pt/s
    var drift: CGFloat            // seitliches Abtreiben (immer zur Bildschirmmitte hin)
    var sway1: CGFloat, sway2: CGFloat
    var freq1: Double, freq2: Double
    var phase1: Double, phase2: Double
    var wobblePhase: Double
    var arcTurn: Double           // Startwinkel des Schillerbogens
    var droplets: [Double]        // Winkel-Jitter der Tröpfchen beim Platzen
    var lane: Int = 0             // Bahn 0…2 (mehrere Blasen gleichzeitig)
    var diameter: CGFloat = BubbleController.diameter   // tatsächliche Größe dieser Blase

    static func random(lifetime: Double, corner: BubbleCorner, lane: Int = 0,
                       diameter: CGFloat = BubbleController.diameter) -> BubbleFlight {
        let inward: CGFloat = corner == .left ? 1 : -1
        let twoPi = 2 * Double.pi
        return BubbleFlight(
            start: Date(),
            lifetime: lifetime,
            speed: .random(in: 70...95),
            drift: inward * .random(in: 15...60),
            sway1: .random(in: 11...19), sway2: .random(in: 3...7),
            freq1: .random(in: 0.32...0.52), freq2: .random(in: 0.9...1.4),
            phase1: .random(in: 0...twoPi), phase2: .random(in: 0...twoPi),
            wobblePhase: .random(in: 0...twoPi),
            arcTurn: .random(in: -12...12),
            droplets: (0..<11).map { _ in .random(in: -0.22...0.22) },
            lane: lane,
            diameter: diameter)
    }

    /// Mittelpunkt der Blase im Panel (SwiftUI-Koordinaten, Ursprung oben links).
    /// Die Blase steigt die ganze Anzeigedauer über weiter: kurzer Schub aus der Kante,
    /// danach gleichmäßiges Aufsteigen. Längere Dauer → sie fliegt höher. Reicht der
    /// Bildschirm nicht, wird sie langsamer, damit sie unter der Menüleiste platzt.
    func center(at t: Double, corner: BubbleCorner, panel: CGSize, reduceMotion: Bool = false) -> CGPoint {
        let d = diameter
        let inward = CGFloat(lane) * BubbleController.laneSpacing(for: d)
        let baseX = corner == .left ? 44 + d / 2 + inward : panel.width - 44 - d / 2 - inward
        // Bewegung reduzieren: Blase steht ruhig knapp über dem Dock
        if reduceMotion {
            return CGPoint(x: baseX, y: panel.height - (d / 2 + 36))
        }
        let startY = -d / 2 - 8
        let burst: CGFloat = 130
        let topLimit = panel.height - d / 2 - 90        // Platz für Menüleiste und Tröpfchen
        let maxSpeed = max(10, (topLimit - startY - burst) / CGFloat(lifetime))
        let v = min(speed, maxSpeed)
        let yFromBottom = startY + burst * CGFloat(1 - exp(-t / 0.45)) + v * CGFloat(t)

        let u = max(0, min(t / lifetime, 1))
        let ramp = CGFloat(min(1, t / 0.7))   // Schaukeln setzt sanft ein
        let twoPi = 2 * Double.pi
        let sway = sway1 * CGFloat(sin(twoPi * freq1 * t + phase1))
                 + sway2 * CGFloat(sin(twoPi * freq2 * t + phase2))
        let x = baseX + drift * CGFloat(u) + ramp * sway
        return CGPoint(x: x, y: panel.height - yFromBottom)
    }

    /// Leichtes Eiern der Haut (x/y gegenläufig).
    func wobble(at t: Double) -> CGFloat {
        CGFloat(0.028 * sin(2 * Double.pi * 1.6 * t + wobblePhase))
    }
}

// MARK: - Overlay

struct BubbleView: View {
    @ObservedObject var model: BubbleModel

    /// 0…1: wie stark die Blase gerade auf die Maus reagiert (weich ein- und ausgeblendet).
    private func hoverAmount(_ id: UUID, now: Date) -> CGFloat {
        let p = CGFloat(min(1, now.timeIntervalSince(model.hoverChanged) / 0.18))
        let eased = 1 - (1 - p) * (1 - p)
        if model.hoveredID == id { return eased }
        if model.lastHoveredID == id { return 1 - eased }
        return 0
    }

    private static var frameInterval: Double {
        ProcessInfo.processInfo.isLowPowerModeEnabled ? 1.0 / 30 : 1.0 / 60
    }

    var body: some View {
        GeometryReader { geo in
            // 60 Bilder/s statt bis zu 120 (ProMotion): sieht bei einer schwebenden Blase gleich
            // flüssig aus, halbiert aber die Arbeit für Grafikchip und Akku. Im Stromsparmodus 30.
            TimelineView(.animation(minimumInterval: Self.frameInterval, paused: model.bubbles.isEmpty)) { context in
                ZStack(alignment: .topLeading) {
                    Color.clear
                    ForEach(model.bubbles) { bubble in
                        BubbleSprite(bubble: bubble, now: context.date, panel: geo.size,
                                     corner: model.corner, reduceMotion: model.reduceMotion,
                                     style: model.style, hover: hoverAmount(bubble.id, now: context.date))
                    }
                }
            }
        }
    }
}

/// Eine Blase zu einem Zeitpunkt: fliegend oder platzend.
struct BubbleSprite: View {
    let bubble: ActiveBubble
    let now: Date
    let panel: CGSize
    let corner: BubbleCorner
    let reduceMotion: Bool
    let style: BubbleStyle
    var hover: CGFloat = 0

    var body: some View {
        let flight = bubble.flight
        let base = BubbleController.diameter
        let d = flight.diameter
        let size = d / base                                  // Zeichen-Maßstab dieser Blase
        let popT = bubble.popDate.map { $0.timeIntervalSince(flight.start) }
        let t = max(0, min(now.timeIntervalSince(flight.start), popT ?? .greatestFiniteMagnitude))
        let center = flight.center(at: t, corner: corner, panel: panel, reduceMotion: reduceMotion)
        let w = reduceMotion ? 0 : flight.wobble(at: t) * (1 - hover)
        let live = now.timeIntervalSince(flight.start)       // Schillern läuft auch beim Platzen weiter
        let light = lightOffset(flight: flight, t: t)
        let lift = 1 + 0.06 * hover                           // Maus darüber: Glas hebt sich leicht

        ZStack(alignment: .topLeading) {
                if reduceMotion {
                    // Nur sanft ein- und ausblenden
                    let fadeIn = min(t / 0.3, 1)
                    let fadeOut = bubble.popDate.map { max(0, 1 - now.timeIntervalSince($0) / 0.3) } ?? 1
                    SoapBubble(event: bubble.event, arcTurn: flight.arcTurn, time: 0,
                               showText: style == .inside, hover: hover)
                        .scaleEffect(size * lift)
                        .opacity(fadeIn * fadeOut)
                        .position(center)
                } else if let popDate = bubble.popDate {
                    let p = max(0, now.timeIntervalSince(popDate))
                    // Die Haut reißt fast sofort: kurz aufblähen, weg.
                    let skin = min(p / 0.06, 1)
                    SoapBubble(event: bubble.event, arcTurn: flight.arcTurn, time: live,
                               showText: style == .inside, light: light)
                        .scaleEffect(size * lift * (1 + 0.10 * skin))
                        .opacity(1 - skin)
                        .position(center)
                    PopBurst(progress: min(p / 0.42, 1), jitter: flight.droplets)
                        .frame(width: base * 2.2, height: base * 2.2)
                        .scaleEffect(size)
                        .position(center)
                } else {
                    SoapBubble(event: bubble.event, arcTurn: flight.arcTurn + Double(w) * 120, time: live,
                               showText: style == .inside, light: light, hover: hover)
                        .scaleEffect(x: size * lift * (1 + w), y: size * lift * (1 - w))
                        .position(center)
                }

                if style == .label {
                    // Etikett „tropft“ aus der Blase: startet an ihrer Unterkante, klein,
                    // und gleitet nach unten. Beim Platzen zieht es sich wieder hinein.
                    let drip = labelProgress(t: t)
                    let gap = d / 2 + 34   // so weit, dass Blase und Etikett erst getrennt sind, wenn es fertig getropft ist
                    BubbleLabel(event: bubble.event)
                        .scaleEffect(0.35 + 0.65 * drip, anchor: .top)
                        .opacity(Double(min(1, drip * 1.6)))
                        .position(x: center.x, y: center.y + d / 2 * 0.75 + (gap - d / 2 * 0.75) * drip)
                    // Tropfen-Brücke: kleiner Glastropfen zwischen Blase und Etikett, solange es austritt
                    if drip > 0.02 && drip < 0.98 {
                        Circle()
                            .fill(Color(red: 0.45, green: 0.70, blue: 0.78).opacity(0.55))
                            .overlay(Circle().strokeBorder(Color.white.opacity(0.8), lineWidth: 1))
                            .frame(width: 10 * size * (1 - drip) + 3, height: 10 * size * (1 - drip) + 3)
                            .position(x: center.x, y: center.y + d / 2 + (gap - d / 2) * drip * 0.5)
                    }
                }
        }
        .saturation(bubble.event.isDisconnect ? 0.35 : 1)
        .opacity(bubble.event.isDisconnect ? 0.85 : 1)
    }

    /// 0 → 1 beim Erscheinen (mit leichtem Nachfedern), 1 → 0 beim Platzen.
    private func labelProgress(t: Double) -> CGFloat {
        if reduceMotion {
            let fadeOut = bubble.popDate.map { max(0, 1 - now.timeIntervalSince($0) / 0.3) } ?? 1
            return CGFloat(min(t / 0.3, 1) * fadeOut)
        }
        let start = 0.25                                   // erst, wenn die Blase aufgetaucht ist
        let u = max(0, min(1, (t - start) / 0.5))
        // Feder: schießt minimal über das Ziel und pendelt sich ein
        let spring = 1 - exp(-6 * u) * cos(7 * u)
        let p = CGFloat(min(1.06, spring))
        if let popDate = bubble.popDate {
            let back = max(0, 1 - now.timeIntervalSince(popDate) / 0.12)
            return p * CGFloat(back)
        }
        return p
    }

    /// Licht bleibt stehen: Bewegt sich die Blase, wandert der Glanzpunkt leicht
    /// entgegen – so wirkt sie wie eine Kugel im festen Licht.
    private func lightOffset(flight: BubbleFlight, t: Double) -> CGSize {
        guard !reduceMotion, t > 0.05 else { return .zero }
        let a = flight.center(at: t, corner: corner, panel: panel)
        let b = flight.center(at: t - 0.05, corner: corner, panel: panel)
        let vx = (a.x - b.x) / 0.05, vy = (a.y - b.y) / 0.05
        func clamp(_ v: CGFloat) -> CGFloat { max(-5, min(5, v)) }
        return CGSize(width: clamp(-vx * 0.06), height: clamp(-vy * 0.02))
    }
}

/// Glas-Etikett mit Name und Untertitel, schwebt unter der Blase mit.
struct BubbleLabel: View {
    let event: BubbleEvent

    var body: some View {
        VStack(spacing: 1) {
            Text(event.title)
                .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            if let subtitle = event.subtitle, !subtitle.isEmpty {
                Text(subtitle)
                    .font(.system(size: 10.5, weight: .medium, design: .rounded))
                    .opacity(0.85)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(GlassCapsule())
        .shadow(color: .black.opacity(0.2), radius: 6, y: 2)
        .frame(maxWidth: 200)
        .fixedSize()
    }
}

/// Gezeichnetes Glas-Etikett. Kein glassEffect: der ignoriert Ausblenden und
/// hinterlässt beim Platzen einen grauen Abdruck.
struct GlassCapsule: View {
    var body: some View {
        ZStack {
            Capsule().fill(Color(red: 0.05, green: 0.22, blue: 0.30).opacity(0.72))
            Capsule().fill(LinearGradient(colors: [Color.white.opacity(0.26), .clear, Color.white.opacity(0.08)],
                                          startPoint: .top, endPoint: .bottom))
            Capsule().strokeBorder(LinearGradient(colors: [Color.white.opacity(0.7), Color.white.opacity(0.15)],
                                                  startPoint: .topLeading, endPoint: .bottomTrailing),
                                   lineWidth: 0.8)
        }
    }
}

// MARK: - Seifenblase

struct SoapBubble: View {
    let event: BubbleEvent
    var arcTurn: Double = 0
    /// Sekunden seit dem Start – lässt das Schillern wandern und die Farbe wechseln.
    var time: Double = 0
    /// false = Etikett-Stil (Name steht unter der Blase)
    var showText: Bool = true
    /// Verschiebung des Glanzpunkts (Licht bleibt stehen)
    var light: CGSize = .zero
    /// 0…1 Maus über der Blase: Rand leuchtet auf
    var hover: CGFloat = 0

    private let d = BubbleController.diameter

    var body: some View {
        ZStack {
            // Kein glassEffect / keine Hintergrund-Unschärfe: beides wird bei 60–120 Bildern/s
            // teuer, verdeckt Text und Schillerbogen und ignoriert das Ausblenden beim Platzen.
            // Der Glas-Look entsteht aus Film, Lichtkanten, Farbsaum und Glanz.

            // Seifenfilm wie Glas: in der Mitte fast klar, zum Rand hin dichter getönt
            // (Fresnel – am Rand schaut man schräg durch mehr Film). So scheint der
            // Hintergrund durch, statt dass die Blase wie eine Murmel wirkt.
            Circle()
                .fill(RadialGradient(
                    colors: [Color(red: 0.55, green: 0.80, blue: 0.86).opacity(0.16),
                             Color(red: 0.36, green: 0.66, blue: 0.76).opacity(0.24),
                             Color(red: 0.26, green: 0.55, blue: 0.68).opacity(0.46),
                             Color(red: 0.34, green: 0.48, blue: 0.78).opacity(0.62)],
                    center: UnitPoint(x: 0.42, y: 0.38),
                    startRadius: 0, endRadius: d * 0.52))

            // Lichtbrechung am Rand innen (Liquid-Glass-Kante): heller Saum, der nach innen ausläuft
            Circle()
                .strokeBorder(
                    RadialGradient(colors: [.clear, Color.white.opacity(0.34)],
                                   center: .center, startRadius: d * 0.38, endRadius: d * 0.5),
                    lineWidth: d * 0.13)

            // Spiegelnde Lichtkante oben links: wandert gegen die Flugrichtung mit,
            // als bliebe die Lichtquelle stehen (wie bei Apples Liquid Glass)
            Circle()
                .trim(from: 0.50, to: 0.78)
                .stroke(AngularGradient(colors: [.clear, Color.white.opacity(0.95), .clear],
                                        center: .center,
                                        startAngle: .degrees(180), endAngle: .degrees(281)),
                        style: StrokeStyle(lineWidth: d * 0.035, lineCap: .round))
                .frame(width: d * 0.86, height: d * 0.86)
                .rotationEffect(.degrees(Double(light.width) * 3 - Double(light.height) * 2))
                .blur(radius: 0.6)

            // Schillernder Bogen: wandert langsam um die Blase und wechselt die Farbe
            // (Lila → Türkis → Rosé), wie der Farbfilm einer echten Seifenblase.
            Circle()
                .trim(from: 0.05, to: 0.27)
                .stroke(LinearGradient(colors: [shimmer(0), shimmer(0.18)],
                                       startPoint: .top, endPoint: .bottomLeading),
                        style: StrokeStyle(lineWidth: d * 0.034, lineCap: .round))
                .frame(width: d * 0.80, height: d * 0.80)
                .rotationEffect(.degrees(arcTurn + 32 * sin(time * 0.7)))
            // zweiter, zarter Bogen gegenüber
            Circle()
                .trim(from: 0.58, to: 0.70)
                .stroke(shimmer(0.4).opacity(0.45),
                        style: StrokeStyle(lineWidth: d * 0.022, lineCap: .round))
                .frame(width: d * 0.84, height: d * 0.84)
                .rotationEffect(.degrees(arcTurn - 24 * sin(time * 0.55 + 1)))

            // Glanzpunkt oben links
            Ellipse()
                .fill(Color.white.opacity(0.95))
                .frame(width: d * 0.15, height: d * 0.095)
                .rotationEffect(.degrees(-35))
                .offset(x: -d * 0.19 + light.width, y: -d * 0.25 + light.height)
                .blur(radius: 0.4)

            if showText {
                // Dunkler Schleier in der Mitte, damit weißer Text auf jedem Hintergrund lesbar ist
                Circle()
                    .fill(RadialGradient(colors: [Color(red: 0.02, green: 0.10, blue: 0.16).opacity(0.46),
                                                  Color(red: 0.02, green: 0.10, blue: 0.16).opacity(0.24),
                                                  .clear],
                                         center: .center, startRadius: 0, endRadius: d * 0.42))

                // Inhalt: Breiten bleiben innerhalb des Kreises (auch oben und unten,
                // wo der Kreis schmaler wird). Lange Texte werden verkleinert, dann gekürzt.
                VStack(spacing: 1.5) {
                    Image(systemName: SymbolCatalog.resolve(event.symbol))
                        .font(.system(size: d * 0.17, weight: .semibold))
                        .symbolRenderingMode(.hierarchical)
                        .frame(height: d * 0.19)
                    Text(event.title)
                        .font(.system(size: 11, weight: .bold, design: .rounded))
                        .lineLimit(2)
                        .minimumScaleFactor(0.78)
                        .allowsTightening(true)
                        .frame(maxWidth: d * 0.66)
                    if let subtitle = event.subtitle, !subtitle.isEmpty {
                        Text(subtitle.replacingOccurrences(of: " · ", with: "\u{00A0}· "))   // Umbruch nach dem Punkt, nicht davor
                            .font(.system(size: 9, weight: .semibold, design: .rounded))
                            .opacity(0.92)
                            .lineLimit(2)
                            .minimumScaleFactor(0.85)
                            .allowsTightening(true)
                            .frame(maxWidth: d * 0.58)
                    }
                }
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .foregroundStyle(.white)
                .shadow(color: .black.opacity(0.55), radius: 1.5, y: 0.5)
                .shadow(color: .black.opacity(0.25), radius: 4)
                .frame(width: d * 0.72, height: d * 0.70)
            } else {
                // Etikett-Stil: nur das Symbol, groß und klar – mit kleinem Schleier,
                // damit es auch vor hellem Hintergrund durch den klaren Film lesbar bleibt
                Circle()
                    .fill(RadialGradient(colors: [Color(red: 0.02, green: 0.10, blue: 0.16).opacity(0.38), .clear],
                                         center: .center, startRadius: 0, endRadius: d * 0.30))
                Image(systemName: SymbolCatalog.resolve(event.symbol))
                    .font(.system(size: d * 0.30, weight: .semibold))
                    .symbolRenderingMode(.hierarchical)
                    .foregroundStyle(.white)
                    .shadow(color: .black.opacity(0.45), radius: 2, y: 1)
            }

            // Regenbogen-Saum: dünner, schillernder Rand, der langsam um die Blase wandert
            Circle()
                .strokeBorder(
                    AngularGradient(colors: [shimmer(0), Color(red: 0.45, green: 0.95, blue: 1.0),
                                             shimmer(0.3), Color(red: 1.0, green: 0.62, blue: 0.84),
                                             shimmer(0.6), shimmer(0)],
                                    center: .center,
                                    angle: .degrees(time * 24 + arcTurn)),
                    lineWidth: 1.8)
                .opacity(0.8)
                .padding(-1)

            // Weißer Rand mit Glas-Glanz: oben links hell, unten rechts etwas matter
            Circle().strokeBorder(
                LinearGradient(colors: [Color.white, Color.white.opacity(0.62), Color.white.opacity(0.9)],
                               startPoint: .topLeading, endPoint: .bottomTrailing),
                lineWidth: d * 0.034)
            // feine innere Lichtkante
            Circle()
                .strokeBorder(
                    LinearGradient(colors: [Color.white.opacity(0.7), .clear, Color.white.opacity(0.35)],
                                   startPoint: .topLeading, endPoint: .bottomTrailing),
                    lineWidth: 1)
                .padding(d * 0.034)

            // Maus darüber: weiches Aufleuchten des Rands
            if hover > 0.01 {
                Circle()
                    .stroke(Color.white.opacity(0.55 * Double(hover)), lineWidth: 3)
                    .blur(radius: 4)
            }
        }
        .frame(width: d, height: d)
        // Als ein Bild auf der Grafikkarte zeichnen: viel flüssiger bei 120 Bildern/s
        // Schatten mit ins Bild backen: sonst rechnet der Rechner ihn bei jedem Bild neu
        .shadow(color: .black.opacity(0.16), radius: 10, y: 4)
        .padding(18)         // Platz für Schatten, Leuchten und Farbsaum, damit nichts abgeschnitten wird
        .drawingGroup()
        .padding(-18)
    }
}

extension SoapBubble {
    /// Farbe des Seifenfilms; `offset` verschiebt den Farbton.
    func shimmer(_ offset: Double) -> Color {
        let hue = 0.78 + 0.14 * sin(time * 0.5 + offset * 6) + offset * 0.3
        let wrapped = hue - floor(hue)
        return Color(hue: wrapped, saturation: 0.32, brightness: 0.97)
    }
}


// MARK: - Platzen

/// Ring, der sich ausdehnt und verblasst, plus Tröpfchen, die nach außen spritzen.
struct PopBurst: View {
    let progress: Double      // 0 … 1
    let jitter: [Double]

    var body: some View {
        Canvas { ctx, size in
            let d = BubbleController.diameter
            let c = CGPoint(x: size.width / 2, y: size.height / 2)
            let p = CGFloat(progress)
            let ease = 1 - pow(1 - p, 3)   // schnell raus, dann bremsen

            // Ring
            let ringR = d / 2 * (1 + 0.32 * ease)
            let ringAlpha = Double(max(0, 1 - p * 1.25)) * 0.75
            if ringAlpha > 0 {
                let rect = CGRect(x: c.x - ringR, y: c.y - ringR, width: ringR * 2, height: ringR * 2)
                ctx.stroke(Path(ellipseIn: rect),
                           with: .color(Color(red: 0.78, green: 0.90, blue: 0.94).opacity(ringAlpha)),
                           lineWidth: max(1, 4 * (1 - p)))
            }

            // Tröpfchen
            let count = jitter.count
            for i in 0..<count {
                let angle = Double(i) / Double(count) * 2 * .pi + jitter[i]
                let reach = d / 2 * (1.05 + 0.62 * ease * CGFloat(0.8 + abs(jitter[i])))
                let gravity = 26 * p * p        // fallen leicht nach unten
                let x = c.x + CGFloat(cos(angle)) * reach
                let y = c.y + CGFloat(sin(angle)) * reach + gravity
                let r = max(0.6, 3.4 * (1 - p * 0.7))
                let alpha = Double(max(0, 1 - p))
                let dot = CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)
                ctx.fill(Path(ellipseIn: dot),
                         with: .color(Color(red: 0.75, green: 0.90, blue: 0.95).opacity(alpha)))
            }
        }
        .allowsHitTesting(false)
    }
}
