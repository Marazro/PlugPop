// PlugPop – Einstiegspunkt. Startet die App als reine Menüleisten-App (kein Dock-Icon).
import AppKit

MainActor.assumeIsolated {
    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate
    #if PLUGPOP_TEST
    app.setActivationPolicy(.regular)   // Testversion: mit Dock-Symbol
    #else
    app.setActivationPolicy(.accessory)
    #endif
    app.run()
}
