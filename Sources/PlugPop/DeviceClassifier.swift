import Foundation

/// Ordnet USB-Geräte anhand von Name, Hersteller und USB-Klassen einer Kategorie zu.
enum DeviceClassifier {
    struct Interface {
        var cls: Int
        var sub: Int
        var proto: Int
    }

    struct USBInfo {
        var name: String
        var vendor: String
        var deviceClass: Int
        var vendorID: Int
        var interfaces: [Interface]
        /// HID-Hauptverwendungen in Interface-Reihenfolge (Usage Page 1: 2 = Maus, 6 = Tastatur, 4/5 = Controller)
        var hidUsages: [Int] = []
    }

    static func classify(_ info: USBInfo) -> BubbleCategory {
        let text = " " + (info.name + " " + info.vendor).lowercased() + " "
        func has(_ words: String...) -> Bool { words.contains { text.contains($0) } }
        let isApple = info.vendorID == 0x05AC

        // 1. Apple-Mobilgeräte (eigene Namen kommen später aus den Einstellungen)
        if has("iphone") { return .iPhone }
        if has("ipad") { return .iPad }
        if has("apple watch", "watch magnetic") { return .appleWatch }

        // 2. Namensbasierte Erkennung (zuverlässiger als HID-Klassen)
        if has("dock", "caldigit", "ts3", "ts4", "ts5", "thunderbolt station", "docking", "dockcase",
               "owc thunderbolt", "anker 7", "belkin connect", "kensington sd", "plugable tbt") { return .dock }
        if has("studio display", "pro display", "ultrafine", "monitor", "display") { return .display }
        if has("egpu", "razer core", "blackmagic egpu", "sonnet breakaway", "akitio node") { return .eGPU }
        if has("stream deck", "streamdeck", "loupedeck") { return .streamDeck }
        if has("cam link", "capture", "hd60", "4k60", "game capture", "elgato hd", "atem mini", "ultrastudio") { return .capture }
        if has("wacom", "intuos", "cintiq", "xp-pen", "huion", "drawing tablet", "pen tablet") { return .drawingTablet }
        if has("arturia", "novation", "launchkey", "launchpad", "akai", "mpk", "komplete kontrol",
               "native instruments", "midi", "keystation", "roland", "korg", "nektar", "m-audio") { return .midi }
        if has("headset", "headphone", "kopfhörer", "airpods", "earbuds", "beats") { return .headphones }
        // Gaming- und Markenmodelle, deren Name die Geräteart nicht enthält
        if info.vendorID == 0x1E71 && has("function") { return .keyboard }   // NZXT Function
        if has("deathadder", "viper", "basilisk", "naga", "orochi", "cobra", "g502", "g305", "g304", "g203",
               "g pro", "gpro", "superlight", "g703", "g903", "mx master", "mx anywhere", "mx ergo", "lift ",
               "rival", "aerox", "sensei", "prime ", "model o", "model d", "model i", "xm1", "xm2", "op1",
               "pulsefire", "kone", "burst", "dark core", "harpoon", "m65", "ironclaw", "sabre", "katar",
               "zowie", "ec2", "fk2", "za13", "lamzu", "atlantis", "maya", "superstrike",
               "xlite", "finalmouse", "starlight", "ultralight", "beast x", "orbweaver") { return .mouse }
        if has("blackwidow", "huntsman", "ornata", "cynosa", "deathstalker", "apex pro", "apex 3", "apex 5", "apex 7", "apex 9", "k70", "k65", "k95",
               "k100", "k55", "strafe", "nzxt function", "alloy", "g915", "g815", "g715", "g513", "g413", "g213",
               "mx keys", "mx mechanical", "craft keyboard", "k120", "k380", "pop keys", "vulcan", "pyro", "magma",
               "gmmk", "wooting", "keychron", "nuphy", "ducky", "varmilo", "leopold", "hhkb", "realforce",
               "anne pro", "royal kludge", "rk61", "akko", "epomaker", "zoom65", "mode sonnet", "kbd67") { return .keyboard }
        if has("receiver", "unifying", "lightspeed", "logi bolt", "hyperspeed", "slipstream", "dongle",
               "2.4g", "nano") && !has("keyboard", "mouse", "headset") { return .receiver }
        if has("controller", "gamepad", "xbox", "dualsense", "dualshock", "joy-con", "8bitdo", "joystick",
               "pro controller", "wireless controller") { return .gamepad }
        if has("keyboard", "tastatur", "keychron", "magic keyboard", "logitech mx keys", "k380", "nuphy") { return .keyboard }
        if has("mouse", "maus", "trackball", "magic trackpad",
               "trackpad", "mx master", "mx anywhere", "razer deathadder", "logi bolt") { return .mouse }
        if has("yubikey", "security key", "fido", "titan key", "solokey", "nitrokey") { return .securityKey }
        if has(" yeti", "blue yeti", "rode nt", "podmic", "procaster", "wave:", "wave 3", "shure mv", "at2020",
               "microphone", "mikrofon", "hyperx quadcast", "razer seiren", "rode wireless") { return .microphone }
        if has("webcam", "camera", "kamera", "brio", "c920", "c922", "facecam", "insta360", "opal", "kiyo") { return .camera }
        if has("scarlett", "focusrite", "audio interface", "motu", "behringer", "steinberg", "apogee", "rme ",
               "presonus", "universal audio", "apollo", "volt ", "audient", "ssl 2", "usb audio", "dac",
               "fiio", "schiit", "zoom ") { return .audio }
        if has("card reader", "sd reader", "kartenleser", "sd card", "cfexpress", "prograde") { return .sdCard }
        if has("ethernet", "gigabit", "2.5g", "rtl815", "ax88", "lan adapter", "lan ", "rj45", "network adapter") { return .network }
        if has("flash", "cruzer", "datatraveler", "jumpdrive", "ultra fit", "ultra luxe", "ultra flair",
               "ultra dual", "dual drive", "ixpand", "usb stick", "pendrive", "pen drive", "thumb", "u disk",
               "udisk", "exodia", "kyson") && !has("ssd", "portable ssd") { return .flashDrive }
        if has("ssd", "hdd", "portable", "extreme", "my passport", "drive", "disk", "storage", "t7", "t9", "nvme",
               "sandisk", "lacie", "g-drive", "crucial x", "envoy", "seagate", "wd ") { return .storage }
        if has("printer", "drucker", "label writer", "labelwriter", "dymo", "brother ql") { return .printer }
        if has(" hub", "hub ", "multiport", "usb-c adapter", "adapter") || text.hasSuffix("hub ") { return .hub }

        // 3. Eindeutige Geräteklasse
        if info.deviceClass == 9 { return .hub }

        // 4. USB-Interface-Klassen
        let ifs = info.interfaces
        let classes = Set(ifs.map(\.cls))
        // HID: Gaming-Mäuse melden zusätzlich eine Tastatur (für Makros), Gaming-Tastaturen
        // oft eine Maus. Ausschlaggebend ist das erste Interface, das ist die eigentliche Funktion.
        let hasKeyboard = ifs.contains { $0.cls == 3 && $0.proto == 1 } || info.hidUsages.contains(6)
        let hasMouse = ifs.contains { $0.cls == 3 && $0.proto == 2 } || info.hidUsages.contains(2)
        if hasKeyboard || hasMouse {
            if has("wireless", "receiver") && hasKeyboard && hasMouse { return .receiver }
            if let first = info.hidUsages.first(where: { [2, 6].contains($0) }) { return first == 2 ? .mouse : .keyboard }
            if let first = ifs.first(where: { $0.cls == 3 && ($0.proto == 1 || $0.proto == 2) }) {
                return first.proto == 2 ? .mouse : .keyboard
            }
        }
        if info.hidUsages.contains(5) || info.hidUsages.contains(4) { return .gamepad }
        if classes.contains(8) { return .storage }
        if classes.contains(0x0E) { return .camera }
        if classes.contains(1) {
            // Audio-Klasse mit MIDI-Streaming (Subklasse 3) → MIDI-Gerät
            if ifs.contains(where: { $0.cls == 1 && $0.sub == 3 }) { return .midi }
            return .audio
        }
        if classes.contains(6) { return isApple ? .iPhone : .camera }
        if classes.contains(7) { return .printer }
        if classes.contains(2) || classes.contains(0x0A) { return .network }
        if classes.contains(0x11) { return .display }      // Billboard (USB-C-Alt-Mode-Adapter)
        if classes.contains(0x58) || classes.contains(0xFF) && has("xinput") { return .gamepad }
        return .generic
    }

    /// Saubere, kurze Anzeige ohne ™/®, Unterstriche und Mehrfach-Leerzeichen.
    static func shortName(_ raw: String, fallback: String, maxLength: Int = 24) -> String {
        var s = raw
        for junk in ["(R)", "(r)", "(TM)", "(tm)", "™", "®", "©"] {
            s = s.replacingOccurrences(of: junk, with: "")
        }
        s = s.replacingOccurrences(of: "_", with: " ")
        s = s.components(separatedBy: .whitespacesAndNewlines).filter { !$0.isEmpty }.joined(separator: " ")
        let lower = s.lowercased()
        if s.isEmpty || lower == "usb device" || lower == "usb2.0 device" || lower == "untitled" { s = fallback }
        if s.count > maxLength { s = String(s.prefix(maxLength - 1)) + "…" }
        return s
    }
}
