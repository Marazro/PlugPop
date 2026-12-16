import Foundation

/// Macht aus den rohen USB-Angaben einen schönen Namen – für jedes Gerät, jede Marke.
///
/// Reihenfolge:
/// 1. Marke aus der USB-Hersteller-ID (weltweit eindeutig, steckt in jedem USB-Gerät).
///    Unbekannte IDs → Herstellername aus dem Gerät selbst, falls brauchbar.
/// 2. Produktname aus dem Gerät, z. B. „DeathAdder V3“ → „Razer DeathAdder V3“.
/// 3. Ist der Produktname nichtssagend („USB Receiver“, „USB2.0 Device“, Chipname wie
///    „ASM1153E“), wird daraus Marke + Geräteart, z. B. „Logitech Funkempfänger“.
enum DeviceNaming {

    static func title(product: String, vendorString: String, vendorID: Int, category: BubbleCategory) -> String {
        let brand = brandName(vendorID: vendorID, vendorString: vendorString)
        let clean = DeviceClassifier.shortName(product, fallback: "", maxLength: 60)

        if clean.isEmpty || isJunk(clean) {
            return brand.isEmpty ? category.label : "\(brand) \(category.label)"
        }
        // Apple-Produkte lesen sich ohne Markenvorsatz am besten („Magic Keyboard“).
        if brand.isEmpty || brand == "Apple" || clean.lowercased().contains(brand.lowercased()) {
            return clean
        }
        let combined = "\(brand) \(clean)"
        return combined.count <= 26 ? combined : clean
    }

    static func subtitle(category: BubbleCategory, title: String) -> String {
        switch category {
        case .receiver: return tr("Kabellose Maus/Tastatur", "Wireless mouse/keyboard")
        default:
            return title.lowercased().hasSuffix(category.label.lowercased()) ? "USB" : category.label
        }
    }

    // MARK: - Marke

    static func brandName(vendorID: Int, vendorString: String) -> String {
        if genericChipVendors.contains(vendorID) { return "" }
        if let known = vendors[vendorID] { return known }
        let v = DeviceClassifier.shortName(vendorString, fallback: "", maxLength: 40)
        let lower = v.lowercased()
        if v.isEmpty || genericVendorWords.contains(where: { lower.contains($0) }) { return "" }
        // „Logitech Inc.“ → „Logitech“, „Razer USA Ltd“ → „Razer“
        let suffixes: Set<String> = ["inc", "co", "ltd", "llc", "corp", "corporation", "gmbh", "ag",
                                     "technology", "technologies", "electronics", "international",
                                     "limited", "usa", "europe", "co.,ltd", "company"]
        var parts = v.split(separator: " ").map(String.init)
        while parts.count > 1,
              let last = parts.last,
              suffixes.contains(last.lowercased().trimmingCharacters(in: .punctuationCharacters)) {
            parts.removeLast()
        }
        let result = parts.joined(separator: " ").trimmingCharacters(in: CharacterSet(charactersIn: " ,."))
        return result.count <= 14 ? result : ""
    }

    // MARK: - Nichtssagende Produktnamen

