import Foundation

public struct SeriesPoint: Codable, Equatable, Sendable {
    public var t: Int
    public var v: Double

    public init(t: Int, v: Double) {
        self.t = t
        self.v = v
    }
}

public struct SeriesAgg: Codable, Equatable, Sendable {
    public var t: Int
    public var sum: Double
    public var n: Int
    public var lo: Double
    public var hi: Double
    public var last: Double

    public var mean: Double { n > 0 ? sum / Double(n) : last }

    mutating func add(_ v: Double) {
        sum += v
        n += 1
        lo = min(lo, v)
        hi = max(hi, v)
        last = v
    }

    static func first(_ t: Int, _ v: Double) -> SeriesAgg {
        SeriesAgg(t: t, sum: v, n: 1, lo: v, hi: v, last: v)
    }
}

public enum SeriesKind: String, Codable, Sendable {
    case gauge
    case total
    case state

    static let totals: Set<String> = [
        "steps", "energy", "distance", "stand", "exercise", "sleep", "workouts", "mindful", "water", "flights", "sessions", "sitting",
    ]

    public static func of(source: String, id: String, metric: String?, goal: Double?) -> SeriesKind {
        if source == "health" { return totals.contains(metric ?? id) ? .total : .gauge }
        if goal != nil { return .total }
        if source == "sitting" || (source == "focus" && (metric ?? id) == "sessions") { return .total }
        return .gauge
    }
}

public struct LocalSeries: Codable, Equatable, Sendable {
    public static let minuteSpan = 48 * 60
    public static let hourSpan = 90 * 24
    public static let dayLimit = 3660
    public static let transitionLimit = 20000
    public static let gap = 300

    public var source: String
    public var id: String
    public var kind: SeriesKind
    public var unit: String
    public var label: String
    public var minutes: [SeriesPoint]
    public var hours: [SeriesAgg]
    public var days: [SeriesAgg]
    public var transitions: [SeriesPoint]?
    public var states: [String]?
    public var seen: Int?

    public init(source: String, id: String, kind: SeriesKind, unit: String = "", label: String = "") {
        self.source = source
        self.id = id
        self.kind = kind
        self.unit = unit
        self.label = label
        minutes = []
        hours = []
        days = []
    }

    public var isEmpty: Bool { days.isEmpty && hours.isEmpty && minutes.isEmpty && (transitions ?? []).isEmpty }

    public var points: Int { minutes.count + hours.count + days.count + (transitions?.count ?? 0) }

    public var since: Date? {
        if kind == .state {
            return transitions?.first { $0.v >= 0 }.map { Date(timeIntervalSince1970: TimeInterval($0.t)) }
        }
        var first: Int?
        if let m = minutes.first { first = m.t * 60 }
        if let h = hours.first { first = Swift.min(first ?? Int.max, h.t * 3600) }
        if let d = days.first, let f = first, d.t < f - 86400 { first = d.t }
        if first == nil, let d = days.first { first = d.t }
        return first.map { Date(timeIntervalSince1970: TimeInterval($0)) }
    }

    public var seenAt: Date? { seen.map { Date(timeIntervalSince1970: TimeInterval($0)) } }

    public mutating func recordState(_ value: Double, at now: Date) {
        guard value.isFinite else { return }
        if kind != .state { migrateToState() }
        let stamp = Int(now.timeIntervalSince1970)
        let state = Double(Int(value.rounded()))
        var list = transitions ?? []
        if let last = list.last, last.t > stamp { return }
        if let seen, stamp - seen > LocalSeries.gap, let last = list.last, last.v >= 0 {
            list.append(SeriesPoint(t: Swift.max(last.t + 1, Swift.min(seen + 60, stamp - 1)), v: Double(StateTimeline.unknown)))
        }
        if list.last?.v != state { list.append(SeriesPoint(t: stamp, v: state)) }
        if list.count > LocalSeries.transitionLimit { list.removeFirst(list.count - LocalSeries.transitionLimit) }
        transitions = list
        seen = stamp
    }

