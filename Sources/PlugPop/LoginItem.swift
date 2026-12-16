import AppKit
import ServiceManagement

/// „Bei Anmeldung starten“ – drei Wege, der erste, der klappt, gewinnt:
/// 1. Apples SMAppService (braucht eigentlich eine Developer-ID-Signatur)
/// 2. ein LaunchAgent in ~/Library/LaunchAgents (`open -b app.plugpop.PlugPop`)
/// 3. ein klassisches Anmeldeobjekt über „System Events“ (fragt einmal um Erlaubnis)
/// Ob es geklappt hat, wird danach echt geprüft, und ein Fehler steht unter dem Schalter.
@MainActor
enum LoginItem {
    private static let label = "app.plugpop.PlugPop.launcher"
    private static let viaEventsKey = "loginViaSystemEvents"
    private(set) static var lastError: String?

    private static var agentURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/LaunchAgents/\(label).plist")
    }

    private static var agentInstalled: Bool {
        FileManager.default.fileExists(atPath: agentURL.path)
    }

    private static var viaSystemEvents: Bool {
        get { UserDefaults.standard.bool(forKey: viaEventsKey) }
        set { UserDefaults.standard.set(newValue, forKey: viaEventsKey) }
    }

    static var isEnabled: Bool {
        SMAppService.mainApp.status == .enabled || agentInstalled || viaSystemEvents
    }

    static var hint: String? {
        if !Installer.isInApplications {
            return tr("Funktioniert erst, wenn PlugPop im Ordner Programme liegt.",
                      "Works once PlugPop is in the Applications folder.")
        }
        return lastError
    }

    /// Gibt den tatsächlichen Status nach dem Umschalten zurück.
    static func setEnabled(_ enabled: Bool) -> Bool {
        lastError = nil
        if enabled {
            guard Installer.isInApplications else {
                Installer.offerMove(force: true)
                return false
            }
            // 1. Apple-Weg
            do { try SMAppService.mainApp.register() } catch { NSLog("PlugPop – SMAppService: \(error)") }
            if SMAppService.mainApp.status == .enabled { return true }
            try? SMAppService.mainApp.unregister()
            // 2. LaunchAgent
            if let error = writeAgent() {
                NSLog("PlugPop – LaunchAgent: \(error)")
                // 3. System Events
                if let error2 = addSystemEventsItem() {
                    lastError = tr("Konnte nicht eingetragen werden: ", "Couldn't be added: ") + error2
                        + "\n" + error
                    return false
                }
                viaSystemEvents = true
            }
            return true
        } else {
            try? SMAppService.mainApp.unregister()
            try? FileManager.default.removeItem(at: agentURL)
            if viaSystemEvents {
                _ = runScript("tell application \"System Events\" to delete (every login item whose name is \"PlugPop\")")
                viaSystemEvents = false
            }
            return isEnabled
        }
    }

    /// nil = geklappt, sonst Fehlertext
    private static func writeAgent() -> String? {
        let plist: [String: Any] = [
            "Label": label,
            "ProgramArguments": ["/usr/bin/open", "-b", Bundle.main.bundleIdentifier ?? "app.plugpop.PlugPop"],
            "RunAtLoad": true,
            "ProcessType": "Interactive",
        ]
        do {
            try FileManager.default.createDirectory(at: agentURL.deletingLastPathComponent(),
                                                    withIntermediateDirectories: true)
            let data = try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
            try data.write(to: agentURL, options: .atomic)
            return agentInstalled ? nil : "LaunchAgent fehlt nach dem Schreiben"
        } catch {
            return error.localizedDescription
        }
    }

    private static func addSystemEventsItem() -> String? {
        let path = Bundle.main.bundlePath.replacingOccurrences(of: "\"", with: "\\\"")
        return runScript("tell application \"System Events\" to make login item at end with properties {path:\"\(path)\", hidden:false}")
    }

    private static func runScript(_ source: String) -> String? {
        var err: NSDictionary?
        NSAppleScript(source: source)?.executeAndReturnError(&err)
        return err.map { ($0[NSAppleScript.errorMessage] as? String) ?? "AppleScript" }
    }
}

