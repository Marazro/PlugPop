import Foundation

/// Sammelt Ereignisse aller Monitore, filtert Duplikate und reicht sie an die Blase weiter.
@MainActor
final class EventCenter {
    private let bubbles: BubbleController
    private var lastShown: [String: Date] = [:]
    private var lastUSBStorage: (date: Date, event: BubbleEvent)?
    private var suppressedUntil = Date.distantPast

    init(bubbles: BubbleController) {
        self.bubbles = bubbles
    }

    /// - Parameters:
    ///   - window: Sekunden, in denen derselbe `dedupeKey` ignoriert wird.
    ///   - force: Für Test-Buttons – ignoriert Filter.
    func post(_ event: BubbleEvent, window: TimeInterval = 3, force: Bool = false) {
        let now = Date()
        if !force {
            if now < suppressedUntil { return }
            if let last = lastShown[event.dedupeKey], now.timeIntervalSince(last) < window { return }
        }
        lastShown[event.dedupeKey] = now
        bubbles.enqueue(event, force: force)
    }

    /// Nach Aufwachen aus dem Ruhezustand melden sich Geräte neu an – kurz stummschalten.
    func suppress(for seconds: TimeInterval) {
        suppressedUntil = Date().addingTimeInterval(seconds)
    }

    /// Aktualisiert den Text einer Blase, die noch fliegt oder wartet (z. B. Wattzahl, iPhone-Name).
    func update(_ event: BubbleEvent) {
        bubbles.update(event)
    }

    /// USB-Speicher: sofort eine Blase mit dem USB-Namen zeigen. Hängt sich das Laufwerk
    /// danach ein, bekommt dieselbe Blase Laufwerksname und Größe (keine zweite Blase).
    func postUSBStorage(_ event: BubbleEvent) {
        lastUSBStorage = (Date(), event)
        post(event)
    }

    /// Eingehängtes Laufwerk. Kam kurz vorher USB-Speicher, wird dessen Blase ergänzt.
    /// - Parameter hasOwnName: false bei Standardnamen wie „Untitled“ – dann bleibt der USB-Name stehen.
    func postVolume(_ event: BubbleEvent, hasOwnName: Bool) {
        if let last = lastUSBStorage, Date().timeIntervalSince(last.date) < 15 {
            var merged = event
            merged.dedupeKey = last.event.dedupeKey
            if !hasOwnName { merged.title = last.event.title }
            lastUSBStorage = nil
            bubbles.update(merged)
            lastShown[event.dedupeKey] = Date()
            return
        }
        post(event, window: 6)
    }
}
