import Foundation
import CoreAudio

/// Erkennt Kopfhörer an der 3,5-mm-Klinke.
///
/// Auf Apple-Silicon-Macs gibt es dafür zwei Wege, beide werden beobachtet:
/// 1. Ein neues *eingebautes* Ausgabegerät erscheint (z. B. „Externe Kopfhörer“).
/// 2. Die Datenquelle des eingebauten Ausgangs wechselt auf 'hdpn' bzw. JackIsConnected → 1.
/// Bluetooth- und USB-Audiogeräte (Transport ≠ built-in) lösen hier bewusst nichts aus;
/// gleiche Ereignisse innerhalb von 3 s werden zusammengefasst.
@MainActor
final class AudioMonitor {
    private let center: EventCenter
    private var knownDevices = Set<AudioObjectID>()
    private var watched = Set<AudioObjectID>()
    private var lastDataSource: [AudioObjectID: UInt32] = [:]
    private var lastJack: [AudioObjectID: UInt32] = [:]
    private let headphoneSource: UInt32 = 0x6864_706E // 'hdpn'

    init(center: EventCenter) {
        self.center = center
    }

    func start() {
        let devices = Self.allDevices()
        knownDevices = Set(devices)
        for id in devices { watchIfBuiltInOutput(id) }

        var address = Self.propAddress(kAudioHardwarePropertyDevices)
        _ = AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &address, DispatchQueue.main) { [weak self] _, _ in
            MainActor.assumeIsolated { self?.deviceListChanged() }
        }
    }

    // MARK: - Ereignisse

    private func deviceListChanged() {
        let current = Set(Self.allDevices())
        let added = current.subtracting(knownDevices)
        knownDevices = current
        watched.formIntersection(current)

        for id in added {
            watchIfBuiltInOutput(id)
            guard Self.isBuiltInOutput(id) else { continue }
            let name = Self.name(of: id) ?? ""
            let lower = name.lowercased()
            if lower.contains("headphone") || lower.contains("kopfhörer") || lower.contains("kopfhoerer")
                || Self.dataSource(of: id) == headphoneSource {
                announce(deviceName: name)
            }
        }
    }

    private func dataSourceChanged(_ id: AudioObjectID) {
        guard let source = Self.dataSource(of: id) else { return }
        let previous = lastDataSource[id]
        lastDataSource[id] = source
        if source == headphoneSource, previous != headphoneSource {
            announce(deviceName: Self.name(of: id) ?? "")
        }
    }

    private func jackChanged(_ id: AudioObjectID) {
        guard let jack = Self.uint32(id, kAudioDevicePropertyJackIsConnected, scope: kAudioDevicePropertyScopeOutput) else { return }
        let previous = lastJack[id] ?? 0
        lastJack[id] = jack
        if jack != 0, previous == 0 {
            announce(deviceName: Self.name(of: id) ?? "")
        }
    }

    private func announce(deviceName: String) {
        let channel = DeviceClassifier.shortName(deviceName, fallback: "", maxLength: 22)
        let subtitle = channel.isEmpty ? tr("Klinke · 3,5 mm", "3.5 mm jack") : "\(channel) · " + tr("Klinke", "Jack")
        center.post(BubbleEvent(category: .headphones, title: tr("Kopfhörer", "Headphones"), subtitle: subtitle, key: "jack"),
                    window: 3)
    }

    private func watchIfBuiltInOutput(_ id: AudioObjectID) {
        guard !watched.contains(id), Self.isBuiltInOutput(id) else { return }
        watched.insert(id)

        if let source = Self.dataSource(of: id) {
            lastDataSource[id] = source
            var address = Self.propAddress(kAudioDevicePropertyDataSource, scope: kAudioDevicePropertyScopeOutput)
            _ = AudioObjectAddPropertyListenerBlock(id, &address, DispatchQueue.main) { [weak self] _, _ in
                MainActor.assumeIsolated { self?.dataSourceChanged(id) }
            }
        }
        if let jack = Self.uint32(id, kAudioDevicePropertyJackIsConnected, scope: kAudioDevicePropertyScopeOutput) {
            lastJack[id] = jack
            var address = Self.propAddress(kAudioDevicePropertyJackIsConnected, scope: kAudioDevicePropertyScopeOutput)
            _ = AudioObjectAddPropertyListenerBlock(id, &address, DispatchQueue.main) { [weak self] _, _ in
                MainActor.assumeIsolated { self?.jackChanged(id) }
            }
        }
    }

    // MARK: - CoreAudio-Helfer

    private static func propAddress(_ selector: AudioObjectPropertySelector,
                                scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }

    private static func allDevices() -> [AudioObjectID] {
        var address = propAddress(kAudioHardwarePropertyDevices)
        let system = AudioObjectID(kAudioObjectSystemObject)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(system, &address, 0, nil, &size) == noErr, size > 0 else { return [] }
        var ids = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(system, &address, 0, nil, &size, &ids) == noErr else { return [] }
        return ids
    }

    private static func uint32(_ id: AudioObjectID, _ selector: AudioObjectPropertySelector,
                               scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal) -> UInt32? {
        var address = propAddress(selector, scope: scope)
        guard AudioObjectHasProperty(id, &address) else { return nil }
        var value: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        return AudioObjectGetPropertyData(id, &address, 0, nil, &size, &value) == noErr ? value : nil
    }

    private static func dataSource(of id: AudioObjectID) -> UInt32? {
        uint32(id, kAudioDevicePropertyDataSource, scope: kAudioDevicePropertyScopeOutput)
    }

    private static func isBuiltInOutput(_ id: AudioObjectID) -> Bool {
        guard uint32(id, kAudioDevicePropertyTransportType) == kAudioDeviceTransportTypeBuiltIn else { return false }
        var address = propAddress(kAudioDevicePropertyStreams, scope: kAudioDevicePropertyScopeOutput)
        var size: UInt32 = 0
        return AudioObjectGetPropertyDataSize(id, &address, 0, nil, &size) == noErr && size > 0
    }

    private static func name(of id: AudioObjectID) -> String? {
        var address = propAddress(kAudioObjectPropertyName)
        var name: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        guard AudioObjectGetPropertyData(id, &address, 0, nil, &size, &name) == noErr,
              let value = name?.takeRetainedValue() else { return nil }
        return value as String
    }
}
