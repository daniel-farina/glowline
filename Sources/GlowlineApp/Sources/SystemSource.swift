import Darwin
import Foundation
import GlowlineCore

final class SystemSource: BuiltInReadingSource {
    let sourceID = SystemReading.source
    let title = "System"
    let summary = "Processor load, memory use and pressure, free disk space, thermal state"
    let interval: TimeInterval = 5
    let defaultEnabled = false
    private var last: CPUTicks?

    func read() -> [Reading] {
        let now = SystemSource.ticks()
        var cpu: Double?
        if let a = last, let b = now { cpu = SystemReading.cpuPercent(from: a, to: b) }
        if let now { last = now }
        let disk = SystemSource.disk()
        let state = SystemState(cpu: cpu, memoryUsed: SystemSource.memory().flatMap(SystemReading.memoryPercent),
                                pressure: SystemSource.pressure(), diskFree: disk?.free, diskTotal: disk?.total,
                                thermal: SystemSource.thermal())
        return SystemReading.readings(state)
    }

    static func ticks() -> CPUTicks? {
        var info = host_cpu_load_info()
        var count = mach_msg_type_number_t(MemoryLayout<host_cpu_load_info>.stride / MemoryLayout<integer_t>.stride)
        let r = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { host_statistics(mach_host_self(), HOST_CPU_LOAD_INFO, $0, &count) }
        }
        guard r == KERN_SUCCESS else { return nil }
        return CPUTicks(user: UInt64(info.cpu_ticks.0), system: UInt64(info.cpu_ticks.1), idle: UInt64(info.cpu_ticks.2), nice: UInt64(info.cpu_ticks.3))
    }

    static func memory() -> MemoryPages? {
        var info = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64>.stride / MemoryLayout<integer_t>.stride)
        let r = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &count) }
        }
        guard r == KERN_SUCCESS else { return nil }
        var size: vm_size_t = 0
        host_page_size(mach_host_self(), &size)
        return MemoryPages(active: UInt64(info.active_count), wired: UInt64(info.wire_count), compressed: UInt64(info.compressor_page_count),
                           pageSize: UInt64(size), physical: ProcessInfo.processInfo.physicalMemory)
    }

    static func pressure() -> MemoryPressure {
        var level: Int32 = 0
        var size = MemoryLayout<Int32>.size
        guard sysctlbyname("kern.memorystatus_vm_pressure_level", &level, &size, nil, 0) == 0 else { return .normal }
        return MemoryPressure(level: Int(level))
    }

    static func disk() -> (free: Double, total: Double)? {
        let url = URL(fileURLWithPath: "/")
        guard let v = try? url.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey, .volumeTotalCapacityKey]),
              let free = v.volumeAvailableCapacityForImportantUsage, let total = v.volumeTotalCapacity else { return nil }
        return (Double(free), Double(total))
    }

    static func thermal() -> ThermalLevel {
        switch ProcessInfo.processInfo.thermalState {
        case .nominal: return .nominal
        case .fair: return .fair
        case .serious: return .serious
        case .critical: return .critical
        @unknown default: return .nominal
        }
    }
}
