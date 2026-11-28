import Foundation
import GlowlineHealthKit
import HealthKit

enum HealthReadError: Error {
    case unavailable
}

final class HealthReader: @unchecked Sendable {
    private let store = HKHealthStore()
    private let lock = NSLock()
    private var observers: [HKSampleType: HKObserverQuery] = [:]

    static var available: Bool {
        HKHealthStore.isHealthDataAvailable()
    }

    private let steps = HKQuantityType(.stepCount)
    private let energy = HKQuantityType(.activeEnergyBurned)
    private let distance = HKQuantityType(.distanceWalkingRunning)
    private let exercise = HKQuantityType(.appleExerciseTime)
    private let stand = HKCategoryType(.appleStandHour)
    private let sleep = HKCategoryType(.sleepAnalysis)
    private let resting = HKQuantityType(.restingHeartRate)
    private let heart = HKQuantityType(.heartRate)
    private let walkingHeart = HKQuantityType(.walkingHeartRateAverage)
    private let mindful = HKCategoryType(.mindfulSession)
    private let water = HKQuantityType(.dietaryWater)
    private let flights = HKQuantityType(.flightsClimbed)
    private let workouts = HKObjectType.workoutType()
    private let beats = HKUnit.count().unitDivided(by: .minute())

    private func type(for metric: HealthMetric) -> HKSampleType? {
        switch metric {
        case .steps: return steps
        case .energy: return energy
        case .distance: return distance
        case .stand: return stand
        case .exercise: return exercise
        case .sleep: return sleep
        case .restingHeart: return resting
        case .heart: return heart
        case .walkingHeart: return walkingHeart
        case .workouts: return workouts
        case .mindful: return mindful
        case .water: return water
        case .flights: return flights
        case .battery: return nil
        }
    }

    private func types(for share: ShareSettings) -> [HKSampleType] {
        HealthMetric.allCases.filter(share.has).compactMap(type(for:))
    }

    func requestAccess(for share: ShareSettings) async throws {
        guard Self.available else { throw HealthReadError.unavailable }
        let wanted = Set(types(for: share).map { $0 as HKObjectType })
        guard !wanted.isEmpty else { return }
        try await store.requestAuthorization(toShare: [], read: wanted)
    }

    var canWriteWater: Bool {
        Self.available && store.authorizationStatus(for: water) == .sharingAuthorized
    }

    func requestWaterWrite() async throws {
        guard Self.available else { throw HealthReadError.unavailable }
        try await store.requestAuthorization(toShare: [water], read: [water])
    }

    func hasWater(id: String) async throws -> Bool {
        let match = HKQuery.predicateForObjects(withMetadataKey: HKMetadataKeySyncIdentifier, allowedValues: [id])
        return try await !samples(water, predicate: match, limit: 1).isEmpty
    }

    func writeWater(milliliters: Double, at date: Date, id: String) async throws -> Bool {
        guard Self.available else { throw HealthReadError.unavailable }
        if try await hasWater(id: id) { return false }
        let sample = HKQuantitySample(
            type: water,
            quantity: HKQuantity(unit: .literUnit(with: .milli), doubleValue: milliliters),
            start: date,
            end: date,
            metadata: [HKMetadataKeySyncIdentifier: id, HKMetadataKeySyncVersion: 1, HKMetadataKeyExternalUUID: id]
        )
        try await store.save(sample)
        return true
    }

