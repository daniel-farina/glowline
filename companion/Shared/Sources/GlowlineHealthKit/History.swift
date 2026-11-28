import Foundation

public enum HistoryStyle: String, Codable, Sendable {
    case sum
    case range
}

public struct MetricHistory: Codable, Equatable, Sendable {
    public static let dayLimit = 3660
    public static let hourLimit = 14 * 24

    public var metric: String
    public var style: HistoryStyle
    public var unit: String
    public var timeZone: String
    public var firstDay: String
    public var daily: [Double?]
    public var dailyLow: [Double?]?
    public var dailyHigh: [Double?]?
    public var counts: [Double?]?
    public var hourlyStart: Date?
    public var hourly: [Double?]?
    public var hourlyLow: [Double?]?
    public var hourlyHigh: [Double?]?
    public var updatedAt: Date

    public init(metric: String, style: HistoryStyle, unit: String, timeZone: String, firstDay: String, daily: [Double?],
                dailyLow: [Double?]? = nil, dailyHigh: [Double?]? = nil, counts: [Double?]? = nil, hourlyStart: Date? = nil,
                hourly: [Double?]? = nil, hourlyLow: [Double?]? = nil, hourlyHigh: [Double?]? = nil, updatedAt: Date) {
        self.metric = metric
        self.style = style
        self.unit = unit
        self.timeZone = timeZone
        self.firstDay = firstDay
        self.daily = daily
        self.dailyLow = dailyLow
        self.dailyHigh = dailyHigh
        self.counts = counts
        self.hourlyStart = hourlyStart
        self.hourly = hourly
        self.hourlyLow = hourlyLow
        self.hourlyHigh = hourlyHigh
        self.updatedAt = updatedAt
    }

    public var calendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: timeZone) ?? .current
        return c
    }

    public static func dayName(_ date: Date, calendar: Calendar) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    public static func day(named name: String, calendar: Calendar) -> Date? {
        let parts = name.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        return calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2]))
    }

    public var start: Date {
        MetricHistory.day(named: firstDay, calendar: calendar) ?? Date(timeIntervalSince1970: 0)
    }

    public func date(ofDay index: Int) -> Date {
        calendar.date(byAdding: .day, value: index, to: start) ?? start
    }

    public func index(of date: Date) -> Int {
        let c = calendar
        return c.dateComponents([.day], from: start, to: c.startOfDay(for: date)).day ?? 0
    }

    public func value(day index: Int) -> Double? {
        index >= 0 && index < daily.count ? daily[index] : nil
    }

    public func low(day index: Int) -> Double? {
        guard let a = dailyLow, index >= 0, index < a.count else { return nil }
        return a[index]
    }

    public func high(day index: Int) -> Double? {
        guard let a = dailyHigh, index >= 0, index < a.count else { return nil }
        return a[index]
    }

    public func hourIndex(of date: Date) -> Int? {
        guard let hourlyStart else { return nil }
        return Int((date.timeIntervalSince(hourlyStart) / 3600).rounded(.down))
    }

    public func value(hour index: Int) -> Double? {
        guard let a = hourly, index >= 0, index < a.count else { return nil }
        return a[index]
    }

    public var hasData: Bool {
        daily.contains { $0 != nil } || (hourly ?? []).contains { $0 != nil }
    }

    public var dayCount: Int {
        daily.reduce(0) { $0 + ($1 == nil ? 0 : 1) }
    }

    public func trimmed() -> MetricHistory {
        var out = self
        let lead = daily.firstIndex { $0 != nil } ?? daily.count
        let drop = max(lead, daily.count - MetricHistory.dayLimit)
        if drop > 0 {
            out.firstDay = MetricHistory.dayName(date(ofDay: drop), calendar: calendar)
            out.daily = Array(daily.dropFirst(drop))
            out.dailyLow = dailyLow.map { Array($0.dropFirst(drop)) }
            out.dailyHigh = dailyHigh.map { Array($0.dropFirst(drop)) }
            out.counts = counts.map { Array($0.dropFirst(drop)) }
        }
        if let h = hourly, h.count > MetricHistory.hourLimit, let s = hourlyStart {
            let cut = h.count - MetricHistory.hourLimit
            out.hourlyStart = s.addingTimeInterval(Double(cut) * 3600)
            out.hourly = Array(h.dropFirst(cut))
            out.hourlyLow = hourlyLow.map { Array($0.dropFirst(cut)) }
            out.hourlyHigh = hourlyHigh.map { Array($0.dropFirst(cut)) }
        }
        return out
    }

    public func merged(with newer: MetricHistory) -> MetricHistory {
        guard newer.metric == metric, newer.timeZone == timeZone, newer.style == style else { return newer.trimmed() }
        let at = index(of: newer.start)
        guard at > 0 else { return newer.trimmed() }
        func join(_ old: [Double?]?, _ new: [Double?]?, need: Bool) -> [Double?]? {
            guard need || old != nil || new != nil else { return nil }
            var head = Array((old ?? []).prefix(at))
            if head.count < at { head += Array(repeating: nil, count: at - head.count) }
            var tail = new ?? []
            if tail.count < newer.daily.count { tail += Array(repeating: nil, count: newer.daily.count - tail.count) }
            return head + tail
        }
        var out = newer
        out.firstDay = firstDay
        out.daily = join(daily, newer.daily, need: true) ?? []
        out.dailyLow = join(dailyLow, newer.dailyLow, need: false)
        out.dailyHigh = join(dailyHigh, newer.dailyHigh, need: false)
        out.counts = join(counts, newer.counts, need: false)
        if newer.hourly == nil {
            out.hourlyStart = hourlyStart
            out.hourly = hourly
            out.hourlyLow = hourlyLow
            out.hourlyHigh = hourlyHigh
        }
        return out.trimmed()
    }
}

