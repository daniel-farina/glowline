import CloudKit
import Foundation

public enum HistoryCloud {
    public static let recordType = "History"
    public static let metricField = "metric"
    public static let updatedField = "updatedAt"
    public static let bytesField = "bytes"
    public static let dataField = "data"

    public static func recordName(_ metric: String) -> String {
        "history-" + metric
    }

    public static func recordID(_ metric: String) -> CKRecord.ID {
        CKRecord.ID(recordName: recordName(metric))
    }

    public static var metrics: [String] {
        HealthMetric.allCases.filter(\.fromHealth).map(\.rawValue)
    }
}

public protocol HistoryStore: Sendable {
    func load(_ metrics: [String]) async throws -> [MetricHistory]
    func save(_ history: MetricHistory) async throws
    func delete(_ metrics: [String]) async throws
}

public actor MemoryHistoryStore: HistoryStore {
    private var items: [String: Data] = [:]
    private var failure: Error?
    public private(set) var saveCount = 0
    public private(set) var loadCount = 0
    public private(set) var bytes = 0

    public init(_ items: [MetricHistory] = []) {
        for h in items {
            if let d = try? HistoryCoding.encode(h) { self.items[h.metric] = d }
        }
    }

    public func fail(with error: Error?) {
        failure = error
    }

    public func stored() -> [String] {
        items.keys.sorted()
    }

    public func load(_ metrics: [String]) async throws -> [MetricHistory] {
        loadCount += 1
        if let failure { throw failure }
        return metrics.compactMap { items[$0] }.compactMap { try? HistoryCoding.decode($0) }
    }

    public func save(_ history: MetricHistory) async throws {
        if let failure { throw failure }
        let d = try HistoryCoding.encode(history)
        saveCount += 1
        bytes += d.count
        items[history.metric] = d
    }

    public func delete(_ metrics: [String]) async throws {
        if let failure { throw failure }
        for m in metrics { items[m] = nil }
    }
}

public struct CloudHistoryStore: HistoryStore {
    private let containerID: String

    public init(containerID: String) {
        self.containerID = containerID
    }

    private var database: CKDatabase {
        CKContainer(identifier: containerID).privateCloudDatabase
    }

    public func load(_ metrics: [String]) async throws -> [MetricHistory] {
        guard !metrics.isEmpty else { return [] }
        let found = try await database.records(for: metrics.map(HistoryCloud.recordID))
        var out: [MetricHistory] = []
        for metric in metrics {
            guard case .success(let record)? = found[HistoryCloud.recordID(metric)],
                  let asset = record[HistoryCloud.dataField] as? CKAsset, let url = asset.fileURL,
                  let data = try? Data(contentsOf: url), let h = try? HistoryCoding.decode(data) else { continue }
            out.append(h)
        }
        return out
    }

    public func save(_ history: MetricHistory) async throws {
        let data = try HistoryCoding.encode(history)
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("glowline-history-\(history.metric)-\(UUID().uuidString).bin")
        try data.write(to: url, options: [.atomic])
        defer { try? FileManager.default.removeItem(at: url) }
        let record = CKRecord(recordType: HistoryCloud.recordType, recordID: HistoryCloud.recordID(history.metric))
        record[HistoryCloud.metricField] = history.metric as NSString
        record[HistoryCloud.updatedField] = history.updatedAt as NSDate
        record[HistoryCloud.bytesField] = data.count as NSNumber
        record[HistoryCloud.dataField] = CKAsset(fileURL: url)
        let result = try await database.modifyRecords(saving: [record], deleting: [], savePolicy: .allKeys, atomically: true)
        if case .failure(let error)? = result.saveResults[record.recordID] { throw error }
    }

    public func delete(_ metrics: [String]) async throws {
        guard !metrics.isEmpty else { return }
        let result = try await database.modifyRecords(saving: [], deleting: metrics.map(HistoryCloud.recordID), savePolicy: .allKeys, atomically: false)
        for (_, outcome) in result.deleteResults {
            if case .failure(let error) = outcome {
                if let ck = error as? CKError, ck.code == .unknownItem { continue }
                throw error
            }
        }
    }
}

