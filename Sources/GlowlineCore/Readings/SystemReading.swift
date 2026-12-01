import Foundation

public struct CPUTicks: Equatable, Sendable {
    public var user: UInt64
    public var system: UInt64
    public var idle: UInt64
    public var nice: UInt64

    public init(user: UInt64, system: UInt64, idle: UInt64, nice: UInt64) {
        self.user = user
        self.system = system
        self.idle = idle
        self.nice = nice
    }

    public var total: UInt64 { user &+ system &+ idle &+ nice }
}

public struct MemoryPages: Equatable, Sendable {
    public var active: UInt64
    public var wired: UInt64
    public var compressed: UInt64
    public var pageSize: UInt64
    public var physical: UInt64

    public init(active: UInt64, wired: UInt64, compressed: UInt64, pageSize: UInt64, physical: UInt64) {
        self.active = active
        self.wired = wired
        self.compressed = compressed
        self.pageSize = pageSize
        self.physical = physical
    }
}

public enum MemoryPressure: String, Sendable {
    case normal, warning, critical

    public init(level: Int) {
        switch level {
        case 4: self = .critical
        case 2: self = .warning
        default: self = .normal
        }
    }
}

public enum ThermalLevel: String, Sendable {
    case nominal, fair, serious, critical
}

public struct SystemState: Equatable, Sendable {
    public var cpu: Double?
    public var memoryUsed: Double?
    public var pressure: MemoryPressure
    public var diskFree: Double?
    public var diskTotal: Double?
    public var thermal: ThermalLevel

    public init(cpu: Double?, memoryUsed: Double?, pressure: MemoryPressure, diskFree: Double?, diskTotal: Double?, thermal: ThermalLevel) {
        self.cpu = cpu
        self.memoryUsed = memoryUsed
        self.pressure = pressure
        self.diskFree = diskFree
        self.diskTotal = diskTotal
        self.thermal = thermal
    }
}

public enum SystemReading {
    public static let source = "system"

    public static func cpuPercent(from a: CPUTicks, to b: CPUTicks) -> Double? {
        guard b.total > a.total, b.idle >= a.idle else { return nil }
        let total = Double(b.total - a.total)
        let idle = Double(b.idle - a.idle)
        return min(100, max(0, (1 - idle / total) * 100))
    }

    public static func memoryPercent(_ m: MemoryPages) -> Double? {
        guard m.physical > 0 else { return nil }
        let used = Double(m.active + m.wired + m.compressed) * Double(m.pageSize)
        return min(100, max(0, used / Double(m.physical) * 100))
    }

    public static func readings(_ s: SystemState) -> [Reading] {
        var out: [Reading] = []
        if let c = s.cpu {
            out.append(Reading(id: "cpu", label: "CPU", value: c, text: ReadingFormat.percent(c), unit: "%", icon: "🧠", nature: .gauge))
        }
        if let m = s.memoryUsed {
            let icon = s.pressure == .normal ? "💾" : "⚠️"
            out.append(Reading(id: "memory", label: "MEM", value: m, text: ReadingFormat.percent(m), unit: "%", icon: icon, nature: .gauge))
        }
        let level: Double = s.pressure == .critical ? 2 : (s.pressure == .warning ? 1 : 0)
        out.append(Reading(id: "pressure", label: "MEM PRESSURE", value: level, text: s.pressure.rawValue.uppercased(), icon: level == 0 ? "🟢" : (level == 1 ? "🟠" : "🔴"),
                           nature: .state, states: ["NORMAL", "WARNING", "CRITICAL"], phrase: "MEM PRESSURE " + s.pressure.rawValue.uppercased()))
        if let f = s.diskFree {
            out.append(Reading(id: "disk", label: "DISK FREE", value: f / 1_000_000_000, text: ReadingFormat.bytes(f), unit: "GB", icon: "💽", nature: .gauge))
        }
        let heat: Double
        switch s.thermal {
        case .nominal: heat = 0
        case .fair: heat = 1
        case .serious: heat = 2
        case .critical: heat = 3
        }
        out.append(Reading(id: "thermal", label: "THERMAL", value: heat, text: s.thermal.rawValue.uppercased(), icon: heat >= 2 ? "🔥" : "🌡️",
                           nature: .state, states: ["NOMINAL", "FAIR", "SERIOUS", "CRITICAL"], phrase: "THERMAL " + s.thermal.rawValue.uppercased()))
        return out
    }
}
