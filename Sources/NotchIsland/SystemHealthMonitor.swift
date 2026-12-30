import Foundation
import CoreAudio
import IOKit.pwr_mgt

// MARK: - Micro coupé

/// Coupe le micro (périphérique d'entrée par défaut) pour toutes les apps : FaceTime, Teams, Zoom…
/// L'app d'appel ne voit pas son propre bouton changer, mais plus aucun son n'est capté.
final class MicMuteController: NSObject, ObservableObject {
    static let shared = MicMuteController()

    @Published private(set) var isMuted = false
    /// Volume d'entrée à restaurer quand le périphérique n'a pas de vraie fonction « muet ».
    private var savedVolume: Float32?

    private static func address(_ selector: AudioObjectPropertySelector,
                                scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }

    private static var inputDevice: AudioObjectID? {
        var address = address(kAudioHardwarePropertyDefaultInputDevice)
        var device = AudioObjectID(0)
        var size = UInt32(MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &device) == noErr,
              device != 0 else { return nil }
        return device
    }

    /// Relit l'état réel (le micro a pu être réactivé ailleurs).
    func refresh() {
        guard let device = Self.inputDevice else { return }
        var address = Self.address(kAudioDevicePropertyMute, scope: kAudioDevicePropertyScopeInput)
        var muted: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        var value = false
        if AudioObjectGetPropertyData(device, &address, 0, nil, &size, &muted) == noErr {
            value = muted != 0
        } else if savedVolume != nil {
            value = (Self.volume(device) ?? 1) < 0.01
        }
        if value != isMuted { isMuted = value }
    }

    func toggle() { setMuted(!isMuted) }

    func setMuted(_ mute: Bool) {
        guard let device = Self.inputDevice else { return }
        var address = Self.address(kAudioDevicePropertyMute, scope: kAudioDevicePropertyScopeInput)
        var settable: DarwinBoolean = false
        if AudioObjectIsPropertySettable(device, &address, &settable) == noErr, settable.boolValue {
            var value: UInt32 = mute ? 1 : 0
            AudioObjectSetPropertyData(device, &address, 0, nil, UInt32(MemoryLayout<UInt32>.size), &value)
        } else {
            // Pas de « muet » matériel : on met le volume d'entrée à zéro, puis on le restaure.
            if mute {
                savedVolume = Self.volume(device) ?? 0.75
                Self.setVolume(device, 0)
            } else {
                Self.setVolume(device, savedVolume ?? 0.75)
                savedVolume = nil
            }
        }
        refresh()
    }

    private static func volume(_ device: AudioObjectID) -> Float32? {
        var address = address(kAudioDevicePropertyVolumeScalar, scope: kAudioDevicePropertyScopeInput)
        var value: Float32 = 0
        var size = UInt32(MemoryLayout<Float32>.size)
        return AudioObjectGetPropertyData(device, &address, 0, nil, &size, &value) == noErr ? value : nil
    }

    private static func setVolume(_ device: AudioObjectID, _ value: Float32) {
        var address = address(kAudioDevicePropertyVolumeScalar, scope: kAudioDevicePropertyScopeInput)
        var v = value
        AudioObjectSetPropertyData(device, &address, 0, nil, UInt32(MemoryLayout<Float32>.size), &v)
    }
}

// MARK: - Chaleur et espace disque

final class SystemHealthMonitor: NSObject, ObservableObject {
    static let shared = SystemHealthMonitor()

    @Published private(set) var thermalState: ProcessInfo.ThermalState = ProcessInfo.processInfo.thermalState
    /// Le Mac vient de passer en surchauffe (sérieuse ou critique).
    @Published private(set) var thermalEvent: Date?
    /// Espace libre du disque de démarrage (0…1) et en octets.
    @Published private(set) var diskFreeFraction: Double = 1
    @Published private(set) var diskFreeBytes: Int64 = 0
    /// L'espace libre vient de passer sous le seuil.
    @Published private(set) var diskEvent: Date?

    private var diskTimer: Timer?
    private var diskWasLow = false

    var isHot: Bool { thermalState == .serious || thermalState == .critical }

    func start() {
        NotificationCenter.default.addObserver(self, selector: #selector(thermalChanged),
                                               name: ProcessInfo.thermalStateDidChangeNotification, object: nil)
        pollDisk()
        let t = Timer(timeInterval: 300, target: self, selector: #selector(pollDisk), userInfo: nil, repeats: true)
        t.tolerance = 30
        RunLoop.main.add(t, forMode: .common)
        diskTimer = t
    }

    @objc private func thermalChanged() {
        let state = ProcessInfo.processInfo.thermalState
        DispatchQueue.main.async {
            let wasHot = self.isHot
            self.thermalState = state
            if self.isHot && !wasHot { self.thermalEvent = Date() }
        }
    }

    @objc func pollDisk() {
        let url = URL(fileURLWithPath: "/")
        guard let values = try? url.resourceValues(forKeys: [.volumeTotalCapacityKey,
                                                             .volumeAvailableCapacityForImportantUsageKey]),
              let total = values.volumeTotalCapacity, total > 0,
              let free = values.volumeAvailableCapacityForImportantUsage else { return }
        diskFreeBytes = free
        diskFreeFraction = Double(free) / Double(total)
        let low = diskFreeFraction < AppSettings.shared.diskThreshold
        if low && !diskWasLow { diskEvent = Date() }   // une alerte par passage sous le seuil
        diskWasLow = low
    }

    static func thermalLabel(_ state: ProcessInfo.ThermalState) -> String {
        switch state {
        case .nominal: return L("Normal", "Normal")
        case .fair: return L("Tiède", "Warm")
        case .serious: return L("Chaud", "Hot")
        case .critical: return L("Très chaud", "Very hot")
        @unknown default: return "?"
        }
    }
}

// MARK: - Empêcher la veille

/// Garde l'écran allumé (comme Amphetamine / `caffeinate -d`) pour une durée donnée ou indéfiniment.
final class KeepAwakeController: NSObject, ObservableObject {
    static let shared = KeepAwakeController()

