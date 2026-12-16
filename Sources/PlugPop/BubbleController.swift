import AppKit
import SwiftUI

/// Eine Blase, die gerade fliegt oder platzt.
struct ActiveBubble: Identifiable {
    let id = UUID()
    var event: BubbleEvent
    var flight: BubbleFlight
    var popDate: Date?
}

@MainActor
final class BubbleModel: ObservableObject {
    @Published var bubbles: [ActiveBubble] = []
    @Published var corner: BubbleCorner = .left
    @Published var reduceMotion = false
    @Published var style: BubbleStyle = .inside
    /// Blase unter der Maus (für die Glas-Reaktion) und wann sich das zuletzt geändert hat
    @Published var hoveredID: UUID?
    @Published var hoverChanged = Date.distantPast
    @Published var lastHoveredID: UUID?
}

/// Verwaltet das Overlay-Panel: bis zu drei Blasen gleichzeitig, versetzt in eigenen Bahnen.
/// Kommen sehr viele Geräte auf einmal (z. B. ein Dock), werden die übrigen zu einer
/// Sammelblase „+ 4 Geräte“ zusammengefasst.
@MainActor
final class BubbleController {
    /// Breite des Overlays (drei Bahnen); die Höhe reicht vom Dock bis zur Oberkante.
    nonisolated static let panelWidth: CGFloat = 470
    /// 15 % kleiner als die erste Version (136 pt)
    nonisolated static let diameter: CGFloat = 116
    /// Abstand der Bahnen, wächst mit der Blasengröße
    /// Abstand zwischen den Bahnen: ein Durchmesser plus Platz für das Hin-und-her-Wackeln,
    /// sonst schieben sich Nachbarblasen übereinander.
    nonisolated static func laneSpacing(for diameter: CGFloat) -> CGFloat { diameter + 26 }
    /// Dauer des Platzens (Ring + Tröpfchen)
    nonisolated static let popDuration: Double = 0.45
    static let maxConcurrent = 3
    static let stagger: Double = 0.35

    private let settings: AppSettings
    private let model = BubbleModel()
    private lazy var panel: NSPanel = makePanel()
    private var queue: [BubbleEvent] = []
    private var summary: [BubbleEvent] = []      // in der Sammelblase zusammengefasst
    private var lastStart = Date.distantPast
    private var pumpScheduled = false
    private var mouseTimer: Timer?
    private var clickMonitor: Any?
    /// Wird beim Start jeder neuen Blase aufgerufen (Menüleisten-Symbol hüpft).
    var onBubbleStart: (() -> Void)?

    init(settings: AppSettings) {
        self.settings = settings
    }

    // MARK: - Öffentliche Schnittstelle

    func enqueue(_ event: BubbleEvent, force: Bool = false) {
        if !force, settings.hideInFullscreen, FullscreenDetector.isActive() { return }
        queue.append(event)
        // Warten schon mehr als zwei, alles Weitere zu einer Sammelblase bündeln.
        if queue.count > 2 {
            let extra = queue.suffix(from: 1).filter { $0.dedupeKey != "summary" }
            summary.append(contentsOf: extra)
            queue = [queue[0], Self.summaryEvent(summary)]
        }
        pump()
    }

    /// Ersetzt den Inhalt einer fliegenden oder wartenden Blase mit gleichem Schlüssel.
    func update(_ event: BubbleEvent) {
        if let i = model.bubbles.firstIndex(where: { $0.event.dedupeKey == event.dedupeKey && $0.popDate == nil }) {
            model.bubbles[i].event = event
            return
        }
        if let i = queue.firstIndex(where: { $0.dedupeKey == event.dedupeKey }) {
            queue[i] = event
        }
    }

    // MARK: - Ablauf

    private func pump() {
        let flying = model.bubbles.filter { $0.popDate == nil }.count
        guard !queue.isEmpty, flying < Self.maxConcurrent else { return }
        let wait = Self.stagger - Date().timeIntervalSince(lastStart)
        if wait > 0 {
            if !pumpScheduled {
                pumpScheduled = true
                after(wait) { [weak self] in
                    self?.pumpScheduled = false
                    self?.pump()
                }
            }
            return
        }
        var event = queue.removeFirst()
        if event.dedupeKey == "summary" { event = Self.summaryEvent(summary); summary = [] }
        start(event)
        pump()
    }

    private func start(_ event: BubbleEvent) {
        if model.bubbles.isEmpty {
            model.corner = settings.position
            model.reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
            model.style = settings.bubbleStyle
            positionPanel()   // Breite hängt von Größe und Stil ab
            panel.orderFrontRegardless()
            startMouseTracking()
        }
        let used = Set(model.bubbles.map(\.flight.lane))
        let lane = (0..<Self.maxConcurrent).first { !used.contains($0) } ?? 0

        // Abstecken: kürzer und kleiner. Sonst ~0,6 s Auftauchen + eingestellte Dauer.
        let lifetime = event.isDisconnect ? 0.6 + min(settings.duration, 2.0) : 0.6 + settings.duration
        let diameter = Self.diameter * Self.scale(for: event, style: model.style, size: settings.bubbleSize)
        let bubble = ActiveBubble(event: event,
                                  flight: BubbleFlight.random(lifetime: lifetime, corner: model.corner,
                                                              lane: lane, diameter: diameter))
        model.bubbles.append(bubble)
        lastStart = Date()
        Self.announce(event)
        if !event.isDisconnect { onBubbleStart?() }

        let id = bubble.id
        after(lifetime) { [weak self] in self?.pop(id) }
    }

