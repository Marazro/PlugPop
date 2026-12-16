import AppKit
#if canImport(Sparkle)
import Sparkle
#endif

/// Automatische Updates über Sparkle (Standard für Mac-Apps außerhalb des App Stores).
/// Aktiv nur, wenn beim Bauen eine Update-Adresse (SUFeedURL) eingetragen wurde –
/// siehe `updates.env` und die Vault-Notiz. Sonst ist alles ausgeblendet.
@MainActor
final class Updater: ObservableObject {
    static let shared = Updater()

    let isAvailable: Bool
    #if canImport(Sparkle)
    private var controller: SPUStandardUpdaterController?
    #endif

    private init() {
        let feed = (Bundle.main.object(forInfoDictionaryKey: "SUFeedURL") as? String) ?? ""
        #if canImport(Sparkle)
        if !feed.isEmpty {
            controller = SPUStandardUpdaterController(startingUpdater: true,
                                                      updaterDelegate: nil, userDriverDelegate: nil)
            isAvailable = true
        } else {
            isAvailable = false
        }
        #else
        isAvailable = false
        #endif
    }

    func checkForUpdates() {
        NSApp.activate()
        #if canImport(Sparkle)
        controller?.checkForUpdates(nil)
        #endif
    }

    var automaticChecks: Bool {
        get {
            #if canImport(Sparkle)
            return controller?.updater.automaticallyChecksForUpdates ?? false
            #else
            return false
            #endif
        }
        set {
            objectWillChange.send()
            #if canImport(Sparkle)
            controller?.updater.automaticallyChecksForUpdates = newValue
            #endif
        }
    }

    static var versionString: String {
        let info = Bundle.main.infoDictionary
        return (info?["CFBundleShortVersionString"] as? String) ?? "–"
    }
}
