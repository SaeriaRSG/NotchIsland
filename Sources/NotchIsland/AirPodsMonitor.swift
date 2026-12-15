import AppKit
import Combine
import IOBluetooth

struct AirPodsInfo: Equatable {
    let name: String
    let symbol: String
    let left: Int?
    let right: Int?
    let caseLevel: Int?
    let single: Int?
    let date: Date

    /// Niveau le plus bas des écouteurs (ou du casque), affiché dans la pilule.
    var lowest: Int? {
        let buds = [left, right].compactMap { $0 }
        if let minimum = buds.min() { return minimum }
        return single
    }
}

/// Connexion d'AirPods / Beats / casque Bluetooth, avec la batterie de chaque élément quand elle est connue.
final class AirPodsMonitor: NSObject, ObservableObject {
    /// Dernière connexion (déclenche l'animation éphémère).
    @Published private(set) var lastConnection: AirPodsInfo?
    /// Écouteurs actuellement connectés, avec leurs niveaux (pour l'info au repos).
    @Published private(set) var connected: AirPodsInfo?

    private var connectNotification: IOBluetoothUserNotification?
    private var disconnectNotifications: [IOBluetoothUserNotification] = []
    private var startedAt = Date()
    private var pollTimer: Timer?
    private var lastProfilerRun = Date.distantPast
    private var cancellables = Set<AnyCancellable>()

    func start() {
        startedAt = Date()
        connectNotification = IOBluetoothDevice.register(forConnectNotifications: self,
                                                         selector: #selector(deviceConnected(_:device:)))
        let timer = Timer(timeInterval: 60, target: self, selector: #selector(refreshConnected),
                          userInfo: nil, repeats: true)
        timer.tolerance = 10
        RunLoop.main.add(timer, forMode: .common)
        pollTimer = timer
        // Rafraîchit dès qu'un côté de l'île passe sur « Batterie des AirPods ».
        AppSettings.shared.$idleLeft.merge(with: AppSettings.shared.$idleRight)
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                DispatchQueue.main.async { self?.refreshConnected() }
            }
            .store(in: &cancellables)
    }

    private var isDisplayed: Bool {
        let settings = AppSettings.shared
        return settings.idleLeft == .airpods || settings.idleRight == .airpods
    }

    /// Relit les écouteurs connectés et leurs niveaux (seulement si l'info est affichée).
    @objc func refreshConnected() {
        guard isDisplayed else {
            if connected != nil { connected = nil }
            return
        }
        let devices = (IOBluetoothDevice.pairedDevices() as? [IOBluetoothDevice]) ?? []
        guard let device = devices.first(where: { $0.isConnected() && Self.isHeadphones($0) }) else {
            if connected != nil { connected = nil }
            return
        }
        let name = device.name ?? L("Écouteurs", "Headphones")
        let left = Self.percent(device, "batteryPercentLeft")
        let right = Self.percent(device, "batteryPercentRight")
        let caseLevel = Self.percent(device, "batteryPercentCase")
        let single = Self.percent(device, "batteryPercentSingle")
        if left != nil || right != nil || single != nil {
            connected = Self.info(name: name, left: left, right: right, caseLevel: caseLevel, single: single)
            return
        }
        // Repli par le rapport système, au plus toutes les 3 minutes (il coûte ~1 s de calcul).
        if connected?.name != name { connected = Self.info(name: name, left: nil, right: nil, caseLevel: nil, single: nil) }
        guard Date().timeIntervalSince(lastProfilerRun) > 180 else { return }
        lastProfilerRun = Date()
        DispatchQueue.global(qos: .utility).async { [weak self] in
            let levels = Self.systemProfilerLevels(for: name)
            DispatchQueue.main.async {
                self?.connected = Self.info(name: name, left: levels["Left"], right: levels["Right"],
                                            caseLevel: levels["Case"], single: levels["Main"])
            }
        }
    }

    private static func info(name: String, left: Int?, right: Int?, caseLevel: Int?, single: Int?) -> AirPodsInfo {
        AirPodsInfo(name: name, symbol: symbol(for: name), left: left, right: right,
                    caseLevel: caseLevel, single: single, date: Date())
    }

