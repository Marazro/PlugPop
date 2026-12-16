import Foundation
import IOKit
import IOKit.usb

/// Meldet neu angeschlossene USB-Geräte (auch hinter Thunderbolt-Docks) über IOKit.
/// Apple Silicon nutzt die Klasse `IOUSBHostDevice` (Nachfolger von kIOUSBDeviceClassName).
@MainActor
final class USBMonitor {
    private let center: EventCenter
    private var port: IONotificationPortRef?
    private var iterator: io_iterator_t = 0
    private var removedIterator: io_iterator_t = 0
    /// Angeschlossene Geräte (nach USB-Position), damit beim Abstecken der Name bekannt ist.
    private var attached: [Int: BubbleEvent] = [:]

    init(center: EventCenter) {
        self.center = center
    }

    func start() {
        guard let port = IONotificationPortCreate(kIOMainPortDefault) else { return }
        self.port = port
        IONotificationPortSetDispatchQueue(port, DispatchQueue.main)

        let matching = IOServiceMatching("IOUSBHostDevice")
        let context = Unmanaged.passUnretained(self).toOpaque()
        let result = IOServiceAddMatchingNotification(port, kIOFirstMatchNotification, matching, { refcon, iter in
            guard let refcon else { return }
            MainActor.assumeIsolated {
                Unmanaged<USBMonitor>.fromOpaque(refcon).takeUnretainedValue().drain(iter, notify: true)
            }
        }, context, &iterator)

        // Iterator einmal leeren: scharf schalten, bereits verbundene Geräte nur merken.
        if result == KERN_SUCCESS { drain(iterator, notify: false) }

        // Abstecken
        let removed = IOServiceAddMatchingNotification(port, kIOTerminatedNotification,
                                                       IOServiceMatching("IOUSBHostDevice"), { refcon, iter in
            guard let refcon else { return }
            MainActor.assumeIsolated {
                Unmanaged<USBMonitor>.fromOpaque(refcon).takeUnretainedValue().drainRemoved(iter)
            }
        }, context, &removedIterator)
        if removed == KERN_SUCCESS { drainRemoved(removedIterator, notify: false) }
    }

    private func drainRemoved(_ iter: io_iterator_t, notify: Bool = true) {
        var service = IOIteratorNext(iter)
        while service != 0 {
            let location = (prop(service, "locationID") as NSNumber?)?.intValue ?? -1
            if let event = attached.removeValue(forKey: location), notify,
               AppSettings.shared.showDisconnects,
               // Laufwerke meldet der VolumeMonitor beim Auswerfen
               ![.storage, .sdCard, .flashDrive].contains(event.category) {
                center.post(event.disconnected(), window: 3)
            }
            IOObjectRelease(service)
            service = IOIteratorNext(iter)
        }
    }

    private func drain(_ iter: io_iterator_t, notify: Bool) {
        var service = IOIteratorNext(iter)
        while service != 0 {
            if notify {
                let device = service
                IOObjectRetain(device)
                // Fast sofort prüfen. Name und Hersteller stehen direkt bereit.
                after(0.12) { [weak self] in
                    guard let self else { IOObjectRelease(device); return }
                    if self.inspect(device, final: false) {
                        IOObjectRelease(device)
                    } else {
                        // Unbekannt: kurz warten, bis die USB-Interfaces enumeriert sind.
                        after(0.45) { [weak self] in
                            _ = self?.inspect(device, final: true)
                            IOObjectRelease(device)
                        }
                    }
                }
            } else {
                _ = inspect(service, final: true, notify: false)
            }
            IOObjectRelease(service)
            service = IOIteratorNext(iter)
        }
    }

