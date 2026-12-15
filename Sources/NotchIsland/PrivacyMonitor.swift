import AppKit
import CoreAudio
import CoreMediaIO

/// App qui utilise le micro, ramenée à l'app principale (ex. l'assistant de Chrome → Chrome).
struct MicApp: Equatable {
    let name: String
    let bundleID: String?
    let pid: pid_t
    let isCallApp: Bool
}

/// Détecte si une caméra ou un micro est utilisé par une app (comme les points vert/orange de macOS).
/// Aucune autorisation nécessaire : on lit seulement l'état des périphériques, jamais leur flux.
final class PrivacyMonitor: NSObject, ObservableObject {
    @Published private(set) var cameraActive = false
    @Published private(set) var micActive = false
    @Published private(set) var micApps: [MicApp] = []
    /// Début de l'utilisation en cours (pour la durée d'appel).
    @Published private(set) var micSince: Date?
    @Published private(set) var cameraSince: Date?

    /// Début de l'activité caméra / micro en cours.
    var activitySince: Date? {
        switch (micSince, cameraSince) {
        case let (m?, c?): return min(m, c)
        case let (m?, nil): return m
        case let (nil, c?): return c
        default: return nil
        }
    }

    /// L'app principale de l'activité en cours (pour l'icône et l'ouverture au clic).
    var primaryApp: MicApp? { micApps.first }

    private var timer: Timer?

    func start() {
        poll()
        let t = Timer(timeInterval: 1.0, target: self, selector: #selector(poll), userInfo: nil, repeats: true)
        t.tolerance = 0.25
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    @objc private func poll() {
        let camera = Self.isCameraRunning()
        let (mic, apps) = Self.microphoneStatus()
        if camera != cameraActive {
            cameraActive = camera
            cameraSince = camera ? Date() : nil
        }
        if mic != micActive {
            micActive = mic
            micSince = mic ? Date() : nil
        }
        if apps != micApps { micApps = apps }
    }

    // MARK: Caméra (CoreMediaIO)

    private static func cmioAddress(_ selector: Int) -> CMIOObjectPropertyAddress {
        CMIOObjectPropertyAddress(
            mSelector: CMIOObjectPropertySelector(selector),
            mScope: CMIOObjectPropertyScope(kCMIOObjectPropertyScopeGlobal),
            mElement: CMIOObjectPropertyElement(kCMIOObjectPropertyElementMain))
    }

    static func isCameraRunning() -> Bool {
        let system = CMIOObjectID(kCMIOObjectSystemObject)
        var address = cmioAddress(Int(kCMIOHardwarePropertyDevices))
        var size: UInt32 = 0
        guard CMIOObjectGetPropertyDataSize(system, &address, 0, nil, &size) == noErr, size > 0 else { return false }
        var devices = [CMIOObjectID](repeating: 0, count: Int(size) / MemoryLayout<CMIOObjectID>.size)
        var used: UInt32 = 0
        guard CMIOObjectGetPropertyData(system, &address, 0, nil, size, &used, &devices) == noErr else { return false }

        for device in devices {
            var runningAddress = cmioAddress(Int(kCMIODevicePropertyDeviceIsRunningSomewhere))
            var running: UInt32 = 0
            var runningUsed: UInt32 = 0
            let status = CMIOObjectGetPropertyData(device, &runningAddress, 0, nil,
                                                   UInt32(MemoryLayout<UInt32>.size), &runningUsed, &running)
            if status == noErr && running != 0 { return true }
        }
        return false
    }

    // MARK: Micro (CoreAudio)

    private static func audioAddress(_ selector: AudioObjectPropertySelector,
                                     scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }

    private static func audioObjects(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector) -> [AudioObjectID] {
        var address = audioAddress(selector)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(object, &address, 0, nil, &size) == noErr, size > 0 else { return [] }
        var ids = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(object, &address, 0, nil, &size, &ids) == noErr else { return [] }
        return ids
    }

    private static func audioValue<T>(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector,
                                      initial: T,
                                      scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal) -> T? {
        var address = audioAddress(selector, scope: scope)
        var value = initial
        var size = UInt32(MemoryLayout<T>.size)
        let status = withUnsafeMutablePointer(to: &value) { pointer in
            AudioObjectGetPropertyData(object, &address, 0, nil, &size, pointer)
        }
        return status == noErr ? value : nil
    }

    /// Processus système qui écoutent en permanence (ex. "Dis Siri") et qu'on ne veut pas signaler.
    private static let ignoredBundlePrefixes = ["com.apple.corespeech", "com.apple.siri", "com.apple.assistant",
                                                "com.apple.audio", "com.apple.coreaudio"]

    /// Services de macOS sans identifiant d'app qui captent le son sortant, pas le micro : « historicalaudiod »
    /// se déclare en entrée dès qu'une app joue du son.
    private static let ignoredProcessNames: Set<String> = ["historicalaudiod"]

    private static func processName(_ pid: pid_t) -> String {
        var buffer = [CChar](repeating: 0, count: 256)
        return proc_name(pid, &buffer, UInt32(buffer.count)) > 0 ? String(cString: buffer) : ""
    }

    /// Apps de visioconférence / appel reconnues (préfixes d'identifiant).
    private static let callAppPrefixes = ["com.apple.FaceTime", "com.microsoft.teams", "us.zoom", "com.hnc.Discord",
                                          "com.tinyspeck.slackmacgap", "com.cisco.webex", "com.webex", "com.skype",
                                          "net.whatsapp", "desktop.WhatsApp", "ru.keepcoder.Telegram", "com.facebook.archon",
                                          "com.google.Chrome", "com.apple.Safari", "company.thebrowser.Browser",
                                          "com.microsoft.edgemac", "org.mozilla.firefox"]

    /// Ramène un processus auxiliaire à son app : helper Chrome → Chrome, WebKit → Safari, avconferenced → FaceTime.
    private static func resolveApp(bundleID rawID: String, pid: pid_t) -> MicApp {
        var bundleID = rawID
        if let range = bundleID.range(of: ".helper", options: .caseInsensitive) {
            bundleID = String(bundleID[..<range.lowerBound])
        }
        if bundleID.hasPrefix("com.apple.WebKit") { bundleID = "com.apple.Safari" }
        if bundleID == "com.apple.avconferenced" || bundleID.hasPrefix("com.apple.TelephonyUtilities") {
            bundleID = "com.apple.FaceTime"
        }
        var name: String?
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) {
            name = FileManager.default.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: "")
        }
        if name == nil { name = NSRunningApplication(processIdentifier: pid)?.localizedName }
        let isCall = callAppPrefixes.contains { bundleID.hasPrefix($0) }
        return MicApp(name: name ?? bundleID.split(separator: ".").last.map(String.init) ?? "App",
                      bundleID: bundleID.isEmpty ? nil : bundleID, pid: pid, isCallApp: isCall)
    }

