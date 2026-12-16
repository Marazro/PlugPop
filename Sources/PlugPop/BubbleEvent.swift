import AppKit
import SwiftUI

/// Gerätekategorie → Symbol, Farbe, Standardname.
enum BubbleCategory: String {
    case power, storage, sdCard, headphones, keyboard, mouse, gamepad, audio, microphone
    case hub, dock, display, camera, capture, iPhone, iPad, appleWatch, network, printer
    case securityKey, midi, drawingTablet, streamDeck, eGPU, receiver, flashDrive, generic

    var symbol: String {
        switch self {
        case .power: return "bolt.fill"
        case .storage: return "externaldrive.fill"
        case .sdCard: return "sdcard.fill"
        case .headphones: return "headphones"
        case .keyboard: return "keyboard.fill"
        case .mouse: return "computermouse.fill"
        case .gamepad: return "gamecontroller.fill"
        case .audio: return "waveform"
        case .microphone: return "mic.fill"
        case .hub: return "rectangle.connected.to.line.below"
        case .dock: return "dock.rectangle"
        case .display: return "display"
        case .camera: return "web.camera.fill"
        case .capture: return "video.fill"
        case .iPhone: return "iphone"
        case .iPad: return "ipad"
        case .appleWatch: return "applewatch"
        case .network: return "network"
        case .printer: return "printer.fill"
        case .securityKey: return "key.fill"
        case .midi: return "pianokeys"
        case .drawingTablet: return "pencil.and.scribble"
        case .streamDeck: return "square.grid.3x3.fill"
        case .eGPU: return "cpu.fill"
        case .receiver: return "antenna.radiowaves.left.and.right"
        case .flashDrive: return "externaldrive.fill"
        case .generic: return "cable.connector"
        }
    }

    var tint: Color {
        switch self {
        case .power: return Color(red: 0.20, green: 0.78, blue: 0.35)
        case .storage, .sdCard: return Color(red: 1.00, green: 0.58, blue: 0.00)
        case .headphones: return Color(red: 1.00, green: 0.22, blue: 0.37)
        case .keyboard: return Color(red: 0.00, green: 0.48, blue: 1.00)
        case .mouse: return Color(red: 0.19, green: 0.69, blue: 0.78)
        case .gamepad: return Color(red: 0.35, green: 0.34, blue: 0.84)
        case .audio, .microphone, .midi: return Color(red: 0.69, green: 0.32, blue: 0.87)
        case .hub, .dock: return Color(red: 0.56, green: 0.56, blue: 0.58)
        case .display: return Color(red: 0.30, green: 0.55, blue: 0.95)
        case .camera, .capture: return Color(red: 0.20, green: 0.68, blue: 0.90)
        case .iPhone, .iPad, .appleWatch: return Color(red: 0.45, green: 0.45, blue: 0.50)
        case .network: return Color(red: 0.00, green: 0.78, blue: 0.75)
        case .printer: return Color(red: 0.64, green: 0.52, blue: 0.37)
        case .securityKey: return Color(red: 0.95, green: 0.75, blue: 0.10)
        case .drawingTablet, .streamDeck: return Color(red: 0.90, green: 0.45, blue: 0.20)
        case .eGPU: return Color(red: 0.40, green: 0.80, blue: 0.40)
        case .receiver: return Color(red: 0.19, green: 0.69, blue: 0.78)
        case .flashDrive: return Color(red: 1.00, green: 0.58, blue: 0.00)
        case .generic: return Color(red: 0.00, green: 0.48, blue: 1.00)
        }
    }

    var label: String {
        switch self {
        case .power: return tr("Strom", "Power")
        case .storage: return tr("Externer Speicher", "External drive")
        case .sdCard: return tr("Speicherkarte", "Memory card")
        case .headphones: return tr("Kopfhörer", "Headphones")
        case .keyboard: return tr("Tastatur", "Keyboard")
        case .mouse: return tr("Maus", "Mouse")
        case .gamepad: return tr("Gamecontroller", "Game controller")
        case .audio: return tr("Audio-Interface", "Audio interface")
        case .microphone: return tr("Mikrofon", "Microphone")
        case .hub: return tr("USB-Hub", "USB hub")
        case .dock: return tr("Dock", "Dock")
        case .display: return tr("Bildschirm", "Display")
        case .camera: return tr("Kamera", "Camera")
        case .capture: return tr("Capture-Karte", "Capture card")
        case .iPhone: return "iPhone"
        case .iPad: return "iPad"
        case .appleWatch: return "Apple Watch"
        case .network: return tr("Ethernet-Adapter", "Ethernet adapter")
        case .printer: return tr("Drucker", "Printer")
        case .securityKey: return tr("Sicherheitsschlüssel", "Security key")
        case .midi: return tr("MIDI-Keyboard", "MIDI keyboard")
        case .drawingTablet: return tr("Grafiktablett", "Drawing tablet")
        case .streamDeck: return "Stream Deck"
        case .eGPU: return tr("Externe Grafikkarte", "External GPU")
        case .receiver: return tr("Funkempfänger", "Wireless receiver")
        case .flashDrive: return tr("USB-Stick", "USB flash drive")
        case .generic: return tr("USB-Gerät", "USB device")
        }
    }
}

/// Ein Ereignis, das als Blase angezeigt wird.
struct BubbleEvent: Identifiable, Equatable {
    let id = UUID()
    var category: BubbleCategory
    var symbol: String
    var title: String
    var subtitle: String?
    var tint: Color
    /// Gleicher Schlüssel innerhalb kurzer Zeit → nur eine Blase.
    var dedupeKey: String
    /// Kleinere, blassere Blase für „getrennt“
    var isDisconnect = false
    /// Eingehängtes Laufwerk: Klick öffnet es im Finder, Rechtsklick wirft es aus.
    var volumeURL: URL?

