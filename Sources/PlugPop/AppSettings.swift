import Foundation
import CoreGraphics

enum BubbleCorner: String, CaseIterable, Identifiable {
    case left, right
    var id: String { rawValue }
    var label: String { self == .left ? tr("Unten links", "Bottom left") : tr("Unten rechts", "Bottom right") }
}

/// Text in der Blase oder Symbol in der Blase mit Namens-Etikett darunter.
enum BubbleStyle: String, CaseIterable, Identifiable {
    case inside, label
    var id: String { rawValue }
    var label: String { self == .inside ? tr("Text in der Blase", "Text inside") : tr("Etikett unter der Blase", "Label below") }
}

/// Blasengröße in vier Stufen.
enum BubbleSize: String, CaseIterable, Identifiable {
    case small, medium, large, extraLarge
    var id: String { rawValue }
    var label: String {
        switch self {
        case .small: return tr("Klein", "Small")
        case .medium: return tr("Mittel", "Medium")
        case .large: return tr("Groß", "Large")
        case .extraLarge: return tr("Sehr groß", "Extra large")
        }
    }
    /// Faktor gegenüber der Standardgröße (116 pt)
    var factor: CGFloat {
        switch self {
        case .small: return 0.8
        case .medium: return 1.0
        case .large: return 1.22
        case .extraLarge: return 1.48
        }
    }
}

/// Persistente Einstellungen (UserDefaults).
@MainActor
final class AppSettings: ObservableObject {
    static let shared = AppSettings()

    private enum Keys {
        static let position = "position"
        static let duration = "duration"
        static let sound = "soundEnabled"
        static let haptic = "hapticEnabled"
        static let hideFullscreen = "hideInFullscreen"
        static let disconnects = "showDisconnects"
        static let bluetooth = "bluetoothEnabled"
        static let onboarded = "didOnboard"
        static let style = "bubbleStyle"
        static let size = "bubbleSize"
        static let loginOffered = "loginOffered"
    }

    @Published var position: BubbleCorner {
        didSet { UserDefaults.standard.set(position.rawValue, forKey: Keys.position) }
    }
    @Published var duration: Double {
        didSet { UserDefaults.standard.set(duration, forKey: Keys.duration) }
    }
    @Published var soundEnabled: Bool {
        didSet { UserDefaults.standard.set(soundEnabled, forKey: Keys.sound) }
    }
    @Published var hapticEnabled: Bool {
        didSet { UserDefaults.standard.set(hapticEnabled, forKey: Keys.haptic) }
    }
    /// Keine Blasen, solange eine App im Vollbild läuft (Präsentationen, Filme, Spiele).
    @Published var hideInFullscreen: Bool {
        didSet { UserDefaults.standard.set(hideInFullscreen, forKey: Keys.hideFullscreen) }
    }
    /// Kleine Blase beim Abstecken.
    @Published var showDisconnects: Bool {
        didSet { UserDefaults.standard.set(showDisconnects, forKey: Keys.disconnects) }
    }
    @Published var bluetoothEnabled: Bool {
        didSet { UserDefaults.standard.set(bluetoothEnabled, forKey: Keys.bluetooth) }
    }
    @Published var bubbleStyle: BubbleStyle {
        didSet { UserDefaults.standard.set(bubbleStyle.rawValue, forKey: Keys.style) }
    }
    @Published var bubbleSize: BubbleSize {
        didSet { UserDefaults.standard.set(bubbleSize.rawValue, forKey: Keys.size) }
    }
    /// Hinweis „Bei Anmeldung starten?“ im Menü wurde beantwortet oder weggeklickt.
    @Published var loginOffered: Bool {
        didSet { UserDefaults.standard.set(loginOffered, forKey: Keys.loginOffered) }
    }
    var didOnboard: Bool {
        get { UserDefaults.standard.bool(forKey: Keys.onboarded) }
        set { UserDefaults.standard.set(newValue, forKey: Keys.onboarded) }
    }

    /// „Bei Anmeldung starten“ – hier statt @State, denn @State ist im neuen SDK ein Makro,
    /// das ohne Xcode (nur Command Line Tools) nicht kompiliert.
    @Published var launchAtLogin: Bool {
        didSet {
            guard !isSyncingLogin, launchAtLogin != oldValue else { return }
            isSyncingLogin = true
            let actual = LoginItem.setEnabled(launchAtLogin)
            if actual != launchAtLogin { launchAtLogin = actual }
            loginHint = LoginItem.hint
            isSyncingLogin = false
        }
    }
    @Published var loginHint: String?
    private var isSyncingLogin = false

    private init() {
        let d = UserDefaults.standard
        d.register(defaults: [
            Keys.position: BubbleCorner.left.rawValue,
            Keys.duration: 2.5,
            Keys.sound: true,
            Keys.haptic: true,
            Keys.hideFullscreen: true,
            Keys.disconnects: true,
            Keys.bluetooth: true,
        ])
        position = BubbleCorner(rawValue: d.string(forKey: Keys.position) ?? "") ?? .left
        duration = min(max(d.double(forKey: Keys.duration), 1.0), 10.0)
        soundEnabled = d.bool(forKey: Keys.sound)
        hapticEnabled = d.bool(forKey: Keys.haptic)
        hideInFullscreen = d.bool(forKey: Keys.hideFullscreen)
        showDisconnects = d.bool(forKey: Keys.disconnects)
        bluetoothEnabled = d.bool(forKey: Keys.bluetooth)
        bubbleStyle = BubbleStyle(rawValue: d.string(forKey: Keys.style) ?? "") ?? .inside
        bubbleSize = BubbleSize(rawValue: d.string(forKey: Keys.size) ?? "") ?? .medium
        loginOffered = d.bool(forKey: Keys.loginOffered)
        launchAtLogin = LoginItem.isEnabled
        loginHint = LoginItem.hint
    }
}
