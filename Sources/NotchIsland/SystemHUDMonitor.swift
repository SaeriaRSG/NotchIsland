import AppKit
import AudioToolbox
import Combine
import CoreAudio

enum HUDKind: Equatable { case volume, brightness }

struct HUDEvent: Equatable {
    let kind: HUDKind
    let level: Double
    let muted: Bool
    let date: Date
}

/// Volume et luminosité dans l'île.
/// - Sans autorisation : l'île réagit à tout changement de volume (touches, Centre de contrôle…).
/// - Avec « Remplacer la bulle de macOS » (Accessibilité) : les touches volume / luminosité sont
///   interceptées, l'app règle elle-même le niveau et la bulle grise de macOS n'apparaît plus.
final class SystemHUDMonitor: NSObject, ObservableObject {
    @Published private(set) var event: HUDEvent?
    /// L'interception des touches est en place (autorisation d'Accessibilité accordée).
    @Published private(set) var tapActive = false

    private let settings = AppSettings.shared
    private var startedAt = Date()
    private var outputDevice = AudioObjectID(0)
    private var volumeListener: AudioObjectPropertyListenerBlock?
    private var deviceListener: AudioObjectPropertyListenerBlock?
    private var tap: CFMachPort?
    private var tapSource: CFRunLoopSource?
    private var retryTimer: Timer?
    private var cancellables = Set<AnyCancellable>()

    private var volumeAddress = AudioObjectPropertyAddress(
        mSelector: kAudioHardwareServiceDeviceProperty_VirtualMainVolume,
        mScope: kAudioDevicePropertyScopeOutput,
        mElement: kAudioObjectPropertyElementMain)
    private var muteAddress = AudioObjectPropertyAddress(
        mSelector: kAudioDevicePropertyMute,
        mScope: kAudioDevicePropertyScopeOutput,
        mElement: kAudioObjectPropertyElementMain)
    private var defaultDeviceAddress = AudioObjectPropertyAddress(
        mSelector: kAudioHardwarePropertyDefaultOutputDevice,
        mScope: kAudioObjectPropertyScopeGlobal,
        mElement: kAudioObjectPropertyElementMain)

