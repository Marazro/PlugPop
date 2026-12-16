import Foundation

/// iPhone, iPad und Apple Watch mit ihrem echten Gerätenamen („iPhone von Alex“).
///
/// Den Namen, den man in den iPhone-Einstellungen vergibt, kennt nur das Gerät selbst.
/// macOS fragt ihn über Apples MobileDevice-Framework ab (dasselbe, das Finder für
/// iPhones nutzt). Es ist nicht öffentlich dokumentiert, deshalb wird es zur Laufzeit
/// geladen. Fehlt es oder antwortet das Gerät nicht, zeigt die Blase den Modellnamen.
@MainActor
final class AppleDevices {
    static let shared = AppleDevices()

    private struct Known {
        var name: String
        var seen: Date
    }

    private var known: [String: Known] = [:]          // normalisierte UDID → Name
    private var api: MobileDeviceAPI?
    private let worker = DispatchQueue(label: "PlugPop.MobileDevice")

    func start() {
        guard api == nil, let api = MobileDeviceAPI.load() else { return }
        self.api = api
        api.subscribe()
    }

    // MARK: - Ereignis für die Blase

    /// Wartet kurz (bis 5 s), bis das Gerät seinen Namen gemeldet hat, und liefert dann die Blase.
    func makeEvent(category: BubbleCategory, usbName: String, serial: String, key: String,
                   attempt: Int = 0, asked: Date = Date(),
                   completion: @escaping @MainActor @Sendable (BubbleEvent) -> Void) {
        if let name = lookup(Self.normalize(serial), since: asked) {
            completion(Self.event(category: category, deviceName: name, key: key))
        } else if attempt < 10 {
            after(0.5) { [weak self] in
                self?.makeEvent(category: category, usbName: usbName, serial: serial, key: key,
                                attempt: attempt + 1, asked: asked, completion: completion)
            }
        } else {
            let model = DeviceClassifier.shortName(usbName, fallback: category.label)
            completion(Self.event(category: category, deviceName: model, key: key))
        }
    }

    static func event(category: BubbleCategory, deviceName: String, key: String) -> BubbleEvent {
        BubbleEvent(category: category,
                    title: deviceName,
                    subtitle: tr("Angeschlossen · USB", "Connected · USB"),
                    key: key)
    }

    /// Für den Test-Button: echtes zuletzt gesehenes Gerät, sonst ein Beispiel.
    func sampleEvent() -> BubbleEvent {
        if let latest = known.values.max(by: { $0.seen < $1.seen }) {
            return Self.event(category: .iPhone, deviceName: latest.name, key: "test-iphone")
        }
        let first = NSFullUserName().split(separator: " ").first.map(String.init) ?? NSUserName()
        return Self.event(category: .iPhone, deviceName: tr("iPhone von \(first)", "\(first)’s iPhone"),
                          key: "test-iphone")
    }

    private func lookup(_ wanted: String, since: Date) -> String? {
        if !wanted.isEmpty, let hit = known[wanted] { return hit.name }
        // Seriennummer passt nicht (ältere Geräte): das gerade eben verbundene Gerät nehmen.
        let recent = known.values.filter { $0.seen > since.addingTimeInterval(-8) }
        return recent.count == 1 ? recent.first?.name : nil
    }

    private static func normalize(_ id: String) -> String {
        id.uppercased().filter { $0.isLetter || $0.isNumber }
    }

    // MARK: - Rückmeldungen von MobileDevice

    fileprivate func deviceAttached(_ device: UnsafeMutableRawPointer) {
        guard let api else { return }
        api.retain(device)
        // Zeiger als Zahl übergeben (Zeiger sind nicht „Sendable“)
        let address = UInt(bitPattern: device)
        worker.async {
            guard let device = UnsafeMutableRawPointer(bitPattern: address) else { return }
            let info = api.readInfo(device)
            api.release(device)
            guard let info else { return }
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    AppleDevices.shared.known[Self.normalize(info.udid)] = Known(name: info.name, seen: Date())
                }
            }
        }
    }
}

// MARK: - Dünne Hülle um MobileDevice.framework