    /// Durées proposées, en minutes (0 = indéfiniment).
    static let durations: [Int] = [15, 30, 60, 120, 0]

    @Published private(set) var isActive = false
    /// Fin prévue (nil = indéfiniment).
    @Published private(set) var until: Date?

    /// Mode « capot fermé » : le Mac continue de tourner écran rabattu.
    @Published private(set) var lidClosed = false

    private var assertion: IOPMAssertionID = 0
    private var lidAssertion: IOPMAssertionID = 0
    private var endTimer: Timer?

    static func label(minutes: Int) -> String {
        if minutes == 0 { return L("Indéfiniment", "Indefinitely") }
        if minutes < 60 { return "\(minutes) min" }
        return "\(minutes / 60) h"
    }

    func start(minutes: Int) {
        // Le mode « capot fermé » survit à un changement de durée.
        let keepLid = lidClosed
        stop()
        let reason = "Notch Island : empêcher la veille" as CFString
        guard IOPMAssertionCreateWithName(kIOPMAssertionTypePreventUserIdleDisplaySleep as CFString,
                                          IOPMAssertionLevel(kIOPMAssertionLevelOn), reason, &assertion) == kIOReturnSuccess
        else { return }
        isActive = true
        if minutes > 0 {
            let end = Date().addingTimeInterval(TimeInterval(minutes * 60))
            until = end
            let t = Timer(fire: end, interval: 0, repeats: false) { [weak self] _ in self?.stop() }
            RunLoop.main.add(t, forMode: .common)
            endTimer = t
        }
        if keepLid { setLidClosed(true) }
    }

    func stop() {
        endTimer?.invalidate()
        endTimer = nil
        if assertion != 0 { IOPMAssertionRelease(assertion) }
        assertion = 0
        isActive = false
        until = nil
        setLidClosed(false)
    }

    // MARK: Capot fermé

    /// Active ou coupe le mode « capot fermé » : le Mac ne s'endort plus quand on rabat l'écran.
    /// L'activer lance le maintien en éveil (indéfiniment) s'il ne tourne pas ; il s'arrête avec lui.
    func setLidClosed(_ on: Bool) {
        if on {
            if !isActive { start(minutes: 0) }
            guard isActive, !lidClosed, Self.setClamshellSleepDisabled(true) else { return }
            // Écran éteint, seule une assertion « système » retient encore la veille d'inactivité.
            let reason = "Notch Island : continuer capot fermé" as CFString
            IOPMAssertionCreateWithName(kIOPMAssertionTypePreventUserIdleSystemSleep as CFString,
                                        IOPMAssertionLevel(kIOPMAssertionLevelOn), reason, &lidAssertion)
            lidClosed = true
            UserDefaults.standard.set(true, forKey: Self.lidMarkerKey)
        } else {
            if lidAssertion != 0 { IOPMAssertionRelease(lidAssertion) }
            lidAssertion = 0
            if lidClosed { Self.setClamshellSleepDisabled(false) }
            lidClosed = false
            UserDefaults.standard.removeObject(forKey: Self.lidMarkerKey)
        }
    }

    private static let lidMarkerKey = "lidClosedLeftOn"

    /// Au lancement : si l'app a planté en laissant le mode actif, on rend au capot son rôle.
    /// Sans ce témoin on ne touche à rien, pour ne pas défaire le réglage d'une autre app.
    func restoreLidAfterCrash() {
        guard UserDefaults.standard.bool(forKey: Self.lidMarkerKey) else { return }
        Self.setClamshellSleepDisabled(false)
        UserDefaults.standard.removeObject(forKey: Self.lidMarkerKey)
    }

    /// Demande au noyau (IOPMrootDomain, `kPMSetClamshellSleepState`) d'ignorer la fermeture du capot.
    /// Sans droits administrateur ; le réglage est global et survit au processus, d'où la remise
    /// à zéro au lancement et à la fermeture de l'app (`AppDelegate`).
    @discardableResult
    static func setClamshellSleepDisabled(_ disabled: Bool) -> Bool {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPMrootDomain"))
        guard service != 0 else { return false }
        defer { IOObjectRelease(service) }
        var connection: io_connect_t = 0
        guard IOServiceOpen(service, mach_task_self_, 0, &connection) == kIOReturnSuccess else { return false }
        defer { IOServiceClose(connection) }
        var input: [UInt64] = [disabled ? 1 : 0]
        var outputCount: UInt32 = 0
        let selector: UInt32 = 12   // kPMSetClamshellSleepState
        return IOConnectCallMethod(connection, selector, &input, 1, nil, 0, nil, &outputCount, nil, nil) == kIOReturnSuccess
    }

    /// Temps restant affiché dans l'île (« ∞ » si indéfini).
    static func remaining(until: Date?, now: Date) -> String {
        guard let until else { return "∞" }
        let seconds = max(0, until.timeIntervalSince(now))
        let minutes = Int((seconds / 60).rounded(.up))
        if minutes >= 60 { return "\(minutes / 60) h " + String(format: "%02d", minutes % 60) }
        return "\(minutes) min"
    }
}
