import Foundation
import IOKit.ps

/// Erkennt den Wechsel Akku → externe Stromversorgung (MagSafe / USB-C) über IOPowerSources.
@MainActor
final class PowerMonitor {
    private let center: EventCenter
    private var source: CFRunLoopSource?
    private var wasOnExternalPower = false

    init(center: EventCenter) {
        self.center = center
    }

    func start() {
        wasOnExternalPower = Self.isOnExternalPower()
        let context = Unmanaged.passUnretained(self).toOpaque()
        // Nur benachrichtigen, wenn zwischen Netzteil und Akku gewechselt wird – nicht bei
        // jeder Änderung des Akkustands (spart viele unnötige Aufwachvorgänge).
        guard let src = IOPSCreateLimitedPowerNotification({ ctx in
            guard let ctx else { return }
            MainActor.assumeIsolated {
                Unmanaged<PowerMonitor>.fromOpaque(ctx).takeUnretainedValue().powerSourcesChanged()
            }
        }, context)?.takeRetainedValue() else { return }
        source = src
        CFRunLoopAddSource(CFRunLoopGetMain(), src, .commonModes)
    }

    private func powerSourcesChanged() {
        let onExternal = Self.isOnExternalPower()
        defer { wasOnExternalPower = onExternal }
        if !onExternal, wasOnExternalPower, AppSettings.shared.showDisconnects {
            let battery = Self.batteryText().map { tr("Akku", "Battery") + " \($0)" } ?? tr("Akku", "Battery")
            var event = BubbleEvent(category: .power, title: tr("Ladekabel getrennt", "Charger disconnected"),
                                    subtitle: battery, key: "power-off")
            event.isDisconnect = true
            center.post(event, window: 4)
            return
        }
        guard onExternal, !wasOnExternalPower else { return }
        // Sofort zeigen. Die Wattzahl steht oft erst nach dem Aushandeln (USB-PD) bereit,
        // deshalb wird der Text der fliegenden Blase kurz danach aktualisiert.
        center.post(PowerMonitor.makeEvent(), window: 4)
        after(1.2) { [weak self] in
            self?.center.update(PowerMonitor.makeEvent())
        }
    }

    // MARK: - Abfragen (ohne Actor-Bindung, auch für Test-Buttons nutzbar)

    nonisolated static func isOnExternalPower() -> Bool {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let type = IOPSGetProvidingPowerSourceType(info)?.takeUnretainedValue() else { return false }
        return (type as String) == kIOPSACPowerValue
    }

    /// Akkustand, z. B. "54 %".
    nonisolated static func batteryText() -> String? {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let cfList = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() else { return nil }
        for source in (cfList as NSArray) as [AnyObject] {
            guard let cfDesc = IOPSGetPowerSourceDescription(info, source)?.takeUnretainedValue(),
                  let desc = (cfDesc as NSDictionary) as? [String: Any] else { continue }
            if let current = desc[kIOPSCurrentCapacityKey] as? Int,
               let maximum = desc[kIOPSMaxCapacityKey] as? Int, maximum > 0 {
                let percent = Int((Double(current) / Double(maximum) * 100).rounded())
                return "\(percent) %"
            }
        }
        return nil
    }

    nonisolated static func makeEvent() -> BubbleEvent {
        var adapter: [String: Any] = [:]
        if let cf = IOPSCopyExternalPowerAdapterDetails()?.takeRetainedValue(),
           let dict = (cf as NSDictionary) as? [String: Any] {
            adapter = dict
        }
        let watts = (adapter[kIOPSPowerAdapterWattsKey] as? NSNumber)?.intValue ?? 0
        let adapterName = ((adapter["Name"] as? String) ?? (adapter["Description"] as? String) ?? "").lowercased()

        var parts: [String] = []
        if watts > 0 { parts.append("\(watts) W") }
        if let battery = batteryText() { parts.append(tr("Akku", "Battery") + " \(battery)") }

        let title = adapterName.contains("magsafe") ? tr("MagSafe verbunden", "MagSafe connected") : tr("Ladekabel verbunden", "Charger connected")
        return BubbleEvent(category: .power,
                           title: title,
                           subtitle: parts.isEmpty ? tr("Lädt", "Charging") : parts.joined(separator: " · "),
                           key: "power")
    }
}
