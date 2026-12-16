import AppKit
import DiskArbitration

/// Externe SSDs, Festplatten, USB-Sticks und SD-Karten über eingehängte Volumes.
/// Disk-Images (.dmg), Netzlaufwerke und interne Volumes werden ignoriert.
@MainActor
final class VolumeMonitor: NSObject {
    private let center: EventCenter
    private let session = DASessionCreate(kCFAllocatorDefault)
    /// Eingehängte externe Laufwerke (Pfad → Blase), für „ausgeworfen“.
    private var mounted: [String: BubbleEvent] = [:]

    init(center: EventCenter) {
        self.center = center
        super.init()
    }

    func start() {
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(didMount(_:)),
            name: NSWorkspace.didMountNotification, object: nil)
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(didUnmount(_:)),
            name: NSWorkspace.didUnmountNotification, object: nil)
    }

    @objc private func didUnmount(_ note: Notification) {
        guard let url = note.userInfo?[NSWorkspace.volumeURLUserInfoKey] as? URL,
              let event = mounted.removeValue(forKey: url.path),
              AppSettings.shared.showDisconnects else { return }
        center.post(event.disconnected(subtitle: tr("Ausgeworfen", "Ejected")), window: 3)
    }

    @objc private func didMount(_ note: Notification) {
        guard let url = note.userInfo?[NSWorkspace.volumeURLUserInfoKey] as? URL else { return }
        handle(url)
    }

    private func handle(_ url: URL) {
        let values = try? url.resourceValues(forKeys: [
            .volumeLocalizedNameKey, .volumeIsInternalKey, .volumeIsLocalKey,
            .volumeIsRootFileSystemKey, .volumeTotalCapacityKey, .volumeIsBrowsableKey,
        ])
        if values?.volumeIsLocal == false { return }           // Netzlaufwerk
        if values?.volumeIsRootFileSystem == true { return }
        if values?.volumeIsBrowsable == false { return }       // versteckte System-Volumes

        var deviceProtocol = ""
        var removable = false
        var model = ""
        var isInternal = values?.volumeIsInternal ?? false
        var wholeDisk = url.path

        if let session,
           let disk = DADiskCreateFromVolumePath(kCFAllocatorDefault, session, url as CFURL),
           let cfDesc = DADiskCopyDescription(disk),
           let desc = (cfDesc as NSDictionary) as? [String: Any] {
            deviceProtocol = desc[kDADiskDescriptionDeviceProtocolKey as String] as? String ?? ""
            if let flag = desc[kDADiskDescriptionDeviceInternalKey as String] as? Bool { isInternal = flag }
            removable = desc[kDADiskDescriptionMediaRemovableKey as String] as? Bool ?? false
            model = (desc[kDADiskDescriptionDeviceModelKey as String] as? String ?? "")
                .trimmingCharacters(in: .whitespaces)
            if let whole = DADiskCopyWholeDisk(disk), let bsd = DADiskGetBSDName(whole) {
                wholeDisk = String(cString: bsd)
            }
        }

        if deviceProtocol == "Disk Image" || deviceProtocol == "Virtual Interface" { return }
        if isInternal { return }


        let isSD = deviceProtocol.localizedCaseInsensitiveContains("secure digital") || deviceProtocol == "SD"
        let isThunderbolt = Self.protocolLabel(deviceProtocol) == "Thunderbolt"
        let modelLower = model.lowercased()
        let category: BubbleCategory
        if isSD { category = .sdCard }
        else if removable && !modelLower.contains("ssd") && !isThunderbolt { category = .flashDrive }
        else { category = .storage }

        // Art des Laufwerks für den Untertitel
        let kind: String
        switch category {
        case .sdCard: kind = tr("SD-Karte", "SD card")
        case .flashDrive: kind = tr("USB-Stick", "USB flash drive")
        default:
            if modelLower.contains("ssd") || modelLower.contains("nvme") || isThunderbolt { kind = "SSD" }
            else if modelLower.contains("hdd") || modelLower.contains("hard") { kind = tr("Festplatte", "Hard drive") }
            else { kind = tr("Externes Laufwerk", "External drive") }
        }

        var parts: [String] = []
        if let capacity = values?.volumeTotalCapacity, capacity > 0 {
            parts.append(ByteCountFormatter.string(fromByteCount: Int64(capacity), countStyle: .file))
        }
        parts.append(isThunderbolt ? "\(kind) · Thunderbolt" : kind)

        // Eigener Laufwerksname („Alex SSD“) ist der schönste Titel. Bei Standardnamen
        // („Untitled“, „NO NAME“) lieber den Gerätenamen nehmen.
        let volumeName = values?.volumeLocalizedName ?? url.lastPathComponent
        let ownName = !Self.isGenericVolumeName(volumeName)
        let fallbackTitle = model.isEmpty || DeviceNaming.isJunk(model) ? category.label : model
        var event = BubbleEvent(category: category,
                                title: ownName ? volumeName : fallbackTitle,
                                subtitle: parts.joined(separator: " · "),
                                key: "volume-\(wholeDisk)")
        event.volumeURL = url
        mounted[url.path] = event
        center.postVolume(event, hasOwnName: ownName)
    }

    private static func isGenericVolumeName(_ name: String) -> Bool {
        let n = name.lowercased().trimmingCharacters(in: .whitespaces)
        let generic: Set<String> = ["untitled", "ohne titel", "no name", "noname", "usb", "usb drive", "usb disk",
                                    "disk", "drive", "removable disk", "wechseldatenträger", "new volume",
                                    "neues volume", "volume", "data", "external", "boot", "efi", "msdos",
                                    "untitled 1", "untitled 2", "sd", "card", "flash", "u disk", "udisk", "unbenannt"]
        return n.isEmpty || generic.contains(n)
    }

    private static func protocolLabel(_ p: String) -> String {
        let lower = p.lowercased()
        if lower.contains("thunderbolt") || lower.contains("pci") { return "Thunderbolt" }
        if lower.contains("usb") { return "USB" }
        if lower.contains("secure digital") || p == "SD" { return tr("SD-Karte", "SD card") }
        return p
    }
}
