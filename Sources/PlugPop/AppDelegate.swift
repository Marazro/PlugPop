import AppKit
import QuartzCore
import Combine
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    // Alles wird erst in applicationDidFinishLaunching erzeugt (sauber auf dem Main Actor).
    private var settings: AppSettings!
    private var bubbles: BubbleController!
    private var center: EventCenter!

    private var statusItem: NSStatusItem?
    private let popover = NSPopover()

    private var powerMonitor: PowerMonitor?
    private var usbMonitor: USBMonitor?
    private var volumeMonitor: VolumeMonitor?
    private var audioMonitor: AudioMonitor?
    private var displayMonitor: DisplayMonitor?
    private var bluetoothMonitor: BluetoothMonitor?
    private var settingsObserver: Any?
    private var settingsWindow: SettingsWindowController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        settings = AppSettings.shared
        bubbles = BubbleController(settings: settings)
        bubbles.onBubbleStart = { [weak self] in self?.bounceStatusIcon() }
        center = EventCenter(bubbles: bubbles)

        setupStatusItem()
        AppleDevices.shared.start()
        startMonitors()

        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(didWake(_:)),
            name: NSWorkspace.didWakeNotification, object: nil)

        if !settings.didOnboard { showWelcome() }
        after(1.0) { Installer.offerMove() }
        #if PLUGPOP_TEST
        installTestMenu()
        #endif
    }

    #if PLUGPOP_TEST
    /// Nur Testversion: App-Menü mit Einstellungen, Popover und Test-Blasen,
    /// damit sich alles ohne Klick in die Menüleiste bedienen lässt.
    private func installTestMenu() {
        let main = NSMenu()
        let appItem = NSMenuItem()
        let menu = NSMenu(title: "PlugPop")
        menu.addItem(withTitle: tr("Einstellungen …", "Settings…"),
                     action: #selector(testOpenSettings), keyEquivalent: ",").target = self
        menu.addItem(.separator())
        for (i, kind) in TestKind.allCases.enumerated() {
            let item = NSMenuItem(title: tr("Test: ", "Test: ") + kind.label,
                                  action: #selector(testBubble(_:)), keyEquivalent: "")
            item.tag = i
            item.target = self
            menu.addItem(item)
        }
        menu.addItem(.separator())
        for (i, name) in ["Hintergrund: durchsichtig", "Hintergrund: hell", "Hintergrund: dunkel (GitHub)"].enumerated() {
            let item = NSMenuItem(title: name, action: #selector(testBackdrop(_:)), keyEquivalent: "")
            item.tag = i
            item.target = self
            menu.addItem(item)
        }
        menu.addItem(.separator())
        menu.addItem(withTitle: tr("PlugPop beenden", "Quit PlugPop"),
                     action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appItem.submenu = menu
        main.addItem(appItem)
        NSApp.mainMenu = main
    }

    @objc private func testOpenSettings() { settingsWindow?.show() }
    /// Nur für Screenshots: Blasen-Fenster mit festem Hintergrund (hell / GitHub-Dunkel)
    @objc private func testBackdrop(_ sender: NSMenuItem) {
        let colors: [NSColor] = [.clear, .white, NSColor(srgbRed: 0x0d / 255.0, green: 0x11 / 255.0, blue: 0x17 / 255.0, alpha: 1)]
        bubbles.setTestBackdrop(colors[sender.tag])
    }
    @objc private func testBubble(_ sender: NSMenuItem) {
        let kind = TestKind.allCases[sender.tag]
        for event in kind.events { center.post(event, force: true) }
    }
    #endif

    /// Erster Start: Willkommens-Blase und Menü öffnen, damit man sieht, wo PlugPop sitzt
    /// (auf MacBooks mit Notch verschwinden Menüleisten-Symbole sonst leicht).
    private func showWelcome() {
        settings.didOnboard = true
        after(0.8) { [weak self] in
            guard let self else { return }
            self.center.post(BubbleEvent(category: .generic,
                                         title: tr("PlugPop ist bereit", "PlugPop is ready"),
                                         subtitle: tr("Oben in der Menüleiste", "Up in the menu bar"),
                                         key: "welcome", symbol: "bubbles.and.sparkles.fill"),
                             force: true)
        }
        after(1.6) { [weak self] in
            guard let self, !self.popover.isShown else { return }
            self.togglePopover(nil)
        }
    }

    // MARK: - Menüleiste

    private func setupStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = item.button {
            let image = NSImage(systemSymbolName: "bubbles.and.sparkles.fill", accessibilityDescription: "PlugPop")
                ?? NSImage(systemSymbolName: "circle.circle", accessibilityDescription: "PlugPop")
            image?.isTemplate = true
            button.image = image
            button.target = self
            button.action = #selector(togglePopover(_:))
        }
        statusItem = item

        let onTest: (TestKind) -> Void = { [weak self] kind in
            for event in kind.events { self?.center.post(event, force: true) }
        }
        settingsWindow = SettingsWindowController(settings: settings, onTest: onTest)
        _ = Updater.shared   // startet die automatische Update-Prüfung, falls eingerichtet

        popover.behavior = .transient
        popover.animates = true
        let hosting = NSHostingController(rootView: SettingsView(
            settings: settings,
            onTest: onTest,
            onOpenSettings: { [weak self] in
                self?.popover.performClose(nil)
                self?.settingsWindow?.show()
            }))
        hosting.sizingOptions = []
        popover.contentViewController = hosting
        hostingController = hosting
        // Vorwärmen: Inhalt einmal beim Start aufbauen, damit schon das erste Öffnen flüssig ist
        fitPopover()
    }

    private var hostingController: NSHostingController<SettingsView>?

    /// Größe direkt bei SwiftUI erfragen (ideale Höhe bei 300 pt Breite). Zuverlässig und
    /// billig, und das Popover wird nur angefasst, wenn sich die Höhe wirklich ändert.
    private func fitPopover() {
        guard let hosting = hostingController else { return }
        let ideal = hosting.sizeThatFits(in: NSSize(width: 300, height: 2000))
        let size = NSSize(width: 300, height: ceil(ideal.height))
        if popover.contentSize != size { popover.contentSize = size }
    }

    @objc private func togglePopover(_ sender: Any?) {
        guard let button = statusItem?.button else { return }
        if popover.isShown {
            popover.performClose(sender)
        } else {
            fitPopover()
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            popover.contentViewController?.view.window?.makeKey()
            NSApp.activate()
        }
    }

    /// Menüleisten-Symbol macht einen kurzen Hüpfer, wenn eine Blase startet.
    private func bounceStatusIcon() {
        guard let button = statusItem?.button,
              !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return }
        button.wantsLayer = true
        guard let layer = button.layer else { return }
        let hop = CAKeyframeAnimation(keyPath: "transform.translation.y")
        let up: CGFloat = layer.isGeometryFlipped ? -3.5 : 3.5
        hop.values = [0, up, 0, up * 0.35, 0]
        hop.keyTimes = [0, 0.3, 0.6, 0.8, 1]
        hop.duration = 0.45
        hop.timingFunctions = [CAMediaTimingFunction(name: .easeOut), CAMediaTimingFunction(name: .easeIn),
                               CAMediaTimingFunction(name: .easeOut), CAMediaTimingFunction(name: .easeIn)]
        layer.add(hop, forKey: "hop")
    }

    // MARK: - Hardware-Überwachung

    private func startMonitors() {
        let power = PowerMonitor(center: center)
        power.start()
        powerMonitor = power

        let usb = USBMonitor(center: center)
        usb.start()
        usbMonitor = usb

        let volumes = VolumeMonitor(center: center)
        volumes.start()
        volumeMonitor = volumes

        let audio = AudioMonitor(center: center)
        audio.start()
        audioMonitor = audio

        let displays = DisplayMonitor(center: center)
        displays.start()
        displayMonitor = displays

        let bluetooth = BluetoothMonitor(center: center)
        bluetoothMonitor = bluetooth
        if settings.bluetoothEnabled { bluetooth.start() }
        // Bluetooth-Schalter in den Einstellungen sofort anwenden
        settingsObserver = settings.$bluetoothEnabled.dropFirst().sink { [weak self] enabled in
            if enabled { self?.bluetoothMonitor?.start() } else { self?.bluetoothMonitor?.stop() }
        }
    }

    @objc private func didWake(_ note: Notification) {
        // Geräte melden sich nach dem Aufwachen neu an – keine Blasenflut.
        center.suppress(for: 6)
    }
}