public struct HistoryPlan: Equatable, Sendable {
    public var from: Date
    public var full: Bool

    public static let trailingDays = 3
    public static let years = 10

    public static func plan(cached: MetricHistory?, earliest: Date?, now: Date, calendar: Calendar) -> HistoryPlan? {
        let today = calendar.startOfDay(for: now)
        let floor = calendar.date(byAdding: .year, value: -years, to: today) ?? today
        if let cached, cached.timeZone == calendar.timeZone.identifier, cached.hasData {
            let last = cached.date(ofDay: max(0, cached.daily.count - 1))
            let back = calendar.date(byAdding: .day, value: -(trailingDays - 1), to: today) ?? today
            return HistoryPlan(from: max(floor, min(back, last)), full: false)
        }
        guard let earliest else { return nil }
        return HistoryPlan(from: max(floor, calendar.startOfDay(for: earliest)), full: true)
    }
}

public enum HistoryBuild {
    public static func series(metric: String, style: HistoryStyle, unit: String, from: Date, now: Date, calendar: Calendar,
                              daily: [Date: Double], low: [Date: Double] = [:], high: [Date: Double] = [:], counts: [Date: Double] = [:],
                              hourlyStart: Date? = nil, hourly: [Date: Double] = [:], hourlyLow: [Date: Double] = [:], hourlyHigh: [Date: Double] = [:]) -> MetricHistory {
        let first = calendar.startOfDay(for: from)
        let today = calendar.startOfDay(for: now)
        let n = max(0, calendar.dateComponents([.day], from: first, to: today).day ?? 0) + 1
        func column(_ source: [Date: Double]) -> [Double?] {
            (0..<n).map { i in
                guard let d = calendar.date(byAdding: .day, value: i, to: first) else { return nil }
                return source[d]
            }
        }
        var h = MetricHistory(metric: metric, style: style, unit: unit, timeZone: calendar.timeZone.identifier,
                              firstDay: MetricHistory.dayName(first, calendar: calendar), daily: column(daily), updatedAt: now)
        if style == .range {
            h.dailyLow = column(low)
            h.dailyHigh = column(high)
        }
        if !counts.isEmpty { h.counts = column(counts) }
        if let hourlyStart {
            let hours = max(0, Int(now.timeIntervalSince(hourlyStart) / 3600)) + 1
            func hourColumn(_ source: [Date: Double]) -> [Double?] {
                (0..<hours).map { source[hourlyStart.addingTimeInterval(Double($0) * 3600)] }
            }
            h.hourlyStart = hourlyStart
            h.hourly = hourColumn(hourly)
            if style == .range {
                h.hourlyLow = hourColumn(hourlyLow)
                h.hourlyHigh = hourColumn(hourlyHigh)
            }
        }
        return h
    }

    public static func hourStart(days: Int, now: Date, calendar: Calendar) -> Date {
        let today = calendar.startOfDay(for: now)
        return calendar.date(byAdding: .day, value: -(days - 1), to: today) ?? today
    }

    public static func sleepDay(for end: Date, calendar: Calendar) -> Date {
        calendar.startOfDay(for: end.addingTimeInterval(10 * 3600 - 1))
    }

    public static func sleepNights(_ intervals: [DateInterval], calendar: Calendar) -> [Date: Double] {
        var nights: [Date: [DateInterval]] = [:]
        for i in intervals where i.duration > 0 {
            let day = sleepDay(for: i.end, calendar: calendar)
            let open = day.addingTimeInterval(-6 * 3600)
            let close = day.addingTimeInterval(14 * 3600)
            let s = max(i.start, open)
            let e = min(i.end, close)
            if e > s { nights[day, default: []].append(DateInterval(start: s, end: e)) }
        }
        var out: [Date: Double] = [:]
        for (day, list) in nights {
            let m = SleepMath.asleepMinutes(list)
            if m > 0 { out[day] = Double(m) }
        }
        return out
    }
}