    func start() {
        startedAt = Date()
        attachVolumeListener()

        let deviceBlock: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
            self?.attachVolumeListener()
        }
        deviceListener = deviceBlock
        AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &defaultDeviceAddress,
                                            DispatchQueue.main, deviceBlock)

        settings.$replaceSystemHUD
            .receive(on: RunLoop.main)
            .sink { [weak self] enabled in self?.updateTap(enabled: enabled) }
            .store(in: &cancellables)
    }

    // MARK: Volume

    private func attachVolumeListener() {
        if let block = volumeListener, outputDevice != 0 {
            AudioObjectRemovePropertyListenerBlock(outputDevice, &volumeAddress, DispatchQueue.main, block)
            AudioObjectRemovePropertyListenerBlock(outputDevice, &muteAddress, DispatchQueue.main, block)
        }
        outputDevice = Self.defaultOutputDevice()
        guard outputDevice != 0 else { return }
        let block: AudioObjectPropertyListenerBlock = { [weak self] _, _ in self?.volumeChanged() }
        volumeListener = block
        AudioObjectAddPropertyListenerBlock(outputDevice, &volumeAddress, DispatchQueue.main, block)
        AudioObjectAddPropertyListenerBlock(outputDevice, &muteAddress, DispatchQueue.main, block)
    }

    private static func defaultOutputDevice() -> AudioObjectID {
        var address = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDefaultOutputDevice,
                                                 mScope: kAudioObjectPropertyScopeGlobal,
                                                 mElement: kAudioObjectPropertyElementMain)
        var device = AudioObjectID(0)
        var size = UInt32(MemoryLayout<AudioObjectID>.size)
        AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &device)
        return device
    }

    private var volume: Float32 {
        var value = Float32(0)
        var size = UInt32(MemoryLayout<Float32>.size)
        AudioObjectGetPropertyData(outputDevice, &volumeAddress, 0, nil, &size, &value)
        return value
    }

    private var volumeSettable: Bool {
        var settable: DarwinBoolean = false
        let status = AudioObjectIsPropertySettable(outputDevice, &volumeAddress, &settable)
        return status == noErr && settable.boolValue
    }

    private func setVolume(_ newValue: Float32) {
        var value = min(max(newValue, 0), 1)
        AudioObjectSetPropertyData(outputDevice, &volumeAddress, 0, nil, UInt32(MemoryLayout<Float32>.size), &value)
    }

    private var muted: Bool {
        var value = UInt32(0)
        var size = UInt32(MemoryLayout<UInt32>.size)
        AudioObjectGetPropertyData(outputDevice, &muteAddress, 0, nil, &size, &value)
        return value != 0
    }

    private func setMuted(_ newValue: Bool) {
        var value = UInt32(newValue ? 1 : 0)
        AudioObjectSetPropertyData(outputDevice, &muteAddress, 0, nil, UInt32(MemoryLayout<UInt32>.size), &value)
    }

    private func volumeChanged() {
        // Pas d'affichage au démarrage de l'app (l'enregistrement des écouteurs déclenche un événement).
        guard Date().timeIntervalSince(startedAt) > 1.5 else { return }
        showVolume()
    }

    private func showVolume() {
        guard settings.showSystemHUD else { return }
        event = HUDEvent(kind: .volume, level: Double(volume), muted: muted, date: Date())
    }

    // MARK: Luminosité (framework privé DisplayServices, écran intégré)

    private typealias GetBrightnessFn = @convention(c) (UInt32, UnsafeMutablePointer<Float>) -> Int32
    private typealias SetBrightnessFn = @convention(c) (UInt32, Float) -> Int32

    private static let displayServices = dlopen("/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices", RTLD_NOW)

    private static var builtInDisplay: CGDirectDisplayID {
        var displays = [CGDirectDisplayID](repeating: 0, count: 16)
        var count: UInt32 = 0
        CGGetOnlineDisplayList(16, &displays, &count)
        return displays.prefix(Int(count)).first { CGDisplayIsBuiltin($0) != 0 } ?? CGMainDisplayID()
    }

    private static func brightness() -> Float? {
        guard let handle = displayServices, let symbol = dlsym(handle, "DisplayServicesGetBrightness") else { return nil }
        let get = unsafeBitCast(symbol, to: GetBrightnessFn.self)
        var value: Float = 0
        return get(builtInDisplay, &value) == 0 ? value : nil
    }

    private static func setBrightness(_ value: Float) {
        guard let handle = displayServices, let symbol = dlsym(handle, "DisplayServicesSetBrightness") else { return }
        let set = unsafeBitCast(symbol, to: SetBrightnessFn.self)
        _ = set(builtInDisplay, min(max(value, 0), 1))
    }

    // MARK: Interception des touches (Accessibilité)

    private func updateTap(enabled: Bool) {
        retryTimer?.invalidate()
        retryTimer = nil
        guard enabled else { removeTap(); return }
        if installTap() { return }
        // Demande l'autorisation une fois, puis réessaie jusqu'à ce qu'elle soit accordée.
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
        let timer = Timer(timeInterval: 2, target: self, selector: #selector(retryTap), userInfo: nil, repeats: true)
        RunLoop.main.add(timer, forMode: .common)
        retryTimer = timer
    }

    @objc private func retryTap() {
        guard settings.replaceSystemHUD else { retryTimer?.invalidate(); return }
        if installTap() { retryTimer?.invalidate(); retryTimer = nil }
    }

    private func installTap() -> Bool {
        if tap != nil { return true }
        guard AXIsProcessTrusted() else { return false }
        let mask = CGEventMask(1 << 14)   // NX_SYSDEFINED : touches multimédia
        let callback: CGEventTapCallBack = { _, type, event, refcon in
            guard let refcon else { return Unmanaged.passUnretained(event) }
            let monitor = Unmanaged<SystemHUDMonitor>.fromOpaque(refcon).takeUnretainedValue()
            return monitor.handle(type: type, event: event)
        }
        guard let newTap = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap,
                                             options: .defaultTap, eventsOfInterest: mask,
                                             callback: callback,
                                             userInfo: Unmanaged.passUnretained(self).toOpaque()) else { return false }
        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, newTap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: newTap, enable: true)
        tap = newTap
        tapSource = source
        tapActive = true
        return true
    }

    private func removeTap() {
        if let tap { CGEvent.tapEnable(tap: tap, enable: false) }
        if let tapSource { CFRunLoopRemoveSource(CFRunLoopGetMain(), tapSource, .commonModes) }
        tap = nil
        tapSource = nil
        tapActive = false
    }

    fileprivate func handle(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            return Unmanaged.passUnretained(event)
        }
        guard type.rawValue == 14, let nsEvent = NSEvent(cgEvent: event), nsEvent.subtype.rawValue == 8 else {
            return Unmanaged.passUnretained(event)
        }
        let data = nsEvent.data1
        let keyCode = (data & 0xFFFF_0000) >> 16
        let keyDown = ((data & 0x0000_FF00) >> 8) == 0x0A
        return handleKey(code: keyCode, down: keyDown) ? nil : Unmanaged.passUnretained(event)
    }

    /// Retourne `true` si la touche est prise en charge (l'événement est alors supprimé : pas de bulle macOS).
    private func handleKey(code: Int, down: Bool) -> Bool {
        guard settings.replaceSystemHUD else { return false }
        let step: Float = 1.0 / 16.0
        switch code {
        case 0, 1:   // volume + / −
            guard outputDevice != 0, volumeSettable else { return false }
            if down {
                if muted { setMuted(false) }
                let current = (volume / step).rounded() * step
                setVolume(current + (code == 0 ? step : -step))
                showVolume()
            }
            return true
        case 7:      // muet
            guard outputDevice != 0 else { return false }
            if down {
                setMuted(!muted)
                showVolume()
            }
            return true
        case 2, 3:   // luminosité + / −
            guard let current = Self.brightness() else { return false }
            if down {
                let snapped = (current / step).rounded() * step
                let newValue = min(max(snapped + (code == 2 ? step : -step), 0), 1)
                Self.setBrightness(newValue)
                if settings.showSystemHUD {
                    event = HUDEvent(kind: .brightness, level: Double(newValue), muted: false, date: Date())
                }
            }
            return true
        default:
            return false
        }
    }
}
