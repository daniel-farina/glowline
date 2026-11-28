import Foundation
import GlowlineHealthKit
import HealthKit

struct HistoryExporter: @unchecked Sendable {
    static let hourDays = 14

    private let store = HKHealthStore()
    private let beats = HKUnit.count().unitDivided(by: .minute())

    private struct Measure {
        let type: HKQuantityType
        let unit: HKUnit
        let style: HistoryStyle
        let name: String
    }

    private func measure(_ metric: HealthMetric) -> Measure? {
        switch metric {
        case .steps: return Measure(type: HKQuantityType(.stepCount), unit: .count(), style: .sum, name: "steps")
        case .energy: return Measure(type: HKQuantityType(.activeEnergyBurned), unit: .kilocalorie(), style: .sum, name: "kcal")
        case .distance: return Measure(type: HKQuantityType(.distanceWalkingRunning), unit: .meter(), style: .sum, name: "m")
        case .exercise: return Measure(type: HKQuantityType(.appleExerciseTime), unit: .minute(), style: .sum, name: "min")
        case .flights: return Measure(type: HKQuantityType(.flightsClimbed), unit: .count(), style: .sum, name: "flights")
        case .water: return Measure(type: HKQuantityType(.dietaryWater), unit: .literUnit(with: .milli), style: .sum, name: "ml")
        case .restingHeart: return Measure(type: HKQuantityType(.restingHeartRate), unit: beats, style: .range, name: "bpm")
        case .heart: return Measure(type: HKQuantityType(.heartRate), unit: beats, style: .range, name: "bpm")
        case .walkingHeart: return Measure(type: HKQuantityType(.walkingHeartRateAverage), unit: beats, style: .range, name: "bpm")
        default: return nil
        }
    }

    private func sampleType(_ metric: HealthMetric) -> HKSampleType? {
        if let m = measure(metric) { return m.type }
        switch metric {
        case .stand: return HKCategoryType(.appleStandHour)
        case .sleep: return HKCategoryType(.sleepAnalysis)
        case .mindful: return HKCategoryType(.mindfulSession)
        case .workouts: return HKObjectType.workoutType()
        default: return nil
        }
    }

    func earliest(_ metric: HealthMetric) async -> Date? {
        guard let type = sampleType(metric) else { return nil }
        return await withCheckedContinuation { done in
            let sort = [NSSortDescriptor(key: HKSampleSortIdentifierStartDate, ascending: true)]
            let query = HKSampleQuery(sampleType: type, predicate: nil, limit: 1, sortDescriptors: sort) { _, found, _ in
                done.resume(returning: found?.first?.startDate)
            }
            store.execute(query)
        }
    }

    private struct Columns {
        var value: [Date: Double] = [:]
        var low: [Date: Double] = [:]
        var high: [Date: Double] = [:]
    }

    private func collect(_ m: Measure, from: Date, to: Date, every: DateComponents) async throws -> Columns {
        try await withCheckedThrowingContinuation { done in
            let predicate = HKQuery.predicateForSamples(withStart: from, end: to, options: [])
            let options: HKStatisticsOptions = m.style == .sum ? .cumulativeSum : [.discreteAverage, .discreteMin, .discreteMax]
            let query = HKStatisticsCollectionQuery(quantityType: m.type, quantitySamplePredicate: predicate, options: options, anchorDate: from, intervalComponents: every)
            query.initialResultsHandler = { _, result, error in
                if let error = error as? HKError, error.code != .errorNoData {
                    done.resume(throwing: error)
                    return
                }
                var out = Columns()
                result?.enumerateStatistics(from: from, to: to) { s, _ in
                    if m.style == .sum {
                        if let q = s.sumQuantity() { out.value[s.startDate] = q.doubleValue(for: m.unit) }
                    } else {
                        if let q = s.averageQuantity() { out.value[s.startDate] = q.doubleValue(for: m.unit) }
                        if let q = s.minimumQuantity() { out.low[s.startDate] = q.doubleValue(for: m.unit) }
                        if let q = s.maximumQuantity() { out.high[s.startDate] = q.doubleValue(for: m.unit) }
                    }
                }
                done.resume(returning: out)
            }
            store.execute(query)
        }
    }

    private func samples(_ type: HKSampleType, from: Date, to: Date) async throws -> [HKSample] {
        try await withCheckedThrowingContinuation { done in
            let predicate = HKQuery.predicateForSamples(withStart: from, end: to, options: [])
            let query = HKSampleQuery(sampleType: type, predicate: predicate, limit: HKObjectQueryNoLimit, sortDescriptors: nil) { _, found, error in
                if let error = error as? HKError, error.code != .errorNoData {
                    done.resume(throwing: error)
                    return
                }
                done.resume(returning: found ?? [])
            }
            store.execute(query)
        }
    }

