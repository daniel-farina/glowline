import Foundation
import GlowlineHealthKit
import HealthKit

enum HealthReadError: Error {
    case unavailable
}

final class HealthReader: @unchecked Sendable {
    private let store = HKHealthStore()
    private var observers: [HKObserverQuery] = []

    static var available: Bool {
        HKHealthStore.isHealthDataAvailable()
    }

    private let steps = HKQuantityType(.stepCount)
    private let energy = HKQuantityType(.activeEnergyBurned)
    private let distance = HKQuantityType(.distanceWalkingRunning)
    private let exercise = HKQuantityType(.appleExerciseTime)
    private let stand = HKCategoryType(.appleStandHour)

    private var sampleTypes: [HKSampleType] {
        [steps, energy, distance, exercise, stand]
    }

    private var readTypes: Set<HKObjectType> {
        Set(sampleTypes)
    }

    func needsRequest() async -> Bool {
        guard Self.available else { return false }
        return await withCheckedContinuation { done in
            store.getRequestStatusForAuthorization(toShare: [], read: readTypes) { status, _ in
                done.resume(returning: status != .unnecessary)
            }
        }
    }

    func requestAccess() async throws {
        guard Self.available else { throw HealthReadError.unavailable }
        try await store.requestAuthorization(toShare: [], read: readTypes)
    }

    func today(now: Date = Date(), calendar: Calendar = .current) async throws -> HealthSnapshot {
        guard Self.available else { throw HealthReadError.unavailable }
        let start = calendar.startOfDay(for: now)
        let predicate = HKQuery.predicateForSamples(withStart: start, end: now, options: .strictStartDate)
        async let stepCount = sum(steps, unit: .count(), predicate: predicate)
        async let kcal = sum(energy, unit: .kilocalorie(), predicate: predicate)
        async let meters = sum(distance, unit: .meter(), predicate: predicate)
        async let minutes = sum(exercise, unit: .minute(), predicate: predicate)
        async let stood = standHours(predicate: predicate)
        async let moved = lastStepSample(predicate: predicate)
        return HealthSnapshot(
            date: start,
            steps: Int(try await stepCount.rounded()),
            activeEnergyKcal: try await kcal,
            distanceMeters: try await meters,
            standHours: try await stood,
            exerciseMinutes: Int(try await minutes.rounded()),
            lastMovementAt: try await moved,
            updatedAt: now
        )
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

    private func standHours(predicate: NSPredicate) async throws -> Int {
        try await withCheckedThrowingContinuation { done in
            let query = HKSampleQuery(sampleType: stand, predicate: predicate, limit: HKObjectQueryNoLimit, sortDescriptors: nil) { _, samples, error in
                if let error = error as? HKError, error.code != .errorNoData {
                    done.resume(throwing: error)
                    return
                }
                let stood = (samples as? [HKCategorySample] ?? []).filter { $0.value == HKCategoryValueAppleStandHour.stood.rawValue }
                done.resume(returning: stood.count)
            }
            store.execute(query)
        }
    }

    private func lastStepSample(predicate: NSPredicate) async throws -> Date? {
        try await withCheckedThrowingContinuation { done in
            let newest = NSSortDescriptor(key: HKSampleSortIdentifierEndDate, ascending: false)
            let query = HKSampleQuery(sampleType: steps, predicate: predicate, limit: 1, sortDescriptors: [newest]) { _, samples, error in
                if let error = error as? HKError, error.code != .errorNoData {
                    done.resume(throwing: error)
                    return
                }
                done.resume(returning: samples?.first?.endDate)
            }
            store.execute(query)
        }
    }

    func observe(_ changed: @escaping @Sendable () async -> Void) {
        guard Self.available, observers.isEmpty else { return }
        for type in sampleTypes {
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
            observers.append(query)
            store.execute(query)
            store.enableBackgroundDelivery(for: type, frequency: .hourly) { _, _ in }
        }
    }
}