/// Prüft beim Start, ob PlugPop im Programme-Ordner liegt, und bietet sonst an,
/// sich selbst dorthin zu verschieben (wie viele Mac-Apps). Aus dem DMG gestartet
/// würde die App sonst nur einmal laufen und nach dem Auswerfen fehlen.
@MainActor
enum Installer {
    static var isInApplications: Bool {
        let path = Bundle.main.bundleURL.resolvingSymlinksInPath().path
        return path.hasPrefix("/Applications/")
            || path.hasPrefix(FileManager.default.homeDirectoryForCurrentUser.path + "/Applications/")
    }

    private static let askedKey = "didAskMoveToApplications"

    static func offerMove(force: Bool = false) {
        #if PLUGPOP_TEST
        if !force { return }   // Testversion läuft absichtlich aus build-test
        #endif
        guard !isInApplications else { return }
        let fromDMG = Bundle.main.bundlePath.hasPrefix("/Volumes/")
        // Aus dem Build-Ordner nur einmal fragen, aus dem DMG immer
        if !force && !fromDMG && UserDefaults.standard.bool(forKey: askedKey) { return }
        UserDefaults.standard.set(true, forKey: askedKey)

        NSApp.activate()
        let alert = NSAlert()
        alert.icon = NSApp.applicationIconImage
        alert.messageText = tr("PlugPop in den Programme-Ordner verschieben?",
                               "Move PlugPop to the Applications folder?")
        alert.informativeText = fromDMG
            ? tr("Du startest PlugPop direkt aus dem DMG. So läuft es nur, bis du das DMG auswirfst, und „Bei Anmeldung starten“ funktioniert nicht.",
                 "You're running PlugPop from the disk image. It only works until you eject it, and Launch at Login won't work.")
            : tr("Damit PlugPop dauerhaft installiert ist und bei der Anmeldung starten kann, sollte es im Programme-Ordner liegen.",
                 "To stay installed and launch at login, PlugPop should live in the Applications folder.")
        alert.addButton(withTitle: tr("Verschieben", "Move"))
        alert.addButton(withTitle: tr("Nicht jetzt", "Not Now"))
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        moveAndRelaunch(fromDMG: fromDMG)
    }

    private static func moveAndRelaunch(fromDMG: Bool) {
        let fm = FileManager.default
        let source = Bundle.main.bundleURL
        let target = URL(fileURLWithPath: "/Applications").appendingPathComponent(source.lastPathComponent)
        do {
            // Ältere Version in den Papierkorb (nicht endgültig löschen)
            if fm.fileExists(atPath: target.path) {
                try fm.trashItem(at: target, resultingItemURL: nil)
            }
            try fm.copyItem(at: source, to: target)
            // Original aus dem Build-Ordner entfernen wir nicht; das DMG bleibt ohnehin unberührt.
        } catch {
            let fail = NSAlert()
            fail.messageText = tr("Verschieben hat nicht geklappt", "Couldn't move PlugPop")
            fail.informativeText = tr("Zieh PlugPop bitte selbst in den Programme-Ordner.\n\n",
                                      "Please drag PlugPop to the Applications folder yourself.\n\n")
                + error.localizedDescription
            fail.runModal()
            return
        }
        // Neue Kopie starten, diese beenden. Aus dem DMG: danach auswerfen.
        let volume = fromDMG ? source.deletingLastPathComponent().path : nil
        let script = "sleep 1; /usr/bin/open \"\(target.path)\""
            + (volume.map { "; /usr/bin/hdiutil detach \"\($0)\" -quiet" } ?? "")
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/bin/sh")
        task.arguments = ["-c", script]
        try? task.run()
        NSApp.terminate(nil)
    }
}