    private func pop(_ id: UUID) {
        guard let i = model.bubbles.firstIndex(where: { $0.id == id }), model.bubbles[i].popDate == nil else { return }
        if !model.bubbles[i].event.isDisconnect { Feedback.play(settings) }
        model.bubbles[i].popDate = Date()
        after(Self.popDuration + 0.05) { [weak self] in
            guard let self else { return }
            self.model.bubbles.removeAll { $0.id == id }
            if self.model.bubbles.isEmpty && self.queue.isEmpty {
                self.stopMouseTracking()
                self.panel.orderOut(nil)
            }
            self.pump()
        }
        pump()
    }

    /// Größe einer Blase relativ zum Standard. Im Etikett-Stil steht der Text außerhalb,
    /// deshalb ist die Blase dort kleiner, damit Blase + Etikett zusammen nicht größer
    /// wirken als eine Blase mit Text. „Getrennt“-Blasen sind noch etwas kleiner.
    nonisolated static func scale(for event: BubbleEvent, style: BubbleStyle, size: BubbleSize = .medium) -> CGFloat {
        size.factor * (style == .label ? 0.72 : 1) * (event.isDisconnect ? 0.78 : 1)
    }

    private static func summaryEvent(_ events: [BubbleEvent]) -> BubbleEvent {
        let names = events.map(\.title)
        let title = events.count == 1 ? names[0]
            : tr("+ \(events.count) Geräte", "+ \(events.count) devices")
        return BubbleEvent(category: .dock, title: title,
                           subtitle: names.prefix(3).joined(separator: ", "),
                           key: "summary", symbol: "square.stack.3d.up.fill")
    }

    /// VoiceOver sagt an, was angesteckt wurde.
    private static func announce(_ event: BubbleEvent) {
        let text = [event.title, event.subtitle].compactMap { $0 }.joined(separator: ", ")
        NSAccessibility.post(element: NSApp as Any, notification: .announcementRequested,
                             userInfo: [.announcement: text,
                                        .priority: NSAccessibilityPriorityLevel.high.rawValue])
    }

    // MARK: - Klicks auf Blasen

