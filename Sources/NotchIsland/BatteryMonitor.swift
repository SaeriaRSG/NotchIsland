import Foundation
import IOKit.ps

final class BatteryMonitor: NSObject, ObservableObject {
    @Published private(set) var hasBattery = false
    @Published private(set) var level = 100
    @Published private(set) var isCharging = false
    @Published private(set) var onAC = false
    /// Mis à jour quand le chargeur vient d'être branché (sert à l'animation éphémère).
    @Published private(set) var plugEvent: Date?
    /// Mis à jour quand la batterie descend sous 20 % puis sous 10 % (sur batterie).
    @Published private(set) var lowBatteryEvent: Date?
    /// Mis à jour quand la batterie atteint 100 % sur secteur.
    @Published private(set) var fullChargeEvent: Date?

    private var timer: Timer?
    private var initialized = false

    func start() {
        poll()
        let t = Timer(timeInterval: 2.0, target: self, selector: #selector(poll), userInfo: nil, repeats: true)
        t.tolerance = 0.5
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    @objc private func poll() {
        guard let blob = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(blob)?.takeRetainedValue() as? [CFTypeRef] else { return }

        var found = false
        for source in list {
            guard let description = IOPSGetPowerSourceDescription(blob, source)?.takeUnretainedValue() as? [String: Any],
                  (description[kIOPSTypeKey] as? String) == kIOPSInternalBatteryType else { continue }
            found = true
            let current = description[kIOPSCurrentCapacityKey] as? Int ?? 0
            let maximum = description[kIOPSMaxCapacityKey] as? Int ?? 100
            let newLevel = maximum > 0 ? Int((Double(current) / Double(maximum) * 100).rounded()) : current
            let charging = description[kIOPSIsChargingKey] as? Bool ?? false
            let ac = (description[kIOPSPowerSourceStateKey] as? String) == kIOPSACPowerValue

            if initialized && ac && !onAC { plugEvent = Date() }
            if initialized && !ac && [20, 10].contains(where: { newLevel <= $0 && level > $0 }) {
                lowBatteryEvent = Date()
            }
            if initialized && ac && newLevel >= 100 && level < 100 { fullChargeEvent = Date() }
            if level != newLevel { level = newLevel }
            if isCharging != charging { isCharging = charging }
            if onAC != ac { onAC = ac }
            break
        }
        if hasBattery != found { hasBattery = found }
        initialized = true
    }
}