    public mutating func migrateToState() {
        guard kind != .state else { return }
        var list: [SeriesPoint] = []
        var end: Int?
        func push(_ t: Int, _ v: Double) {
            if let last = list.last {
                if last.v == v { return }
                if t <= last.t { return }
            }
            list.append(SeriesPoint(t: t, v: v))
        }
        let firstMinute = minutes.first.map { $0.t * 60 }
        for h in hours {
            let start = h.t * 3600
            if let f = firstMinute, start + 3600 > f { break }
            if let e = end, start > e { push(e, Double(StateTimeline.unknown)) }
            push(start, h.lo == h.hi ? Double(Int(h.lo.rounded())) : Double(StateTimeline.unknown))
            end = start + 3600
        }
        for m in minutes {
            let at = m.t * 60
            if let e = end, at - e > LocalSeries.gap { push(e, Double(StateTimeline.unknown)) }
            push(at, Double(Int(m.v.rounded())))
            end = at + 60
        }
        kind = .state
        transitions = list
        seen = end.map { $0 - 60 } ?? seen
        minutes = []
        hours = []
        days = []
    }

    public mutating func record(_ value: Double, at now: Date, calendar: Calendar) {
        guard value.isFinite else { return }
        let stamp = Int(now.timeIntervalSince1970)
        let minute = stamp / 60
        if let last = minutes.last, last.t >= minute {
            if last.t == minute { minutes[minutes.count - 1].v = value }
        } else {
            minutes.append(SeriesPoint(t: minute, v: value))
        }
        if let first = minutes.first, first.t < minute - LocalSeries.minuteSpan {
            minutes.removeAll { $0.t < minute - LocalSeries.minuteSpan }
        }
        let hour = stamp / 3600
        if let last = hours.last, last.t >= hour {
            if last.t == hour { hours[hours.count - 1].add(value) }
        } else {
            hours.append(.first(hour, value))
        }
        if let first = hours.first, first.t < hour - LocalSeries.hourSpan {
            hours.removeAll { $0.t < hour - LocalSeries.hourSpan }
        }
        let day = Int(calendar.startOfDay(for: now).timeIntervalSince1970)
        if let last = days.last, last.t >= day {
            if last.t == day { days[days.count - 1].add(value) }
        } else {
            days.append(.first(day, value))
        }
        if days.count > LocalSeries.dayLimit { days.removeFirst(days.count - LocalSeries.dayLimit) }
    }

    public func chart(now: Date, calendar: Calendar, hourDays: Int = 14) -> LocalChart? {
        guard let firstDay = days.first else { return nil }
        let start = Date(timeIntervalSince1970: TimeInterval(firstDay.t))
        let today = calendar.startOfDay(for: now)
        let count = max(0, calendar.dateComponents([.day], from: start, to: today).day ?? 0) + 1
        var byDay: [Int: SeriesAgg] = [:]
        for d in days {
            let i = calendar.dateComponents([.day], from: start, to: Date(timeIntervalSince1970: TimeInterval(d.t))).day ?? -1
            if i >= 0 && i < count { byDay[i] = d }
        }
        var out = LocalChart(kind: kind, firstDay: start, daily: Array(repeating: nil, count: count))
        if kind == .gauge {
            out.dailyLow = Array(repeating: nil, count: count)
            out.dailyHigh = Array(repeating: nil, count: count)
        }
        for (i, d) in byDay {
            if kind == .total {
                out.daily[i] = d.hi
            } else {
                out.daily[i] = d.mean
                out.dailyLow?[i] = d.lo
                out.dailyHigh?[i] = d.hi
            }
        }
        let hourStart = calendar.date(byAdding: .day, value: -(hourDays - 1), to: today) ?? today
        let firstHour = Int(hourStart.timeIntervalSince1970) / 3600
        let slots = max(0, Int(now.timeIntervalSince1970) / 3600 - firstHour) + 1
        var hourly: [Double?] = Array(repeating: nil, count: slots)
        var low: [Double?] = Array(repeating: nil, count: slots)
        var high: [Double?] = Array(repeating: nil, count: slots)
        var any = false
        var before: (day: Date, top: Double)?
        for h in hours {
            let at = Date(timeIntervalSince1970: TimeInterval(h.t * 3600))
            let day = calendar.startOfDay(for: at.addingTimeInterval(1))
            let i = h.t - firstHour
            if kind == .total {
                let base = before.flatMap { $0.day == day ? $0.top : nil } ?? 0
                if i >= 0 && i < slots {
                    hourly[i] = max(0, h.hi - base)
                    any = true
                }
                before = (day, max(h.hi, base))
            } else if i >= 0 && i < slots {
                hourly[i] = h.mean
                low[i] = h.lo
                high[i] = h.hi
                any = true
            }
        }
        if any {
            out.hourlyStart = Date(timeIntervalSince1970: TimeInterval(firstHour * 3600))
            out.hourly = hourly
            if kind == .gauge {
                out.hourlyLow = low
                out.hourlyHigh = high
            }
        }
        return out
    }
}

