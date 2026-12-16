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
    private let statusMenu = NSMenu()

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
        menu.addItem(withTitle: tr("PlugPop beenden", "Quit PlugPop"),
                     action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appItem.submenu = menu
        main.addItem(appItem)
        NSApp.mainMenu = main
    }

    @objc private func testOpenSettings() { settingsWindow?.show() }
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
            self?.statusItem?.button?.performClick(nil)
        }
    }

    // MARK: - Menüleiste

    /// Echtes macOS-Menü statt SwiftUI-Popover: öffnet ohne Verzögerung, sieht aus wie
    /// bei Apple, und die Vorschau ist ein Untermenü – nichts anderes wird ausgeblendet.
    private func setupStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = item.button {
            let image = NSImage(systemSymbolName: "bubbles.and.sparkles.fill", accessibilityDescription: "PlugPop")
                ?? NSImage(systemSymbolName: "circle.circle", accessibilityDescription: "PlugPop")
            image?.isTemplate = true
            button.image = image
        }
        let onTest: (TestKind) -> Void = { [weak self] kind in
            for event in kind.events { self?.center.post(event, force: true) }
        }
        settingsWindow = SettingsWindowController(settings: settings, onTest: onTest)
        _ = Updater.shared   // startet die automatische Update-Prüfung, falls eingerichtet

        statusMenu.delegate = self
        statusMenu.autoenablesItems = false
        item.menu = statusMenu
        statusItem = item
        rebuildMenu()
    }

    private func rebuildMenu() {
        let menu = statusMenu
        menu.removeAllItems()

        let corner = settings.position.label.lowercased()
        let header = NSMenuItem(title: "", action: nil, keyEquivalent: "")
        let title = NSMutableAttributedString(string: "PlugPop\n", attributes: [
            .font: NSFont.systemFont(ofSize: 13, weight: .bold)])
        title.append(NSAttributedString(string: tr("Aktiv – Blasen erscheinen \(corner)", "Active – bubbles appear \(corner)"),
                                        attributes: [.font: NSFont.systemFont(ofSize: 11),
                                                     .foregroundColor: NSColor.secondaryLabelColor]))
        header.attributedTitle = title
        let icon = NSApp.applicationIconImage?.copy() as? NSImage
        icon?.size = NSSize(width: 28, height: 28)
        header.image = icon
        header.isEnabled = false
        menu.addItem(header)
        menu.addItem(.separator())

        // Vorschau als Untermenü mit allen Gerätearten
        let preview = NSMenuItem(title: tr("Vorschau", "Preview"), action: nil, keyEquivalent: "")
        preview.image = NSImage(systemSymbolName: "sparkles", accessibilityDescription: nil)
        let sub = NSMenu()
        for (i, kind) in TestKind.allCases.enumerated() {
            let entry = NSMenuItem(title: kind.label, action: #selector(previewBubble(_:)), keyEquivalent: "")
            entry.tag = i
            entry.target = self
            entry.image = NSImage(systemSymbolName: SymbolCatalog.resolve(kind.symbol), accessibilityDescription: nil)
            sub.addItem(entry)
        }
        preview.submenu = sub
        menu.addItem(preview)

        let login = NSMenuItem(title: tr("Bei Anmeldung starten", "Launch at Login"),
                               action: #selector(toggleLogin), keyEquivalent: "")
        login.target = self
        login.state = settings.launchAtLogin ? .on : .off
        menu.addItem(login)
        menu.addItem(.separator())

        let prefs = NSMenuItem(title: tr("Einstellungen …", "Settings…"), action: #selector(openSettings), keyEquivalent: ",")
        prefs.target = self
        prefs.image = NSImage(systemSymbolName: "gearshape", accessibilityDescription: nil)
        menu.addItem(prefs)
        if Updater.shared.isAvailable {
            let upd = NSMenuItem(title: tr("Nach Updates suchen …", "Check for Updates…"),
                                 action: #selector(checkUpdates), keyEquivalent: "")
            upd.target = self
            upd.image = NSImage(systemSymbolName: "arrow.triangle.2.circlepath", accessibilityDescription: nil)
            menu.addItem(upd)
        }
        menu.addItem(.separator())
        let quit = NSMenuItem(title: tr("PlugPop beenden", "Quit PlugPop"),
                              action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        quit.image = NSImage(systemSymbolName: "power", accessibilityDescription: nil)
        menu.addItem(quit)
    }

    @objc private func previewBubble(_ sender: NSMenuItem) {
        for event in TestKind.allCases[sender.tag].events { center.post(event, force: true) }
    }
    @objc private func toggleLogin() { settings.launchAtLogin.toggle() }
    @objc private func openSettings() { settingsWindow?.show() }
    @objc private func checkUpdates() { Updater.shared.checkForUpdates() }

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

extension AppDelegate: NSMenuDelegate {
    /// Kurz vor dem Öffnen: Häkchen und Position aktuell halten.
    func menuNeedsUpdate(_ menu: NSMenu) {
        if menu === statusMenu { rebuildMenu() }
    }
}