    private func yearly(_ type: HKSampleType, from: Date, to: Date, calendar: Calendar, each: ([HKSample]) -> Void) async throws {
        var start = from
        while start < to {
            let end = min(to, calendar.date(byAdding: .year, value: 1, to: start) ?? to)
            let found = try await samples(type, from: start, to: end)
            each(found.filter { $0.startDate >= start })
            start = end
        }
    }

    private func hour(_ date: Date, calendar: Calendar) -> Date {
        calendar.dateInterval(of: .hour, for: date)?.start ?? date
    }

    func export(_ metric: HealthMetric, cached: MetricHistory?, now: Date = Date(), calendar: Calendar = .current) async throws -> MetricHistory? {
        guard HKHealthStore.isHealthDataAvailable(), sampleType(metric) != nil else { return nil }
        let first = cached == nil ? await earliest(metric) : nil
        guard let plan = HistoryPlan.plan(cached: cached, earliest: first, now: now, calendar: calendar) else { return nil }
        let from = calendar.startOfDay(for: plan.from)
        let hourStart = HistoryBuild.hourStart(days: Self.hourDays, now: now, calendar: calendar)
        var fresh: MetricHistory
        if let m = measure(metric) {
            let days = try await collect(m, from: from, to: now, every: DateComponents(day: 1))
            let hours = try await collect(m, from: hourStart, to: now, every: DateComponents(hour: 1))
            fresh = HistoryBuild.series(metric: metric.rawValue, style: m.style, unit: m.name, from: from, now: now, calendar: calendar,
                                        daily: days.value, low: days.low, high: days.high,
                                        hourlyStart: hourStart, hourly: hours.value, hourlyLow: hours.low, hourlyHigh: hours.high)
        } else {
            fresh = try await counted(metric, from: from, hourStart: hourStart, now: now, calendar: calendar)
        }
        if let cached, !plan.full { return cached.merged(with: fresh) }
        return fresh.trimmed()
    }

    private func counted(_ metric: HealthMetric, from: Date, hourStart: Date, now: Date, calendar: Calendar) async throws -> MetricHistory {
        var daily: [Date: Double] = [:]
        var hourly: [Date: Double] = [:]
        var counts: [Date: Double] = [:]
        var unit = "min"
        var hours: Date? = hourStart
        switch metric {
        case .stand:
            unit = "hours"
            try await yearly(HKCategoryType(.appleStandHour), from: from, to: now, calendar: calendar) { found in
                for s in found.compactMap({ $0 as? HKCategorySample }) where s.value == HKCategoryValueAppleStandHour.stood.rawValue {
                    daily[calendar.startOfDay(for: s.startDate), default: 0] += 1
                    if s.startDate >= hourStart { hourly[hour(s.startDate, calendar: calendar)] = 1 }
                }
            }
        case .mindful:
            try await yearly(HKCategoryType(.mindfulSession), from: from, to: now, calendar: calendar) { found in
                for s in found {
                    let minutes = s.endDate.timeIntervalSince(s.startDate) / 60
                    daily[calendar.startOfDay(for: s.startDate), default: 0] += minutes
                    if s.startDate >= hourStart { hourly[hour(s.startDate, calendar: calendar), default: 0] += minutes }
                }
            }
        case .workouts:
            try await yearly(HKObjectType.workoutType(), from: from, to: now, calendar: calendar) { found in
                for w in found.compactMap({ $0 as? HKWorkout }) {
                    let day = calendar.startOfDay(for: w.startDate)
                    daily[day, default: 0] += w.duration / 60
                    counts[day, default: 0] += 1
                    if w.startDate >= hourStart { hourly[hour(w.startDate, calendar: calendar), default: 0] += w.duration / 60 }
                }
            }
        case .sleep:
            hours = nil
            let asleep: Set<Int> = [
                HKCategoryValueSleepAnalysis.asleepUnspecified.rawValue,
                HKCategoryValueSleepAnalysis.asleepCore.rawValue,
                HKCategoryValueSleepAnalysis.asleepDeep.rawValue,
                HKCategoryValueSleepAnalysis.asleepREM.rawValue
            ]
            var intervals: [DateInterval] = []
            try await yearly(HKCategoryType(.sleepAnalysis), from: from.addingTimeInterval(-6 * 3600), to: now, calendar: calendar) { found in
                for s in found.compactMap({ $0 as? HKCategorySample }) where asleep.contains(s.value) && s.endDate > s.startDate {
                    intervals.append(DateInterval(start: s.startDate, end: s.endDate))
                }
            }
            daily = HistoryBuild.sleepNights(intervals, calendar: calendar).filter { $0.key >= from }
        default:
            break
        }
        return HistoryBuild.series(metric: metric.rawValue, style: .sum, unit: unit, from: from, now: now, calendar: calendar,
                                   daily: daily, counts: counts, hourlyStart: hours, hourly: hourly)
    }
}
