import Foundation

public enum WaterUnit: String, CaseIterable, Sendable {
    case auto, metric, us

    public static let key = "waterUnit"

    private static let lock = NSLock()
    nonisolated(unsafe) private static var chosen: WaterUnit = .auto

    public static var current: WaterUnit {
        get {
            lock.lock()
            defer { lock.unlock() }
            return chosen
        }
        set {
            lock.lock()
            chosen = newValue
            lock.unlock()
        }
    }

    public static func load(_ defaults: UserDefaults) {
        current = WaterUnit(rawValue: defaults.string(forKey: key) ?? "") ?? .auto
    }

    public func resolved(_ base: Locale = .current) -> WaterUnit {
        switch self {
        case .auto: return base.measurementSystem == .us ? .us : .metric
        case .metric, .us: return self
        }
    }

    public var flipped: WaterUnit {
        resolved() == .us ? .metric : .us
    }

    public var short: String {
        resolved() == .us ? "oz" : "L"
    }

    public static func locale(_ base: Locale = .current) -> Locale {
        let unit = current
        guard unit != .auto else { return base }
        var parts = Locale.Components(locale: base)
        parts.measurementSystem = unit == .us ? .us : .metric
        return Locale(components: parts)
    }
}
