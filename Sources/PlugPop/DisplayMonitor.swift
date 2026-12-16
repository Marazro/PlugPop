import AppKit
import CoreGraphics

/// Meldet neu angeschlossene externe Bildschirme (Thunderbolt, USB-C, HDMI).
@MainActor
final class DisplayMonitor {
    private let center: EventCenter
    private var known: Set<CGDirectDisplayID> = []
    private var names: [CGDirectDisplayID: String] = [:]

    init(center: EventCenter) {
        self.center = center
    }

    func start() {
        known = Set(NSScreen.screens.compactMap(Self.displayID))
        for screen in NSScreen.screens {
            if let id = Self.displayID(screen) { names[id] = screen.localizedName }
        }
        NotificationCenter.default.addObserver(
            self, selector: #selector(screensChanged(_:)),
            name: NSApplication.didChangeScreenParametersNotification, object: nil)
    }

    @objc private func screensChanged(_ note: Notification) {
        // Kurz warten, bis Name und Auflösung feststehen.
        after(0.4) { [weak self] in self?.check() }
    }

    private func check() {
        let screens = NSScreen.screens
        let current = Set(screens.compactMap(Self.displayID))
        let added = current.subtracting(known)
        let removed = known.subtracting(current)
        known = current
        if AppSettings.shared.showDisconnects {
            for id in removed where CGDisplayIsBuiltin(id) == 0 {
                guard let name = names.removeValue(forKey: id) else { continue }
                let title = DeviceClassifier.shortName(name, fallback: BubbleCategory.display.label)
                var event = BubbleEvent(category: .display, title: title,
                                        subtitle: tr("Getrennt", "Disconnected"), key: "display-off-\(id)")
                event.isDisconnect = true
                center.post(event, window: 8)
            }
        }
        for screen in screens {
            if let id = Self.displayID(screen) { names[id] = screen.localizedName }
        }
        for screen in screens {
            guard let id = Self.displayID(screen), added.contains(id), CGDisplayIsBuiltin(id) == 0 else { continue }
            let width = CGDisplayPixelsWide(id)
            let height = CGDisplayPixelsHigh(id)
            let mode = CGDisplayCopyDisplayMode(id)
            let pxW = mode?.pixelWidth ?? width
            let pxH = mode?.pixelHeight ?? height
            var subtitle = "\(pxW) × \(pxH)"
            if CGDisplayIsInMirrorSet(id) != 0 { subtitle += " · " + tr("gespiegelt", "mirrored") }
            let title = DeviceClassifier.shortName(screen.localizedName, fallback: BubbleCategory.display.label)
            center.post(BubbleEvent(category: .display, title: title, subtitle: subtitle, key: "display-\(id)"),
                        window: 8)
        }
    }

    private static func displayID(_ screen: NSScreen) -> CGDirectDisplayID? {
        (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value
    }
}
