import Foundation

public struct BatteryState: Equatable, Sendable {
    public var percent: Int
    public var charging: Bool
    public var plugged: Bool

    public init(percent: Int, charging: Bool, plugged: Bool) {
        self.percent = percent
        self.charging = charging
        self.plugged = plugged
    }
}

public struct AccessoryBattery: Equatable, Sendable {
    public enum Sort: String, Sendable {
        case keyboard, mouse, trackpad, other
    }

    public var sort: Sort
    public var percent: Int

    public init(sort: Sort, percent: Int) {
        self.sort = sort
        self.percent = percent
    }

    public static func sort(product: String) -> Sort {
        let p = product.lowercased()
        if p.contains("keyboard") { return .keyboard }
        if p.contains("trackpad") { return .trackpad }
        if p.contains("mouse") { return .mouse }
        return .other
    }
}

public enum BatteryReading {
    public static let source = "battery"
    public static let lowAt = 20

    public static func percent(current: Int, capacity: Int) -> Int? {
        guard capacity > 0, current >= 0 else { return nil }
        return min(100, max(0, Int((Double(current) / Double(capacity) * 100).rounded())))
    }

    public static func reading(_ s: BatteryState) -> Reading {
        let icon = s.charging ? "⚡" : (s.percent <= lowAt && !s.plugged ? "🪫" : "🔋")
        let label = s.charging ? "CHARGING" : (s.plugged ? "PLUGGED" : "BATTERY")
        return Reading(id: "battery", label: label, value: Double(s.percent), text: "\(s.percent)%", unit: "%", icon: icon, nature: .gauge)
    }

    public static func readings(_ list: [AccessoryBattery]) -> [Reading] {
        var seen: [AccessoryBattery.Sort: Int] = [:]
        return list.map { a in
            let n = seen[a.sort, default: 0]
            seen[a.sort] = n + 1
            let icon: String
            switch a.sort {
            case .keyboard: icon = "⌨️"
            case .mouse, .trackpad: icon = "🖱️"
            case .other: icon = "🔋"
            }
            let id = n == 0 ? a.sort.rawValue : "\(a.sort.rawValue)\(n + 1)"
            return Reading(id: "battery.\(id)", label: a.sort.rawValue.uppercased(), value: Double(a.percent), text: "\(a.percent)%", unit: "%", icon: icon, nature: .gauge)
        }
    }
}
