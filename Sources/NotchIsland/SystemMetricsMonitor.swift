import Foundation
import Darwin

/// Utilisation du processeur et de la mémoire (pour les infos au repos).
/// Ne mesure rien tant qu'aucun côté de l'île n'affiche ces valeurs.
final class SystemMetricsMonitor: NSObject, ObservableObject {
    /// 0…1
    @Published private(set) var cpu: Double = 0
    /// 0…1 (mémoire utilisée par les apps, le système et la compression, comme le Moniteur d'activité)
    @Published private(set) var memory: Double = 0

    private var previousTicks: (user: UInt32, system: UInt32, idle: UInt32, nice: UInt32)?
    private var timer: Timer?

    func start() {
        let t = Timer(timeInterval: 2, target: self, selector: #selector(sample), userInfo: nil, repeats: true)
        t.tolerance = 0.5
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    @objc private func sample() {
        let settings = AppSettings.shared
        let sides = [settings.idleLeft, settings.idleRight]
        if sides.contains(.cpu) { sampleCPU() }
        if sides.contains(.memory) { sampleMemory() }
    }

    private func sampleCPU() {
        var info = host_cpu_load_info()
        var count = mach_msg_type_number_t(MemoryLayout<host_cpu_load_info_data_t>.size / MemoryLayout<integer_t>.size)
        let result = withUnsafeMutablePointer(to: &info) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics(mach_host_self(), HOST_CPU_LOAD_INFO, $0, &count)
            }
        }
        guard result == KERN_SUCCESS else { return }
        let ticks = (user: info.cpu_ticks.0, system: info.cpu_ticks.1, idle: info.cpu_ticks.2, nice: info.cpu_ticks.3)
        defer { previousTicks = ticks }
        guard let previous = previousTicks else { return }
        let user = Double(ticks.user &- previous.user)
        let system = Double(ticks.system &- previous.system)
        let idle = Double(ticks.idle &- previous.idle)
        let nice = Double(ticks.nice &- previous.nice)
        let total = user + system + idle + nice
        guard total > 0 else { return }
        cpu = (total - idle) / total
    }

    private func sampleMemory() {
        var stats = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64_data_t>.size / MemoryLayout<integer_t>.size)
        let result = withUnsafeMutablePointer(to: &stats) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &count)
            }
        }
        guard result == KERN_SUCCESS else { return }
        let pageSize = Double(vm_kernel_page_size)
        let appPages = Double(stats.internal_page_count) - Double(stats.purgeable_count)
        let used = (appPages + Double(stats.wire_count) + Double(stats.compressor_page_count)) * pageSize
        let total = Double(ProcessInfo.processInfo.physicalMemory)
        guard total > 0 else { return }
        memory = min(max(used / total, 0), 1)
    }
}