    static func isJunk(_ name: String) -> Bool {
        let n = name.lowercased().trimmingCharacters(in: .whitespaces)
        if junkNames.contains(n) { return true }
        if junkFragments.contains(where: { n.contains($0) }) { return true }
        // Chip-/Controllernamen wie ASM1153E, RTL9210B, JMS583, VL817, GL3523
        if n.range(of: #"^[a-z]{2,4}[ -]?\d{3,5}[a-z0-9]{0,3}$"#, options: .regularExpression) != nil { return true }
        // reine Schnittstellenangaben wie „USB 3.2 Gen1“, „USB3.0“
        if n.range(of: #"^usb ?\d(\.\d)?( ?gen ?\d)?( device)?$"#, options: .regularExpression) != nil { return true }
        return false
    }

    private static let junkNames: Set<String> = [
        "usb", "device", "usb device", "usb2.0 device", "usb 2.0 device", "usb3.0 device", "usb 3.0 device",
        "keyboard", "usb keyboard", "gaming keyboard", "wired keyboard", "mechanical keyboard",
        "mouse", "usb mouse", "usb optical mouse", "optical mouse", "gaming mouse", "wired mouse",
        "receiver", "usb receiver", "wireless receiver", "nano receiver", "2.4g receiver", "2.4g wireless receiver",
        "dongle", "usb dongle", "wireless device", "2.4g wireless device", "2.4g composite devic",
        "mass storage", "mass storage device", "usb mass storage", "usb mass storage device", "storage device",
        "usb storage", "flash disk", "usb flash disk", "usb flash drive", "flash drive", "usb disk", "disk",
        "usb disk 2.0", "usb disk 3.0", "general udisk", "udisk", "usb drive",
        "composite device", "usb composite device", "hid device", "usb hid", "usb-hid", "usb input device",
        "usb audio", "usb audio device", "usb pnp sound device", "usb sound card",
        "usb camera", "webcam", "hd webcam", "usb webcam", "usb video", "usb2.0 camera", "usb 2.0 camera",
        "hub", "usb hub", "usb2.0 hub", "usb 2.0 hub", "usb3.0 hub", "usb 3.0 hub", "usb3.1 hub",
        "usb 10/100/1000 lan", "usb ethernet", "usb 2.0 ethernet",
        "gamepad", "usb gamepad", "controller", "usb joystick", "generic usb joystick",
        "printer", "billboard device", "usb billboard device", "usb-c digital av multiport adapter",
    ]

    private static let junkFragments: [String] = [
        "usb2.0-crw", "card reader", "multi-card", "usb to ata", "usb to sata", "sata bridge", "nvme bridge",
        "usb attached scsi", "uas device",
    ]

    private static let genericVendorWords: [String] = [
        "generic", "usb", "manufacturer", "unknown", "semico", "semiconductor", "microelectronics",
        "sonix", "holtek", "realtek", "asmedia", "jmicron", "genesys", "via labs", "vli", "pixart",
        "silicon", "prolific", "ftdi", "qinheng", "alcor", "chipsbank", "phison", "innostor", "fresco",
        "cypress", "sino", "telink", "nordic", "beken", "compx", "sigmachip", "shenzhen", "elan",
        "standard", "default", "hid", "system", "corp.", "(standard",
    ]

    /// Chip-Hersteller: deren ID sagt nichts über die Marke des Geräts.
    private static let genericChipVendors: Set<Int> = [
        0x0BDA, // Realtek
        0x174C, // ASMedia
        0x152D, // JMicron
        0x05E3, // Genesys Logic
        0x2109, // VIA Labs
        0x04D9, // Holtek
        0x258A, // Sinowealth
        0x093A, // PixArt
        0x10C4, // Silicon Labs
        0x067B, // Prolific
        0x0403, // FTDI
        0x1A86, // QinHeng
        0x058F, // Alcor
        0x1E3D, // Chipsbank
        0x13FE, // Phison
        0x1F75, // Innostor
        0x04B4, // Cypress
        0x0C45, // Sonix
        0x1A40, // Terminus
        0x248A, // Maxxter/Telink
        0x25A7, // Areson
        0x3151, // YICHIP
        0x0E8D, // MediaTek
        0x1915, // Nordic
        0x1A2C, // China Resource Semico (Tastatur-Chips)
        0x090C, // Silicon Motion
        0x2537, // Norelsys
        0x13FD, // Initio
        0x1BCF, // Sunplus
        0x0416, // Winbond
        0x1D57, // Xenta
        0x0C76, // JMTek
        0x262A, // Savitech
        0x0D8C, // C-Media
        0x04F2, // Chicony
        0x10D6, // Actions
        0x0483, // STMicroelectronics
        0x0D28, // ARM
        0x0B95, // ASIX
        0x1209, // pid.codes
    ]

    /// Bekannte Marken nach USB-Hersteller-ID.
    private static let vendors: [Int: String] = [
        // Apple, PC-Zubehör, Gaming
        0x05AC: "Apple", 0x046D: "Logitech", 0x1532: "Razer", 0x1B1C: "Corsair", 0x1038: "SteelSeries",
        0x1E71: "NZXT", 0x0951: "Kingston", 0x03F0: "HP", 0x045E: "Microsoft", 0x054C: "Sony",
        0x057E: "Nintendo", 0x3434: "Keychron", 0x31E3: "Wooting", 0x1E7D: "Roccat", 0x0B05: "ASUS",
        0x1462: "MSI", 0x2DC8: "8BitDo", 0x320F: "Glorious",         0x17EF: "Lenovo", 0x413C: "Dell", 0x2516: "Cooler Master",
        0x0738: "Mad Catz", 0x0E6F: "PDP", 0x0F0D: "Hori", 0x146B: "Bigben", 0x24AE: "Rapoo",
        0x3367: "Endgame Gear", 
        // Speicher
        0x0781: "SanDisk", 0x04E8: "Samsung", 0x1058: "WD", 0x0BC2: "Seagate", 0x059F: "LaCie",
        0x8564: "Transcend", 0x05DC: "Lexar", 0x21C4: "Lexar", 0x0930: "Toshiba", 0x154B: "PNY",
        0x18A5: "Verbatim", 0x0634: "Crucial", 0x0480: "Toshiba",
        0x1E91: "OWC", 0x0411: "Buffalo", 0x2E8A: "Raspberry Pi",
                // Audio, Video, Kreativ
        0x0FD9: "Elgato", 0x1235: "Focusrite", 0x19F7: "Rode", 0x14ED: "Shure", 0xB58E: "Blue",
        0x0909: "Audio-Technica", 0x2B5A: "Universal Audio", 0x07FD: "MOTU", 0x1397: "Behringer",
        0x0499: "Yamaha", 0x2708: "Audient", 0x0A73: "Mackie", 0x194F: "PreSonus", 0x0582: "Roland",
        0x0944: "Korg", 0x09E8: "Akai", 0x17CC: "Native Instruments", 0x1C75: "Arturia",
        0x2467: "Nektar", 0x0763: "M-Audio", 0x2972: "FiiO", 0x30BE: "Schiit", 0x2E1A: "Insta360",
        0x056A: "Wacom", 0x28BD: "XP-Pen", 0x256C: "Huion", 0x0B0E: "Jabra", 0x047F: "Poly",
        0x1395: "Sennheiser", 0x12BA: "Sony", 
        0x046A: "Cherry",         // Mobilgeräte, Kameras, Drohnen
        0x18D1: "Google", 0x2717: "Xiaomi", 0x2A70: "OnePlus", 0x12D1: "Huawei", 0x22B8: "Motorola",
        0x091E: "Garmin", 0x2672: "GoPro", 0x04A9: "Canon", 0x04B0: "Nikon", 0x04CB: "Fujifilm",
        0x2CA3: "DJI", 0x1004: "LG", 0x0FCE: "Sony", 0x2D95: "Vivo", 0x22D9: "Oppo",
        // Netzwerk, Docks, Adapter
        0x2188: "CalDigit", 0x291A: "Anker", 0x050D: "Belkin", 0x2001: "D-Link", 0x0846: "Netgear",
        0x2357: "TP-Link", 0x0B33: "Contour", 0x17E9: "DisplayLink", 0x047D: "Kensington",
        
        // Drucker, Sonstiges
        0x04F9: "Brother", 0x04B8: "Epson", 0x0922: "Dymo", 0x1050: "Yubico",         0x20A0: "Nitrokey", 0x2341: "Arduino", 
    ]
}