    init(category: BubbleCategory, title: String, subtitle: String?, key: String, symbol: String? = nil) {
        self.category = category
        self.symbol = symbol ?? category.symbol
        // Kurz halten, damit alles in die Blase passt
        self.title = DeviceClassifier.shortName(title, fallback: category.label, maxLength: 26)
        self.subtitle = subtitle.map { DeviceClassifier.shortName($0, fallback: "", maxLength: 26) }
        self.tint = category.tint
        self.dedupeKey = key
    }

    /// Dieselbe Blase als „getrennt“-Variante.
    func disconnected(subtitle: String = tr("Getrennt", "Disconnected")) -> BubbleEvent {
        var e = BubbleEvent(category: category, title: title, subtitle: subtitle,
                            key: "off-" + dedupeKey, symbol: symbol)
        e.isDisconnect = true
        return e
    }
}

/// Fällt auf ein sicheres Symbol zurück, falls ein SF Symbol auf dem System fehlt.
enum SymbolCatalog {
    /// Merkt sich das Ergebnis: das Nachschlagen eines SF Symbols lädt ein Bild und
    /// wurde sonst bei jedem Neuzeichnen (bis zu 60× pro Sekunde je Blase) wiederholt.
    nonisolated(unsafe) private static var cache: [String: String] = [:]

    static func resolve(_ name: String) -> String {
        if let hit = cache[name] { return hit }
        let result = NSImage(systemSymbolName: name, accessibilityDescription: nil) != nil ? name : "cable.connector"
        cache[name] = result
        return result
    }
}

/// Testereignisse für die Vorschau-Buttons.
enum TestKind: String, CaseIterable, Identifiable {
    case ssd, magsafe, headphones, keyboard, iPhone, airpods, display, dock
    var id: String { rawValue }

    var label: String {
        switch self {
        case .ssd: return "SSD"
        case .magsafe: return "MagSafe"
        case .headphones: return tr("Kopfhörer", "Headphones")
        case .keyboard: return tr("Tastatur", "Keyboard")
        case .iPhone: return "iPhone"
        case .airpods: return "AirPods"
        case .display: return tr("Bildschirm", "Display")
        case .dock: return tr("Dock", "Dock")
        }
    }

    var symbol: String {
        switch self {
        case .ssd: return BubbleCategory.storage.symbol
        case .magsafe: return BubbleCategory.power.symbol
        case .headphones: return BubbleCategory.headphones.symbol
        case .keyboard: return BubbleCategory.keyboard.symbol
        case .iPhone: return BubbleCategory.iPhone.symbol
        case .airpods: return "airpodspro"
        case .display: return BubbleCategory.display.symbol
        case .dock: return BubbleCategory.dock.symbol
        }
    }

    /// Mehrere Ereignisse auf einmal (Dock-Test), sonst eins.
    @MainActor
    var events: [BubbleEvent] {
        guard self == .dock else { return [event] }
        return [
            BubbleEvent(category: .dock, title: "CalDigit TS4", subtitle: "Thunderbolt Dock", key: "test-dock"),
            BubbleEvent(category: .network, title: tr("Ethernet-Adapter", "Ethernet adapter"), subtitle: "2.5 Gbit/s", key: "test-eth"),
            BubbleEvent(category: .keyboard, title: "Keychron Q1", subtitle: tr("Tastatur", "Keyboard"), key: "test-kbd2"),
            BubbleEvent(category: .mouse, title: "Razer DeathAdder V3", subtitle: tr("Maus", "Mouse"), key: "test-mouse"),
            BubbleEvent(category: .audio, title: "Focusrite Scarlett 2i2", subtitle: "Audio-Interface", key: "test-audio"),
            BubbleEvent(category: .camera, title: "Logitech Brio", subtitle: tr("Kamera", "Camera"), key: "test-cam"),
        ]
    }

    @MainActor
    var event: BubbleEvent {
        switch self {
        case .ssd:
            return BubbleEvent(category: .storage, title: "Samsung T7 Shield", subtitle: "1 TB · USB-C", key: "test-ssd")
        case .magsafe:
            let battery = PowerMonitor.batteryText().map { tr("Akku", "Battery") + " \($0)" } ?? tr("lädt", "charging")
            return BubbleEvent(category: .power, title: tr("MagSafe verbunden", "MagSafe connected"),
                               subtitle: "70 W · \(battery)", key: "test-power")
        case .headphones:
            return BubbleEvent(category: .headphones, title: tr("Kopfhörer", "Headphones"),
                               subtitle: tr("Klinke · 3,5 mm", "3.5 mm jack"), key: "test-jack")
        case .keyboard:
            return BubbleEvent(category: .keyboard, title: "Magic Keyboard",
                               subtitle: tr("Tastatur · USB-C", "Keyboard · USB-C"), key: "test-kbd")
        case .iPhone:
            return AppleDevices.shared.sampleEvent()
        case .display:
            return BubbleEvent(category: .display, title: "Studio Display",
                               subtitle: "5120 × 2880 · Thunderbolt", key: "test-display")
        case .dock:
            return BubbleEvent(category: .dock, title: "CalDigit TS4", subtitle: "Thunderbolt Dock", key: "test-dock")
        case .airpods:
            let first = NSFullUserName().split(separator: " ").first.map(String.init) ?? NSUserName()
            return BubbleEvent(category: .headphones,
                               title: tr("AirPods Pro von \(first)", "\(first)’s AirPods Pro"),
                               subtitle: tr("Bluetooth verbunden", "Bluetooth connected"),
                               key: "test-airpods", symbol: "airpodspro")
        }
    }
}
