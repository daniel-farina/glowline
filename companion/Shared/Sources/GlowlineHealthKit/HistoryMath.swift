import Foundation

public enum HistoryRange: String, CaseIterable, Sendable {
    case day
    case week
    case month
    case year
    case all

    public var title: String {
        switch self {
        case .day: return "Day"
        case .week: return "Week"
        case .month: return "Month"
        case .year: return "Year"
        case .all: return "All"
        }
    }
}

public enum BucketSpan: String, Sendable {
    case hour
    case day
    case month
    case year
}

public struct HistoryBucket: Equatable, Sendable, Identifiable {
    public var id: Int
    public var start: Date
    public var end: Date
    public var value: Double?
    public var low: Double?
    public var high: Double?
    public var days: Int
    public var span: BucketSpan

    public init(id: Int, start: Date, end: Date, value: Double?, low: Double? = nil, high: Double? = nil, days: Int = 0, span: BucketSpan) {
        self.id = id
        self.start = start
        self.end = end
        self.value = value
        self.low = low
        self.high = high
        self.days = days
        self.span = span
    }

    public var middle: Date {
        start.addingTimeInterval(end.timeIntervalSince(start) / 2)
    }
}

public enum HeadlineKind: String, Sendable {
    case total
    case average
    case dailyAverage

    public var title: String {
        switch self {
        case .total: return "Total"
        case .average: return "Average"
        case .dailyAverage: return "Daily average"
        }
    }
}

public struct HistoryStats: Equatable, Sendable {
    public var headline: Double?
    public var kind: HeadlineKind
    public var previous: Double?
    public var change: Double?
    public var bestValue: Double?
    public var bestStart: Date?
    public var bestSpan: BucketSpan
    public var streak: Int?
    public var daysWithData: Int
}

public enum HistoryMath {
    static func mean(_ values: [Double]) -> Double? {
        values.isEmpty ? nil : values.reduce(0, +) / Double(values.count)
    }

    static func gathered(_ h: MetricHistory, _ days: ClosedRange<Int>) -> (values: [Double], lows: [Double], highs: [Double]) {
        var values: [Double] = []
        var lows: [Double] = []
        var highs: [Double] = []
        let lo = max(0, days.lowerBound)
        let hi = min(h.daily.count - 1, days.upperBound)
        guard lo <= hi else { return (values, lows, highs) }
        for i in lo...hi {
            if let v = h.daily[i] { values.append(v) }
            if let v = h.low(day: i) { lows.append(v) }
            if let v = h.high(day: i) { highs.append(v) }
        }
        return (values, lows, highs)
    }

    public static func days(_ h: MetricHistory, range: HistoryRange, now: Date) -> ClosedRange<Int> {
        let today = h.index(of: now)
        let c = h.calendar
        switch range {
        case .day: return today...today
        case .week: return (today - 6)...today
        case .month: return (today - 29)...today
        case .year:
            let month = c.date(from: c.dateComponents([.year, .month], from: now)) ?? now
            let first = c.date(byAdding: .month, value: -11, to: month) ?? month
            return min(h.index(of: first), today)...today
        case .all:
            let lead = h.daily.firstIndex { $0 != nil } ?? 0
            return min(lead, today)...today
        }
    }

    public static func buckets(_ h: MetricHistory, range: HistoryRange, now: Date) -> [HistoryBucket] {
        let c = h.calendar
        let today = h.index(of: now)
        switch range {
        case .day:
            let start = c.startOfDay(for: now)
            return (0..<24).map { hour in
                let s = start.addingTimeInterval(Double(hour) * 3600)
                let i = h.hourIndex(of: s.addingTimeInterval(1))
                let v = i.flatMap { h.value(hour: $0) }
                var low: Double?
                var high: Double?
                if let i, i >= 0 {
                    if let a = h.hourlyLow, i < a.count { low = a[i] }
                    if let a = h.hourlyHigh, i < a.count { high = a[i] }
                }
                return HistoryBucket(id: hour, start: s, end: s.addingTimeInterval(3600), value: v, low: low, high: high, days: v == nil ? 0 : 1, span: .hour)
            }
        case .week, .month:
            let span = days(h, range: range, now: now)
            return span.enumerated().map { n, i in
                let s = h.date(ofDay: i)
                let v = h.value(day: i)
                return HistoryBucket(id: n, start: s, end: h.date(ofDay: i + 1), value: v, low: h.low(day: i), high: h.high(day: i), days: v == nil ? 0 : 1, span: .day)
            }
        case .year:
            let month = c.date(from: c.dateComponents([.year, .month], from: now)) ?? now
            return (0..<12).compactMap { n in
                guard let s = c.date(byAdding: .month, value: n - 11, to: month), let e = c.date(byAdding: .month, value: 1, to: s) else { return nil }
                return rollup(h, id: n, start: s, end: e, today: today, span: .month)
            }
        case .all:
            guard let lead = h.daily.firstIndex(where: { $0 != nil }) else { return [] }
            let first = h.date(ofDay: lead)
            let years = (c.dateComponents([.year], from: first, to: now).year ?? 0) + 1
            if years <= 2 {
                var out: [HistoryBucket] = []
                var s = c.date(from: c.dateComponents([.year, .month], from: first)) ?? first
                var n = 0
                while s <= now, n < 36 {
                    guard let e = c.date(byAdding: .month, value: 1, to: s) else { break }
                    out.append(rollup(h, id: n, start: s, end: e, today: today, span: .month))
                    s = e
                    n += 1
                }
                return out
            }
            var out: [HistoryBucket] = []
            var s = c.date(from: c.dateComponents([.year], from: first)) ?? first
            var n = 0
            while s <= now, n < 40 {
                guard let e = c.date(byAdding: .year, value: 1, to: s) else { break }
                out.append(rollup(h, id: n, start: s, end: e, today: today, span: .year))
                s = e
                n += 1
            }
            return out
        }
    }