    func today(share: ShareSettings, now: Date = Date(), calendar: Calendar = .current) async throws -> HealthSnapshot {
        guard Self.available else { throw HealthReadError.unavailable }
        let start = calendar.startOfDay(for: now)
        let day = HKQuery.predicateForSamples(withStart: start, end: now, options: .strictStartDate)
        let recent = HKQuery.predicateForSamples(withStart: now.addingTimeInterval(-36 * 3600), end: now, options: [])
        var s = HealthSnapshot(date: start, updatedAt: now)
        if share.has(.steps) {
            s.steps = Int(try await sum(steps, unit: .count(), predicate: day).rounded())
            s.lastMovementAt = try await newest(steps, predicate: day)?.endDate
        }
        if share.has(.energy) { s.activeEnergyKcal = try await sum(energy, unit: .kilocalorie(), predicate: day) }
        if share.has(.distance) { s.distanceMeters = try await sum(distance, unit: .meter(), predicate: day) }
        if share.has(.exercise) { s.exerciseMinutes = Int(try await sum(exercise, unit: .minute(), predicate: day).rounded()) }
        if share.has(.stand) {
            let stood = try await samples(stand, predicate: day).compactMap { $0 as? HKCategorySample }
            s.standHours = stood.filter { $0.value == HKCategoryValueAppleStandHour.stood.rawValue }.count
        }
        if share.has(.sleep) {
            let night = SleepMath.night(endingOn: now, calendar: calendar)
            let window = HKQuery.predicateForSamples(withStart: night.start, end: night.end, options: [])
            let asleep: Set<Int> = [
                HKCategoryValueSleepAnalysis.asleepUnspecified.rawValue,
                HKCategoryValueSleepAnalysis.asleepCore.rawValue,
                HKCategoryValueSleepAnalysis.asleepDeep.rawValue,
                HKCategoryValueSleepAnalysis.asleepREM.rawValue
            ]
            let intervals = try await samples(sleep, predicate: window)
                .compactMap { $0 as? HKCategorySample }
                .filter { asleep.contains($0.value) }
                .map { DateInterval(start: max($0.startDate, night.start), end: max(max($0.startDate, night.start), min($0.endDate, night.end))) }
            let minutes = SleepMath.asleepMinutes(intervals)
            if minutes > 0 { s.sleepMinutes = minutes }
        }
        if share.has(.restingHeart), let q = try await newest(resting, predicate: recent) as? HKQuantitySample {
            s.restingHeartRate = Int(q.quantity.doubleValue(for: beats).rounded())
        }
        if share.has(.heart), let q = try await newest(heart, predicate: recent) as? HKQuantitySample {
            s.heartRate = Int(q.quantity.doubleValue(for: beats).rounded())
            s.heartRateAt = q.endDate
        }
        if share.has(.walkingHeart), let q = try await newest(walkingHeart, predicate: recent) as? HKQuantitySample {
            s.walkingHeartRate = Int(q.quantity.doubleValue(for: beats).rounded())
        }
        if share.has(.workouts) {
            let done = try await samples(workouts, predicate: day).compactMap { $0 as? HKWorkout }
            s.workoutCount = done.count
            s.workoutMinutes = Int((done.reduce(0) { $0 + $1.duration } / 60).rounded())
        }
        if share.has(.mindful) {
            let sessions = try await samples(mindful, predicate: day)
            let minutes = Int((sessions.reduce(0) { $0 + $1.endDate.timeIntervalSince($1.startDate) } / 60).rounded())
            s.mindfulMinutes = minutes
        }
        if share.has(.water) { s.waterMilliliters = try await sum(water, unit: .literUnit(with: .milli), predicate: day) }
        if share.has(.flights) { s.flightsClimbed = Int(try await sum(flights, unit: .count(), predicate: day).rounded()) }
        return s
    }

    private func sum(_ type: HKQuantityType, unit: HKUnit, predicate: NSPredicate) async throws -> Double {
        try await withCheckedThrowingContinuation { done in
            let query = HKStatisticsQuery(quantityType: type, quantitySamplePredicate: predicate, options: .cumulativeSum) { _, stats, error in
                if let error = error as? HKError, error.code != .errorNoData {
                    done.resume(throwing: error)
                    return
                }
                done.resume(returning: stats?.sumQuantity()?.doubleValue(for: unit) ?? 0)
            }
            store.execute(query)
        }
    }

    private func samples(_ type: HKSampleType, predicate: NSPredicate, limit: Int = HKObjectQueryNoLimit, newestFirst: Bool = false) async throws -> [HKSample] {
        try await withCheckedThrowingContinuation { done in
            let sort = newestFirst ? [NSSortDescriptor(key: HKSampleSortIdentifierEndDate, ascending: false)] : nil
            let query = HKSampleQuery(sampleType: type, predicate: predicate, limit: limit, sortDescriptors: sort) { _, found, error in
                if let error = error as? HKError, error.code != .errorNoData {
                    done.resume(throwing: error)
                    return
                }
                done.resume(returning: found ?? [])
            }
            store.execute(query)
        }
    }

    private func newest(_ type: HKSampleType, predicate: NSPredicate) async throws -> HKSample? {
        try await samples(type, predicate: predicate, limit: 1, newestFirst: true).first
    }

    func observe(_ share: ShareSettings, changed: @escaping @Sendable () async -> Void) {
        guard Self.available else { return }
        let wanted = Set(types(for: share))
        lock.lock()
        defer { lock.unlock() }
        for (type, query) in observers where !wanted.contains(type) {
            store.stop(query)
            store.disableBackgroundDelivery(for: type) { _, _ in }
            observers[type] = nil
        }
        for type in wanted where observers[type] == nil {
            let query = HKObserverQuery(sampleType: type, predicate: nil) { _, finished, error in
                guard error == nil else {
                    finished()
                    return
                }
                Task {
                    await changed()
                    finished()
                }
            }
            observers[type] = query
            store.execute(query)
            store.enableBackgroundDelivery(for: type, frequency: .hourly) { _, _ in }
        }
    }
}