    /// Das Panel lässt Klicks normalerweise durch. Nur wenn die Maus über einer Blase steht,
    /// nimmt es Klicks an: links = Laufwerk öffnen (bzw. Blase platzen lassen),
    /// rechts = Laufwerk auswerfen.
    private func startMouseTracking() {
        guard mouseTimer == nil else { return }
        // 20× pro Sekunde reicht für den Mauszeiger (der Hover blendet ohnehin weich über)
        mouseTimer = Timer.scheduledTimer(withTimeInterval: 1.0 / 20, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                let hovered = self.bubble(at: NSEvent.mouseLocation)
                self.panel.ignoresMouseEvents = hovered == nil
                if hovered != self.model.hoveredID {
                    self.model.lastHoveredID = self.model.hoveredID
                    self.model.hoveredID = hovered
                    self.model.hoverChanged = Date()
                }
            }
        }
        mouseTimer?.tolerance = 0.02   // macOS darf Weckzeiten bündeln (spart Strom)
        clickMonitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] event in
            guard let self, event.window === self.panel,
                  let id = self.bubble(at: NSEvent.mouseLocation) else { return event }
            self.handleClick(id, right: event.type == .rightMouseDown)
            return nil
        }
    }

    #if PLUGPOP_TEST
    func setTestBackdrop(_ color: NSColor) {
        panel.backgroundColor = color
        panel.isOpaque = color.alphaComponent >= 1
    }
    #endif

    private func stopMouseTracking() {
        mouseTimer?.invalidate()
        mouseTimer = nil
        if let clickMonitor { NSEvent.removeMonitor(clickMonitor) }
        clickMonitor = nil
        panel.ignoresMouseEvents = true
    }

    private func handleClick(_ id: UUID, right: Bool) {
        guard let bubble = model.bubbles.first(where: { $0.id == id }) else { return }
        if let url = bubble.event.volumeURL {
            if right {
                DispatchQueue.global(qos: .userInitiated).async {
                    try? NSWorkspace.shared.unmountAndEjectDevice(at: url)
                }
            } else {
                NSWorkspace.shared.open(url)
            }
        }
        pop(id)
    }

    /// Blase unter einem Punkt (Bildschirmkoordinaten).
    private func bubble(at point: NSPoint) -> UUID? {
        let frame = panel.frame
        guard frame.contains(point) else { return nil }
        let size = frame.size
        let local = CGPoint(x: point.x - frame.minX, y: frame.maxY - point.y)   // SwiftUI: oben links
        let now = Date()
        for b in model.bubbles where b.popDate == nil {
            let t = now.timeIntervalSince(b.flight.start)
            let c = b.flight.center(at: t, corner: model.corner, panel: size, reduceMotion: model.reduceMotion)
            let r = b.flight.diameter / 2 * 1.06
            if hypot(local.x - c.x, local.y - c.y) <= r { return b.id }
        }
        return nil
    }

    // MARK: - Panel

    /// Über dem Dock starten: Unterkante und Seiten aus dem sichtbaren Bereich,
    /// Oberkante ist der Bildschirmrand.
    private func positionPanel() {
        let mouse = NSEvent.mouseLocation
        guard let screen = NSScreen.screens.first(where: { NSMouseInRect(mouse, $0.frame, false) })
            ?? NSScreen.main ?? NSScreen.screens.first else { return }
        let full = screen.frame
        let visible = screen.visibleFrame
        // Breite: Rand + drei Bahnen + Platz zum Schaukeln (größere Blasen brauchen mehr)
        let d = Self.diameter * settings.bubbleSize.factor * (settings.bubbleStyle == .label ? 0.72 : 1)
        let labelRoom: CGFloat = settings.bubbleStyle == .label ? 70 : 0
        let width = max(Self.panelWidth, 88 + d + 2 * Self.laneSpacing(for: d) + 90 + labelRoom)
        let x = settings.position == .left ? visible.minX : visible.maxX - width
        panel.setFrame(NSRect(x: x, y: visible.minY, width: width, height: full.maxY - visible.minY), display: true)
    }

    private func makePanel() -> NSPanel {
        let panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: Self.panelWidth, height: 600),
                            styleMask: [.borderless, .nonactivatingPanel],
                            backing: .buffered, defer: false)
        panel.level = .statusBar
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.isFloatingPanel = true
        panel.hidesOnDeactivate = false
        panel.becomesKeyOnlyIfNeeded = true
        panel.isReleasedWhenClosed = false
        panel.animationBehavior = .none
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        // Nicht in Bildschirmfotos, Aufnahmen und beim Bildschirm-Teilen zeigen
        #if PLUGPOP_TEST
        panel.sharingType = .readOnly   // Testversion: Blasen in Aufnahmen sichtbar
        #else
        panel.sharingType = .none
        #endif

        let host = NSHostingView(rootView: BubbleView(model: model))
        host.sizingOptions = []
        host.frame = NSRect(x: 0, y: 0, width: Self.panelWidth, height: 600)
        host.autoresizingMask = [.width, .height]
        panel.contentView = host
        return panel
    }
}

/// Erkennt, ob die vorderste App ein Fenster in Bildschirmgröße zeigt (Vollbild,
/// Präsentation, Film, Spiel). Fenstergrößen sind ohne Zusatzrechte lesbar.
@MainActor
enum FullscreenDetector {
    static func isActive() -> Bool {
        guard let app = NSWorkspace.shared.frontmostApplication,
              app.processIdentifier != ProcessInfo.processInfo.processIdentifier,
              let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements],
                                                    kCGNullWindowID) as? [[String: Any]]
        else { return false }
        let pid = app.processIdentifier
        let sizes = NSScreen.screens.map(\.frame.size)
        for window in list {
            guard (window[kCGWindowOwnerPID as String] as? NSNumber)?.int32Value == pid,
                  (window[kCGWindowLayer as String] as? NSNumber)?.intValue == 0,
                  let dict = window[kCGWindowBounds as String] as? NSDictionary,
                  let bounds = CGRect(dictionaryRepresentation: dict as CFDictionary)
            else { continue }
            if sizes.contains(where: { abs($0.width - bounds.width) < 2 && abs($0.height - bounds.height) < 2 }) {
                return true
            }
        }
        return false
    }
}

/// Pop-Sound und Trackpad-Haptik.
@MainActor
enum Feedback {
    /// Eigene Seifenblasen-Plopps (3 Varianten, zufällig), sonst der System-Ton „Pop“.
    /// Die Töne werden einmal geladen und festgehalten: ein nur lokal erzeugter NSSound
    /// kann freigegeben werden, bevor er zu hören ist – dann bleibt es still.
    private static let pops: [NSSound] = (1...3).compactMap { i in
        let url = Bundle.main.url(forResource: "pop\(i)", withExtension: "wav", subdirectory: "Sounds")
            ?? Bundle.main.url(forResource: "pop\(i)", withExtension: "wav")
        return url.flatMap { NSSound(contentsOf: $0, byReference: false) }
    }

    private static func popSound() -> NSSound? {
        let sound = pops.randomElement() ?? NSSound(named: "Pop")
        if sound?.isPlaying == true { sound?.stop() }
        return sound
    }

    static func play(_ settings: AppSettings) {
        if settings.soundEnabled, let sound = popSound() {
            sound.volume = 0.7
            sound.play()
        }
        if settings.hapticEnabled {
            // Spürbar nur, solange ein Finger auf dem Trackpad liegt.
            NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
        }
    }
}