    static func microphoneStatus() -> (Bool, [MicApp]) {
        let system = AudioObjectID(kAudioObjectSystemObject)

        if #available(macOS 14.4, *) {
            // Une capture du son sortant compte aussi comme « entrée active » : sans micro allumé, rien à signaler.
            guard isInputDeviceRunning() else { return (false, []) }
            // Méthode précise : l'état "entrée active" de chaque processus client de CoreAudio.
            var apps: [MicApp] = []
            var active = false
            let myPID = ProcessInfo.processInfo.processIdentifier
            for process in audioObjects(system, kAudioHardwarePropertyProcessObjectList) {
                guard (audioValue(process, kAudioProcessPropertyIsRunningInput, initial: UInt32(0)) ?? 0) != 0 else { continue }
                let pid = audioValue(process, kAudioProcessPropertyPID, initial: pid_t(0)) ?? 0
                if pid == myPID { continue }
                let bundleRef = audioValue(process, kAudioProcessPropertyBundleID,
                                           initial: Optional<Unmanaged<CFString>>.none) ?? nil
                let bundleID = bundleRef?.takeRetainedValue() as String? ?? ""
                if ignoredBundlePrefixes.contains(where: { bundleID.hasPrefix($0) })
                    || ignoredProcessNames.contains(processName(pid)) { continue }
                active = true
                let app = resolveApp(bundleID: bundleID, pid: pid)
                if !apps.contains(where: { $0.bundleID == app.bundleID && $0.name == app.name }) { apps.append(app) }
            }
            return (active, apps)
        }

        // Repli (macOS < 14.4) : pas de détail par processus.
        return (isInputDeviceRunning(), [])
    }

    /// Un périphérique d'entrée (micro) est en cours d'utilisation.
    private static func isInputDeviceRunning() -> Bool {
        for device in audioObjects(AudioObjectID(kAudioObjectSystemObject), kAudioHardwarePropertyDevices) {
            var address = audioAddress(kAudioDevicePropertyStreams, scope: kAudioObjectPropertyScopeInput)
            var size: UInt32 = 0
            guard AudioObjectGetPropertyDataSize(device, &address, 0, nil, &size) == noErr, size > 0 else { continue }
            if (audioValue(device, kAudioDevicePropertyDeviceIsRunningSomewhere, initial: UInt32(0)) ?? 0) != 0 {
                return true
            }
        }
        return false
    }
}