public struct LocalChart: Equatable, Sendable {
    public var kind: SeriesKind
    public var firstDay: Date
    public var daily: [Double?]
    public var dailyLow: [Double?]?
    public var dailyHigh: [Double?]?
    public var hourlyStart: Date?
    public var hourly: [Double?]?
    public var hourlyLow: [Double?]?
    public var hourlyHigh: [Double?]?
}

public struct HistoryPrefs: Codable, Equatable, Sendable {
    public var keep: Bool
    public var noChart: [String]

    public init(keep: Bool = true, noChart: [String] = []) {
        self.keep = keep
        self.noChart = noChart
    }

    public static func name(_ source: String, _ id: String) -> String { source + "/" + id }

    public func chartOn(_ source: String, _ id: String) -> Bool {
        !noChart.contains(HistoryPrefs.name(source, id))
    }

    public mutating func setChart(_ source: String, _ id: String, _ on: Bool) {
        let n = HistoryPrefs.name(source, id)
        noChart.removeAll { $0 == n }
        if !on { noChart.append(n) }
        noChart.sort()
    }

    public static func decode(_ data: Data) -> HistoryPrefs? {
        guard let o = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { return nil }
        return HistoryPrefs(keep: o["keep"] as? Bool ?? true, noChart: (o["noChart"] as? [String] ?? []).sorted())
    }

    public var data: Data {
        (try? JSONSerialization.data(withJSONObject: ["keep": keep, "noChart": noChart], options: [.prettyPrinted, .sortedKeys])) ?? Data()
    }
}

public struct LocalHistoryBook: Sendable {
    public static let perSource = 24
    public static let overall = 240

    public private(set) var series: [String: LocalSeries] = [:]
    public private(set) var dirty: Set<String> = []

    public init() {}

    public static func key(_ source: String, _ id: String) -> String { source + "\u{1f}" + id }

    public static func fileName(_ key: String) -> String {
        let safe = key.unicodeScalars.map { s -> String in
            let c = Character(s)
            return (c.isASCII && (c.isLetter || c.isNumber || c == "-" || c == ".")) ? String(c) : "_"
        }.joined()
        var hash: UInt64 = 1469598103934665603
        for b in key.utf8 { hash = (hash ^ UInt64(b)) &* 1099511628211 }
        return String(safe.prefix(60)) + "-" + String(hash, radix: 16) + ".json"
    }

    public mutating func load(_ s: LocalSeries) {
        series[LocalHistoryBook.key(s.source, s.id)] = s
    }

    public func has(_ source: String, _ id: String) -> Bool {
        !(series[LocalHistoryBook.key(source, id)]?.isEmpty ?? true)
    }

    public func get(_ source: String, _ id: String) -> LocalSeries? {
        series[LocalHistoryBook.key(source, id)]
    }

    @discardableResult
    public mutating func record(source: String, id: String, metric: String?, value: Double, unit: String?, label: String?, goal: Double?,
                                nature: Nature? = nil, states: [String]? = nil, at now: Date, calendar: Calendar) -> Bool {
        let key = LocalHistoryBook.key(source, id)
        var s: LocalSeries
        if let existing = series[key] {
            s = existing
        } else {
            guard series.count < LocalHistoryBook.overall,
                  series.values.filter({ $0.source == source }).count < LocalHistoryBook.perSource else { return false }
            s = LocalSeries(source: source, id: id, kind: Nature.of(source: source, id: id, metric: metric, goal: goal, declared: nature).seriesKind)
        }
        if let unit, !unit.isEmpty { s.unit = unit }
        if let label, !label.isEmpty { s.label = label }
        let state = Nature.of(source: source, id: id, metric: metric, goal: goal, declared: nature) == .state
        if state {
            if let names = Nature.states(source: source, id: id, declared: states) { s.states = names }
            s.recordState(value, at: now)
        } else if s.kind == .state {
            return false
        } else {
            s.record(value, at: now, calendar: calendar)
        }
        series[key] = s
        dirty.insert(key)
        return true
    }

    public mutating func takeDirty() -> [LocalSeries] {
        let out = dirty.compactMap { series[$0] }
        dirty = []
        return out
    }

    public mutating func clear() {
        series = [:]
        dirty = []
    }

    public var totals: (series: Int, points: Int) {
        (series.count, series.values.reduce(0) { $0 + $1.points })
    }
}