    /// Gibt false zurück, wenn das Gerät noch nicht erkannt ist und später erneut geprüft werden soll.
    @discardableResult
    private func inspect(_ service: io_object_t, final: Bool, notify: Bool = true) -> Bool {
        if (prop(service, "Built-In") as Bool?) == true { return true }

        let name = (prop(service, "USB Product Name") as String?)
            ?? (prop(service, "kUSBProductString") as String?) ?? ""
        let vendor = (prop(service, "USB Vendor Name") as String?)
            ?? (prop(service, "kUSBVendorString") as String?) ?? ""
        let deviceClass = (prop(service, "bDeviceClass") as NSNumber?)?.intValue ?? 0
        let vendorID = (prop(service, "idVendor") as NSNumber?)?.intValue ?? 0
        let location = (prop(service, "locationID") as NSNumber?)?.intValue ?? Int(service)

        let (ifs, usages) = interfaces(of: service)
        let info = DeviceClassifier.USBInfo(name: name, vendor: vendor, deviceClass: deviceClass,
                                            vendorID: vendorID, interfaces: ifs, hidUsages: usages)
        let category = DeviceClassifier.classify(info)
        if category == .generic && !final { return false }
        if category == .iPhone || category == .iPad || category == .appleWatch {
            let serial = (prop(service, "USB Serial Number") as String?)
                ?? (prop(service, "kUSBSerialNumberString") as String?) ?? ""
            let key = "usb-\(vendorID)-\(location)"
            // Sofort mit Modellname losfliegen, der echte Name („iPhone von …“) wird nachgetragen.
            let model = DeviceClassifier.shortName(name, fallback: category.label)
            let first = AppleDevices.event(category: category, deviceName: model, key: key)
            attached[location] = first
            guard notify else { return true }
            center.post(first)
            AppleDevices.shared.makeEvent(category: category, usbName: name, serial: serial,
                                          key: key) { [weak self] event in
                self?.center.update(event)
                self?.attached[location] = event
            }
            return true
        }
        let title = DeviceNaming.title(product: name, vendorString: vendor, vendorID: vendorID, category: category)
        let subtitle = DeviceNaming.subtitle(category: category, title: title)

        let event = BubbleEvent(category: category, title: title, subtitle: subtitle,
                                key: "usb-\(vendorID)-\(location)")
        attached[location] = event
        guard notify else { return true }
        if category == .storage || category == .sdCard || category == .flashDrive {
            center.postUSBStorage(event)
        } else {
            center.post(event)
        }
        return true
    }

    /// USB-Interfaces und HID-Hauptverwendungen (Usage Page 1) in Registry-Reihenfolge.
    private func interfaces(of service: io_object_t) -> ([DeviceClassifier.Interface], [Int]) {
        var result: [DeviceClassifier.Interface] = []
        var usages: [Int] = []
        var iter: io_iterator_t = 0
        guard IORegistryEntryCreateIterator(service, kIOServicePlane,
                                            IOOptionBits(kIORegistryIterateRecursively), &iter) == KERN_SUCCESS
        else { return (result, usages) }
        defer { IOObjectRelease(iter) }

        var child = IOIteratorNext(iter)
        while child != 0 {
            if IOObjectConformsTo(child, "IOUSBHostInterface") != 0 {
                result.append(.init(
                    cls: (prop(child, "bInterfaceClass") as NSNumber?)?.intValue ?? -1,
                    sub: (prop(child, "bInterfaceSubClass") as NSNumber?)?.intValue ?? -1,
                    proto: (prop(child, "bInterfaceProtocol") as NSNumber?)?.intValue ?? -1))
            } else if IOObjectConformsTo(child, "IOHIDDevice") != 0 || IOObjectConformsTo(child, "IOHIDInterface") != 0 {
                let page = (prop(child, "PrimaryUsagePage") as NSNumber?)?.intValue ?? 0
                let usage = (prop(child, "PrimaryUsage") as NSNumber?)?.intValue ?? 0
                if page == 1, !usages.contains(usage) { usages.append(usage) }
            }
            IOObjectRelease(child)
            child = IOIteratorNext(iter)
        }
        return (result, usages)
    }

    private func prop<T>(_ entry: io_object_t, _ key: String) -> T? {
        IORegistryEntryCreateCFProperty(entry, key as CFString, kCFAllocatorDefault, 0)?
            .takeRetainedValue() as? T
    }
}