    @objc private func deviceDisconnected(_ notification: IOBluetoothUserNotification, device: IOBluetoothDevice) {
        notification.unregister()
        disconnectNotifications.removeAll { $0 === notification }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in self?.refreshConnected() }
    }

    @objc private func deviceConnected(_ notification: IOBluetoothUserNotification, device: IOBluetoothDevice) {
        guard Self.isHeadphones(device) else { return }
        if let token = device.register(forDisconnectNotification: self,
                                       selector: #selector(deviceDisconnected(_:device:))) {
            disconnectNotifications.append(token)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in self?.refreshConnected() }
        // L'inscription signale aussi les appareils déjà connectés au lancement : pas d'animation pour eux.
        guard Date().timeIntervalSince(startedAt) > 3 else { return }
        // Les niveaux de batterie arrivent un instant après la connexion.
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in
            self?.report(device)
        }
    }

    private static func isHeadphones(_ device: IOBluetoothDevice) -> Bool {
        let name = (device.name ?? "").lowercased()
        if name.contains("airpods") || name.contains("beats") { return true }
        return device.deviceClassMajor == 0x04   // classe Bluetooth « audio »
    }

    private static func symbol(for name: String) -> String {
        let lower = name.lowercased()
        if lower.contains("max") { return "airpodsmax" }
        if lower.contains("pro") { return "airpodspro" }
        if lower.contains("airpods") { return "airpods" }
        if lower.contains("beats") { return "beats.headphones" }
        return "headphones"
    }

    /// Niveaux exposés par IOBluetooth pour les appareils Apple (propriétés non documentées, lues par KVC).
    private static func percent(_ device: IOBluetoothDevice, _ key: String) -> Int? {
        guard device.responds(to: NSSelectorFromString(key)),
              let number = device.value(forKey: key) as? NSNumber, number.intValue > 0 else { return nil }
        return number.intValue
    }

    private func report(_ device: IOBluetoothDevice) {
        let name = device.name ?? L("Écouteurs", "Headphones")
        let left = Self.percent(device, "batteryPercentLeft")
        let right = Self.percent(device, "batteryPercentRight")
        let caseLevel = Self.percent(device, "batteryPercentCase")
        let single = Self.percent(device, "batteryPercentSingle")

        if left == nil && right == nil && single == nil {
            // Repli : lecture des niveaux dans le rapport système Bluetooth (en arrière-plan, ~1 s).
            DispatchQueue.global(qos: .userInitiated).async { [weak self] in
                let levels = Self.systemProfilerLevels(for: name)
                DispatchQueue.main.async {
                    self?.publish(name: name, left: levels["Left"], right: levels["Right"],
                                  caseLevel: levels["Case"], single: levels["Main"])
                }
            }
        } else {
            publish(name: name, left: left, right: right, caseLevel: caseLevel, single: single)
        }
    }

    private func publish(name: String, left: Int?, right: Int?, caseLevel: Int?, single: Int?) {
        let info = Self.info(name: name, left: left, right: right, caseLevel: caseLevel, single: single)
        lastConnection = info
        if isDisplayed { connected = info }
    }

    /// Cherche l'appareil dans `system_profiler SPBluetoothDataType -json` et lit ses niveaux de batterie.
    private static func systemProfilerLevels(for name: String) -> [String: Int] {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/sbin/system_profiler")
        process.arguments = ["SPBluetoothDataType", "-json"]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        guard (try? process.run()) != nil else { return [:] }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard let json = try? JSONSerialization.jsonObject(with: data) else { return [:] }
        guard let entry = findDevice(named: name, in: json) else { return [:] }

        var levels: [String: Int] = [:]
        for (key, value) in entry {
            guard key.hasPrefix("device_batteryLevel"), let text = value as? String else { continue }
            let suffix = String(key.dropFirst("device_batteryLevel".count))
            if let percent = Int(text.replacingOccurrences(of: "%", with: "").trimmingCharacters(in: .whitespaces)) {
                levels[suffix] = percent
            }
        }
        return levels
    }

    private static func findDevice(named name: String, in object: Any) -> [String: Any]? {
        if let dictionary = object as? [String: Any] {
            if let match = dictionary[name] as? [String: Any] { return match }
            for value in dictionary.values {
                if let found = findDevice(named: name, in: value) { return found }
            }
        } else if let array = object as? [Any] {
            for value in array {
                if let found = findDevice(named: name, in: value) { return found }
            }
        }
        return nil
    }
}