    static func rollup(_ h: MetricHistory, id: Int, start: Date, end: Date, today: Int, span: BucketSpan) -> HistoryBucket {
        let a = h.index(of: start)
        let b = min(h.index(of: end) - 1, today)
        guard b >= a else { return HistoryBucket(id: id, start: start, end: end, value: nil, span: span) }
        let g = gathered(h, a...b)
        return HistoryBucket(id: id, start: start, end: end, value: mean(g.values), low: g.lows.min(), high: g.highs.max(), days: g.values.count, span: span)
    }

    static func headline(_ h: MetricHistory, _ days: ClosedRange<Int>, kind: HeadlineKind) -> Double? {
        let g = gathered(h, days)
        guard !g.values.isEmpty else { return nil }
        return kind == .total ? g.values.reduce(0, +) : mean(g.values)
    }

    public static func kind(_ h: MetricHistory, range: HistoryRange) -> HeadlineKind {
        if h.style == .range { return .average }
        switch range {
        case .day, .week, .month: return .total
        case .year, .all: return .dailyAverage
        }
    }

    public static func streak(_ h: MetricHistory, goal: Double, now: Date) -> Int {
        guard goal > 0 else { return 0 }
        var i = h.index(of: now)
        if (h.value(day: i) ?? 0) < goal { i -= 1 }
        var n = 0
        while i >= 0, let v = h.value(day: i), v >= goal {
            n += 1
            i -= 1
        }
        return n
    }

    public static func stats(_ h: MetricHistory, range: HistoryRange, now: Date, goal: Double? = nil) -> HistoryStats {
        let k = kind(h, range: range)
        let span = days(h, range: range, now: now)
        let today = h.index(of: now)
        var headline: Double?
        var previous: Double?
        var bestValue: Double?
        var bestStart: Date?
        var bestSpan = BucketSpan.day
        var count = 0
        if range == .day {
            let hours = buckets(h, range: .day, now: now)
            let values = hours.compactMap(\.value)
            headline = h.value(day: today) ?? (values.isEmpty ? nil : (h.style == .sum ? values.reduce(0, +) : mean(values)))
            previous = h.value(day: today - 1)
            if let best = hours.filter({ $0.value != nil }).max(by: { ($0.value ?? 0) < ($1.value ?? 0) }) {
                bestValue = best.value
                bestStart = best.start
                bestSpan = .hour
            }
            count = headline == nil ? 0 : 1
        } else {
            headline = self.headline(h, span, kind: k)
            let length = span.upperBound - span.lowerBound + 1
            if range != .all {
                previous = self.headline(h, (span.lowerBound - length)...(span.lowerBound - 1), kind: k)
            }
            var best: (Int, Double)?
            let lo = max(0, span.lowerBound)
            let hi = min(h.daily.count - 1, span.upperBound)
            if lo <= hi {
                for i in lo...hi {
                    guard let v = h.value(day: i) else { continue }
                    count += 1
                    if best == nil || v > best!.1 { best = (i, v) }
                }
            }
            if let best {
                bestValue = best.1
                bestStart = h.date(ofDay: best.0)
            }
        }
        var change: Double?
        if let headline, let previous, previous != 0 { change = (headline - previous) / abs(previous) }
        let run = goal.flatMap { $0 > 0 && h.style == .sum ? streak(h, goal: $0, now: now) : nil }
        return HistoryStats(headline: headline, kind: k, previous: previous, change: change, bestValue: bestValue, bestStart: bestStart,
                            bestSpan: bestSpan, streak: run, daysWithData: count)
    }
}