private final class MobileDeviceAPI: @unchecked Sendable {
    typealias Callback = @convention(c) (UnsafeRawPointer?, UnsafeMutableRawPointer?) -> Void
    typealias SubscribeFn = @convention(c) (Callback, UInt32, UInt32, UnsafeMutableRawPointer?,
                                            UnsafeMutablePointer<UnsafeMutableRawPointer?>) -> Int32
    typealias DeviceFn = @convention(c) (UnsafeMutableRawPointer) -> Int32
    typealias CopyValueFn = @convention(c) (UnsafeMutableRawPointer, CFString?, CFString) -> Unmanaged<CFTypeRef>?
    typealias CopyIDFn = @convention(c) (UnsafeMutableRawPointer) -> Unmanaged<CFString>?

    struct Info {
        var udid: String
        var name: String
    }

    private let subscribeFn: SubscribeFn
    private let connectFn: DeviceFn
    private let disconnectFn: DeviceFn
    private let copyValueFn: CopyValueFn
    private let copyIDFn: CopyIDFn
    private var notification: UnsafeMutableRawPointer?

    private init(subscribe: SubscribeFn, connect: DeviceFn, disconnect: DeviceFn,
                 copyValue: CopyValueFn, copyID: CopyIDFn) {
        subscribeFn = subscribe
        connectFn = connect
        disconnectFn = disconnect
        copyValueFn = copyValue
        copyIDFn = copyID
    }

    static func load() -> MobileDeviceAPI? {
        let path = "/System/Library/PrivateFrameworks/MobileDevice.framework/MobileDevice"
        guard let handle = dlopen(path, RTLD_NOW) else {
            NSLog("PlugPop – MobileDevice nicht verfügbar")
            return nil
        }
        func sym<T>(_ name: String, _ type: T.Type) -> T? {
            guard let p = dlsym(handle, name) else { return nil }
            return unsafeBitCast(p, to: type)
        }
        guard let subscribe = sym("AMDeviceNotificationSubscribe", SubscribeFn.self),
              let connect = sym("AMDeviceConnect", DeviceFn.self),
              let disconnect = sym("AMDeviceDisconnect", DeviceFn.self),
              let copyValue = sym("AMDeviceCopyValue", CopyValueFn.self),
              let copyID = sym("AMDeviceCopyDeviceIdentifier", CopyIDFn.self)
        else { return nil }
        return MobileDeviceAPI(subscribe: subscribe, connect: connect, disconnect: disconnect,
                               copyValue: copyValue, copyID: copyID)
    }

    /// Meldet sich für „Gerät verbunden“ an. Die Antworten kommen über die Main-Runloop.
    func subscribe() {
        let callback: Callback = { info, _ in
            guard let info else { return }
            // struct am_device_notification_callback_info { am_device *dev; unsigned int msg; ... }
            let device = info.load(as: UnsafeMutableRawPointer?.self)
            let message = info.load(fromByteOffset: MemoryLayout<UnsafeRawPointer>.size, as: UInt32.self)
            guard message == 1, let device else { return }   // 1 = verbunden
            if Thread.isMainThread {
                MainActor.assumeIsolated { AppleDevices.shared.deviceAttached(device) }
            } else {
                _ = Unmanaged<AnyObject>.fromOpaque(device).retain()
                DispatchQueue.main.async {
                    MainActor.assumeIsolated { AppleDevices.shared.deviceAttached(device) }
                    Unmanaged<AnyObject>.fromOpaque(device).release()
                }
            }
        }
        var note: UnsafeMutableRawPointer?
        let result = subscribeFn(callback, 0, 0, nil, &note)
        if result == 0 { notification = note }
    }

    func retain(_ device: UnsafeMutableRawPointer) {
        _ = Unmanaged<AnyObject>.fromOpaque(device).retain()
    }

    func release(_ device: UnsafeMutableRawPointer) {
        Unmanaged<AnyObject>.fromOpaque(device).release()
    }

    /// Fragt Gerätename und UDID ab. Der Name ist auch ohne „Vertrauen“ lesbar.
    func readInfo(_ device: UnsafeMutableRawPointer) -> Info? {
        guard connectFn(device) == 0 else { return nil }
        defer { _ = disconnectFn(device) }
        let name = copyValueFn(device, nil, "DeviceName" as CFString)?.takeRetainedValue() as? String
        let udid: String? = copyIDFn(device).map { $0.takeRetainedValue() as String }
            ?? (copyValueFn(device, nil, "UniqueDeviceID" as CFString)?.takeRetainedValue() as? String)
        guard let name, !name.isEmpty else { return nil }
        return Info(udid: udid ?? "", name: name)
    }
}