public enum HistoryCodingError: Error {
    case notHistory
}

public enum HistoryCoding {
    static let magic = Data("GLH1".utf8)

    static func rounded(_ a: [Double?]?) -> [Double?]? {
        a.map { $0.map { v in v.map { ($0 * 10).rounded() / 10 } } }
    }

    public static func encode(_ history: MetricHistory) throws -> Data {
        var h = history
        h.daily = rounded(h.daily) ?? []
        h.dailyLow = rounded(h.dailyLow)
        h.dailyHigh = rounded(h.dailyHigh)
        h.counts = rounded(h.counts)
        h.hourly = rounded(h.hourly)
        h.hourlyLow = rounded(h.hourlyLow)
        h.hourlyHigh = rounded(h.hourlyHigh)
        let e = JSONEncoder()
        e.dateEncodingStrategy = .secondsSince1970
        let json = try e.encode(h)
        let packed = try (json as NSData).compressed(using: .zlib) as Data
        return magic + packed
    }

    public static func decode(_ data: Data) throws -> MetricHistory {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .secondsSince1970
        if data.count > magic.count, data.prefix(magic.count) == magic {
            let body = data.subdata(in: magic.count..<data.count)
            let json = try (body as NSData).decompressed(using: .zlib) as Data
            return try d.decode(MetricHistory.self, from: json)
        }
        guard data.first == UInt8(ascii: "{") else { throw HistoryCodingError.notHistory }
        return try d.decode(MetricHistory.self, from: data)
    }
}

public struct HistoryDisplay: Equatable, Sendable {
    public var scale: Double
    public var unit: String
    public var decimals: Int

    public init(scale: Double, unit: String, decimals: Int) {
        self.scale = scale
        self.unit = unit
        self.decimals = decimals
    }

    public static func of(metric: String, unit: String, locale: Locale = .current) -> HistoryDisplay {
        switch HealthMetric(rawValue: metric) {
        case .distance:
            let u = DistanceUnit(locale: locale)
            return HistoryDisplay(scale: u == .miles ? 1 / 1609.344 : 1 / 1000, unit: u == .miles ? "mi" : "km", decimals: 1)
        case .water:
            if locale.measurementSystem == .us { return HistoryDisplay(scale: 1 / 29.5735, unit: "fl oz", decimals: 0) }
            return HistoryDisplay(scale: 1 / 1000, unit: "l", decimals: 1)
        case .sleep:
            return HistoryDisplay(scale: 1 / 60, unit: "h", decimals: 1)
        default:
            return HistoryDisplay(scale: 1, unit: unit, decimals: 0)
        }
    }

    public func text(_ value: Double, locale: Locale = .current) -> String {
        let v = value * scale
        let f = NumberFormatter()
        f.locale = locale
        f.numberStyle = .decimal
        let places = decimals == 0 && abs(v) < 10 && v != v.rounded() ? 1 : decimals
        f.minimumFractionDigits = 0
        f.maximumFractionDigits = places
        return f.string(from: NSNumber(value: v)) ?? String(v)
    }
}
