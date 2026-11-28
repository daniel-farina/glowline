import CloudKit
import XCTest
@testable import GlowlineHealthKit

final class GlowlineHealthKitTests: XCTestCase {
    let day = Date(timeIntervalSince1970: 1_800_000_000)

    func sample(steps: Int = 6240, at offset: TimeInterval = 0) -> HealthSnapshot {
        HealthSnapshot(
            date: day,
            steps: steps,
            activeEnergyKcal: 410.4,
            distanceMeters: 4100,
            standHours: 7,
            exerciseMinutes: 22,
            lastMovementAt: day.addingTimeInterval(offset),
            updatedAt: day.addingTimeInterval(offset)
        )
    }

    func testRecordRoundTrip() {
        let snapshot = sample()
        let record = snapshot.makeRecord()
        XCTAssertEqual(record.recordType, "HealthSnapshot")
        XCTAssertEqual(record.recordID.recordName, "latest")
        XCTAssertEqual(HealthSnapshot(record: record), snapshot)
    }

    func testRecordWithoutMovementRoundTrips() {
        var snapshot = sample()
        snapshot.lastMovementAt = nil
        XCTAssertEqual(HealthSnapshot(record: snapshot.makeRecord()), snapshot)
    }

    func testApplyClearsMovementOnExistingRecord() {
        let record = sample().makeRecord()
        var cleared = sample()
        cleared.lastMovementAt = nil
        cleared.apply(to: record)
        XCTAssertNil(record["lastMovementAt"])
    }

    func testRecordOfAnotherTypeIsRejected() {
        let record = CKRecord(recordType: "Other", recordID: GlowlineCloud.recordID)
        XCTAssertNil(HealthSnapshot(record: record))
    }

    func testFieldsMissingDatesAreRejected() {
        XCTAssertNil(HealthSnapshot(fields: ["steps": NSNumber(value: 3)]))
    }

    func testContainerComesFromInfo() {
        XCTAssertEqual(GlowlineCloud.containerID(in: ["GlowlineCloudContainer": "iCloud.com.example.glowline"]), "iCloud.com.example.glowline")
    }

    func testContainerRejectsMissingOrUnresolvedValues() {
        XCTAssertNil(GlowlineCloud.containerID(in: nil))
        XCTAssertNil(GlowlineCloud.containerID(in: [:]))
        XCTAssertNil(GlowlineCloud.containerID(in: ["GlowlineCloudContainer": "iCloud."]))
        XCTAssertNil(GlowlineCloud.containerID(in: ["GlowlineCloudContainer": "com.example.glowline"]))
        XCTAssertNil(GlowlineCloud.containerID(in: ["GlowlineCloudContainer": "iCloud.$(BUNDLE_PREFIX).glowline"]))
    }

    func testMetricPills() {
        let pills = PillFormat.pills(for: sample(), locale: Locale(identifier: "en_AU"))
        XCTAssertEqual(pills.map(\.id), ["steps", "energy", "distance", "stand"])
        XCTAssertEqual(pills.map(\.text), ["6,240 STEPS", "410 KCAL", "4.1 KM", "7 STAND HR"])
    }

    func testMilesForUSLocale() {
        let text = PillFormat.distance(sample(), locale: Locale(identifier: "en_US"))
        XCTAssertEqual(text, "2.5 MI")
    }

    func testGroupingFollowsLocale() {
        let text = PillFormat.steps(sample(steps: 12345), locale: Locale(identifier: "de_DE"))
        XCTAssertEqual(text, "12.345 STEPS")
    }

    func testStandPillHiddenAtZero() {
        var snapshot = sample()
        snapshot.standHours = 0
        XCTAssertEqual(PillFormat.pills(for: snapshot, locale: Locale(identifier: "en_AU")).map(\.id), ["steps", "energy", "distance"])
    }

    func testMovedNeedsThreshold() {
        let before = sample(steps: 1000)
        XCTAssertFalse(Movement.moved(previous: before, current: sample(steps: 1010)))
        XCTAssertTrue(Movement.moved(previous: before, current: sample(steps: 1040)))
    }

    func testMovedIsFalseWithoutPrevious() {
        XCTAssertFalse(Movement.moved(previous: nil, current: sample()))
    }

    func testNewDayCountsFromZero() {
        var yesterday = sample(steps: 9000)
        yesterday.date = day.addingTimeInterval(-86_400 * 2)
        XCTAssertEqual(Movement.stepsGained(previous: yesterday, current: sample(steps: 50)), 50)
    }

    func testStepsNeverGoNegative() {
        XCTAssertEqual(Movement.stepsGained(previous: sample(steps: 500), current: sample(steps: 400)), 0)
    }

    func testMovedRecentlyWindow() {
        let snapshot = sample(at: 0)
        XCTAssertTrue(Movement.movedRecently(snapshot, now: day.addingTimeInterval(600)))
        XCTAssertFalse(Movement.movedRecently(snapshot, now: day.addingTimeInterval(3600)))
    }

    func testMemoryStoreSavesAndLoads() async throws {
        let store = MemorySnapshotStore()
        let empty = try await store.load()
        XCTAssertNil(empty)
        try await store.save(sample())
        let loaded = try await store.load()
        XCTAssertEqual(loaded, sample())
        let saves = await store.saveCount
        XCTAssertEqual(saves, 1)
    }

    func testMemoryStoreCanFail() async {
        let store = MemorySnapshotStore()
        await store.fail(with: CKError(.networkUnavailable))
        do {
            try await store.save(sample())
            XCTFail("expected a failure")
        } catch {}
    }

    func testAccountStateMapping() {
        XCTAssertEqual(CloudAccountState(.available), .available)
        XCTAssertEqual(CloudAccountState(.noAccount), .signedOut)
        XCTAssertEqual(CloudAccountState(.restricted), .restricted)
        XCTAssertEqual(CloudAccountState(.couldNotDetermine), .unknown)
    }

    func testADayCoversTwentyFourHoursFromItsStartWhateverTheTimeZone() {
        let snapshot = sample()
        var far = Calendar(identifier: .gregorian)
        far.timeZone = TimeZone(secondsFromGMT: -12 * 3600) ?? .current
        XCTAssertTrue(snapshot.isForDay(day, calendar: far))
        XCTAssertTrue(snapshot.isForDay(day.addingTimeInterval(23 * 3600), calendar: far))
        XCTAssertFalse(snapshot.isForDay(day.addingTimeInterval(24 * 3600), calendar: far))
        XCTAssertFalse(snapshot.isForDay(day.addingTimeInterval(-3600), calendar: far))
    }
}
