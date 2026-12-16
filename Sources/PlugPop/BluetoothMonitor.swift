import AppKit
import IOBluetooth

/// Bluetooth-Geräte (AirPods, Magic Mouse/Keyboard, Controller, Lautsprecher …).
/// Der Name ist der, den der Besitzer vergeben hat, z. B. „AirPods Pro von Alex“.
/// macOS fragt beim ersten Start einmal nach der Bluetooth-Erlaubnis.
@MainActor
final class BluetoothMonitor: NSObject {
    private let center: EventCenter
    private var connectNote: IOBluetoothUserNotification?
    private var disconnectNotes: [String: IOBluetoothUserNotification] = [:]
    private var startedAt = Date()

    init(center: EventCenter) {
        self.center = center
        super.init()
    }

    func start() {
        guard connectNote == nil else { return }
        startedAt = Date()
        connectNote = IOBluetoothDevice.register(forConnectNotifications: self,
                                                 selector: #selector(connected(_:device:)))
    }

    func stop() {
        connectNote?.unregister()
        connectNote = nil
        disconnectNotes.values.forEach { $0.unregister() }
        disconnectNotes.removeAll()
    }

    @objc private func connected(_ note: IOBluetoothUserNotification, device: IOBluetoothDevice) {
        let address = device.addressString ?? device.nameOrAddress ?? "?"
        if disconnectNotes[address] == nil {
            disconnectNotes[address] = device.register(forDisconnectNotification: self,
                                                       selector: #selector(disconnected(_:device:)))
        }
        // Beim Start meldet macOS alle schon verbundenen Geräte – die nicht zeigen.
        if Date().timeIntervalSince(startedAt) < 3 { return }
        center.post(Self.event(for: device, address: address), window: 5)
    }

    @objc private func disconnected(_ note: IOBluetoothUserNotification, device: IOBluetoothDevice) {
        let address = device.addressString ?? device.nameOrAddress ?? "?"
        note.unregister()
        disconnectNotes[address] = nil
        guard AppSettings.shared.showDisconnects else { return }
        center.post(Self.event(for: device, address: address)
                        .disconnected(subtitle: tr("Bluetooth getrennt", "Bluetooth disconnected")), window: 5)
    }

    private static func event(for device: IOBluetoothDevice, address: String) -> BubbleEvent {
        let name = device.name ?? device.nameOrAddress ?? "Bluetooth"
        let lower = name.lowercased()
        let (category, symbol) = classify(device, lower: lower)
        return BubbleEvent(category: category, title: name,
                           subtitle: tr("Bluetooth verbunden", "Bluetooth connected"),
                           key: "bt-\(address)", symbol: symbol)
    }

    /// Erst nach Name (zuverlässig bei Apple-Geräten), dann nach Bluetooth-Geräteklasse.
    private static func classify(_ device: IOBluetoothDevice, lower: String) -> (BubbleCategory, String?) {
        if lower.contains("airpods max") { return (.headphones, "airpodsmax") }
        if lower.contains("airpods pro") { return (.headphones, "airpodspro") }
        if lower.contains("airpods") { return (.headphones, "airpods") }
        if lower.contains("beats") { return (.headphones, "beats.headphones") }
        if lower.contains("homepod") { return (.audio, "homepod.fill") }

        let byName = DeviceClassifier.classify(.init(name: lower, vendor: "", deviceClass: 0, vendorID: 0, interfaces: []))
        if byName != .generic && byName != .storage { return (byName, nil) }

        let major = Int(device.deviceClassMajor)
        let minor = Int(device.deviceClassMinor)
        switch major {
        case 0x04:   // Audio/Video
            if minor == 0x05 || minor == 0x0A { return (.audio, "hifispeaker.fill") }   // Lautsprecher
            return (.headphones, nil)
        case 0x05:   // Peripherie
            switch minor & 0x30 {
            case 0x10, 0x30: return (.keyboard, nil)
            case 0x20: return (.mouse, nil)
            default: break
            }
            if (minor & 0x0F) == 0x01 || (minor & 0x0F) == 0x02 { return (.gamepad, nil) }
            if (minor & 0x0F) == 0x05 { return (.drawingTablet, nil) }
            return (.generic, "dot.radiowaves.left.and.right")
        case 0x02:   // Telefon
            return (.iPhone, nil)
        case 0x07:   // Wearable (z. B. Uhr)
            return (.appleWatch, nil)
        default:
            return (.generic, "dot.radiowaves.left.and.right")
        }
    }
}
