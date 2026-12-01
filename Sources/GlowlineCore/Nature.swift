import Foundation

public enum Nature: String, Codable, CaseIterable, Sendable {
    case quantity, gauge, state

    static let builtInStates: [String: [String]] = [
        "network/vpn": ["OFF", "ON"],
        "network/online": NetworkReading.linkNames,
        "system/pressure": ["NORMAL", "WARNING", "CRITICAL"],
        "system/thermal": ["NOMINAL", "FAIR", "SERIOUS", "CRITICAL"],
        "battery/charging": ["BATTERY", "CHARGING"],
        "battery/lowPower": ["OFF", "ON"],
        "health/charging": ["OFF", "ON"],
        "health/lowPower": ["OFF", "ON"],
        "focus/phase": ["IDLE", "FOCUS", "BREAK"],
    ]

    public static func states(source: String, id: String, declared: [String]?) -> [String]? {
        if let declared, !declared.isEmpty { return declared }
        return builtInStates[source + "/" + id]
    }

    public static func of(source: String, id: String, metric: String?, goal: Double?, declared: Nature?) -> Nature {
        if let declared { return declared }
        if builtInStates[source + "/" + (metric ?? id)] != nil || builtInStates[source + "/" + id] != nil { return .state }
        return SeriesKind.of(source: source, id: id, metric: metric, goal: goal) == .total ? .quantity : .gauge
    }

    public var seriesKind: SeriesKind {
        switch self {
        case .quantity: return .total
        case .gauge: return .gauge
        case .state: return .state
        }
    }
}

public enum StateTone: String, Sendable {
    case off, on, good, warn, high, bad, other

    public static func of(_ name: String, index: Int, count: Int) -> StateTone {
        switch name.uppercased() {
        case "OFF", "OFFLINE", "NONE", "NO", "DOWN", "IDLE", "STOPPED": return .off
        case "ON", "YES", "UP": return count <= 2 ? .on : .other
        case "NORMAL", "NOMINAL", "OK", "GOOD", "HEALTHY": return .good
        case "FAIR", "WARNING", "WARN", "DEGRADED": return .warn
        case "SERIOUS", "HIGH": return .high
        case "CRITICAL", "ERROR", "FAILED", "BAD": return .bad
        default: return count == 2 && index == 0 ? .off : .other
        }
    }
}

public struct StateSpan: Equatable, Sendable {
    public var start: Date
    public var end: Date
    public var state: Int

    public init(start: Date, end: Date, state: Int) {
        self.start = start
        self.end = end
        self.state = state
    }

    public var seconds: TimeInterval { max(0, end.timeIntervalSince(start)) }
    public var known: Bool { state >= 0 }
}

public struct StateShare: Equatable, Sendable {
    public var state: Int
    public var seconds: TimeInterval
    public var share: Double
}

public struct StateDay: Equatable, Sendable, Identifiable {
    public var id: Int
    public var start: Date
    public var end: Date
    public var spans: [StateSpan]
    public var shares: [StateShare]

    public var known: TimeInterval { shares.reduce(0) { $0 + $1.seconds } }
    public var top: StateShare? { shares.max { $0.seconds < $1.seconds } }

    public func share(of state: Int) -> Double? {
        guard known > 0 else { return nil }
        return shares.first { $0.state == state }?.share ?? 0
    }
}

public struct StateChange: Equatable, Sendable {
    public var at: Date
    public var from: Int
    public var to: Int
}

public enum StateTimeline {
    public static let unknown = -1

    public static func spans(_ transitions: [SeriesPoint], from: Date, to: Date, seen: Date?) -> [StateSpan] {
        guard to > from else { return [] }
        let a = Int(from.timeIntervalSince1970)
        let limit = min(to, seen ?? to)
        let b = Int(limit.timeIntervalSince1970)
        var out: [StateSpan] = []
        func push(_ s: Int, _ e: Int, _ state: Int) {
            let lo = max(s, a)
            let hi = min(e, b)
            guard hi > lo else { return }
            if let last = out.last, last.state == state, Int(last.end.timeIntervalSince1970) == lo {
                out[out.count - 1].end = Date(timeIntervalSince1970: TimeInterval(hi))
            } else {
                out.append(StateSpan(start: Date(timeIntervalSince1970: TimeInterval(lo)), end: Date(timeIntervalSince1970: TimeInterval(hi)), state: state))
            }
        }
        for (i, t) in transitions.enumerated() {
            let end = i + 1 < transitions.count ? transitions[i + 1].t : b
            if end <= a { continue }
            if t.t >= b { break }
            push(t.t, end, Int(t.v.rounded()))
        }
        return out
    }

    public static func shares(_ spans: [StateSpan]) -> [StateShare] {
        var totals: [Int: TimeInterval] = [:]
        for s in spans where s.known { totals[s.state, default: 0] += s.seconds }
        let all = totals.values.reduce(0, +)
        guard all > 0 else { return [] }
        return totals.map { StateShare(state: $0.key, seconds: $0.value, share: $0.value / all) }.sorted { $0.seconds == $1.seconds ? $0.state < $1.state : $0.seconds > $1.seconds }
    }

    public static func changes(_ spans: [StateSpan]) -> [StateChange] {
        var out: [StateChange] = []
        var before: Int?
        for s in spans where s.known {
            if let b = before, b != s.state { out.append(StateChange(at: s.start, from: b, to: s.state)) }
            before = s.state
        }
        return out
    }

    public static func current(_ transitions: [SeriesPoint]) -> (state: Int, since: Date)? {
        guard let last = transitions.last, last.v >= 0 else { return nil }
        return (Int(last.v.rounded()), Date(timeIntervalSince1970: TimeInterval(last.t)))
    }

    public static func days(_ transitions: [SeriesPoint], count: Int, now: Date, seen: Date?, calendar: Calendar) -> [StateDay] {
        guard count > 0 else { return [] }
        let today = calendar.startOfDay(for: now)
        var out: [StateDay] = []
        for i in 0..<count {
            guard let start = calendar.date(byAdding: .day, value: -(count - 1 - i), to: today),
                  let next = calendar.date(byAdding: .day, value: 1, to: start) else { continue }
            let s = spans(transitions, from: start, to: min(next, now), seen: seen)
            out.append(StateDay(id: i, start: start, end: next, spans: s, shares: shares(s)))
        }
        return out
    }

    public static func firstDay(_ transitions: [SeriesPoint], calendar: Calendar) -> Date? {
        transitions.first { $0.v >= 0 }.map { calendar.startOfDay(for: Date(timeIntervalSince1970: TimeInterval($0.t))) }
    }

    public static func length(_ seconds: TimeInterval) -> String {
        let s = max(0, Int(seconds.rounded()))
        if s < 60 { return "under a minute" }
        let m = s / 60
        if m < 60 { return "\(m) min" }
        let h = m / 60
        if h < 48 { return m % 60 == 0 ? "\(h) h" : "\(h) h \(m % 60) min" }
        return "\(h / 24) d \(h % 24) h"
    }

    public static func percent(_ share: Double) -> String {
        if share > 0 && share < 0.01 { return "<1%" }
        if share < 1 && share > 0.99 { return ">99%" }
        return "\(Int((share * 100).rounded()))%"
    }
}
