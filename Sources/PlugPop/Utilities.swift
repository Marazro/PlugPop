import Foundation

/// Führt `work` nach `delay` Sekunden auf dem Main Actor aus.
func after(_ delay: TimeInterval, _ work: @escaping @MainActor @Sendable () -> Void) {
    DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
        MainActor.assumeIsolated { work() }
    }
}

/// Sprache: Deutsch, wenn die bevorzugte Systemsprache Deutsch ist, sonst Englisch.
enum L10n {
    static let isGerman: Bool = {
        let first = Locale.preferredLanguages.first ?? Locale.current.identifier
        return first.lowercased().hasPrefix("de")
    }()
}

/// Gibt je nach Systemsprache den deutschen oder englischen Text zurück.
func tr(_ de: String, _ en: String) -> String {
    L10n.isGerman ? de : en
}
