import CloudKit
import XCTest
@testable import GlowlineHealthKit

final class IntakeTests: XCTestCase {
    let day = Date(timeIntervalSince1970: 1_800_000_000)

    func entry(_ ml: Double, minutes: Double, done: Double? = nil, id: String = UUID().uuidString) -> IntakeEntry {
        IntakeEntry(id: id, milliliters: ml, at: day.addingTimeInterval(minutes * 60), doneAt: done.map { day.addingTimeInterval($0 * 60) })
    }

    func testEncodeRoundTrip() {
        let items = [entry(250, minutes: 10), entry(500, minutes: 20, done: 25)]
        XCTAssertEqual(IntakeQueue.decode(IntakeQueue.encode(items)), items)
    }

    func testDecodeSkipsGarbage() {
        XCTAssertEqual(IntakeQueue.decode(["{", "{\"id\":1}"]), [])
    }

    func testAmountIsClamped() {
        XCTAssertEqual(IntakeEntry(milliliters: 9000, at: day).milliliters, IntakeEntry.maxMilliliters)
        XCTAssertFalse(IntakeEntry(milliliters: -4, at: day).valid)
        XCTAssertFalse(IntakeEntry(id: "nope", milliliters: 100, at: day).valid)
    }

    func testAppendIsIdempotentById() {
        let one = entry(250, minutes: 10)
        let once = IntakeQueue.appending(one, to: [], now: day)
        let twice = IntakeQueue.appending(one, to: once, now: day)
        XCTAssertEqual(once.count, 1)
        XCTAssertEqual(twice, once)
    }

    func testCapacityDropsDoneFirst() {
        var items: [IntakeEntry] = []
        for i in 0..<IntakeQueue.capacity {
            items.append(entry(100, minutes: Double(i), done: i < 5 ? Double(i) + 1 : nil))
        }
        let fresh = entry(250, minutes: 100)
        let after = IntakeQueue.appending(fresh, to: items, now: day.addingTimeInterval(6000))
        XCTAssertEqual(after.count, IntakeQueue.capacity)
        XCTAssertEqual(after.filter(\.done).count, 4)
        XCTAssertTrue(after.contains(fresh))
    }

    func testPruneDropsOldDoneAndVeryOldPending() {
        let now = day.addingTimeInterval(8 * 86400)
        let items = [
            entry(100, minutes: 0, done: 5),
            entry(100, minutes: 1),
            IntakeEntry(milliliters: 100, at: now.addingTimeInterval(-3600), doneAt: now.addingTimeInterval(-1800)),
            IntakeEntry(milliliters: 100, at: now.addingTimeInterval(-7200)),
        ]
        XCTAssertEqual(IntakeQueue.pruned(items, now: now).count, 2)
    }

    func testUndoOnlyBeforeThePhoneTookIt() {
        let open = entry(250, minutes: 10)
        let taken = entry(250, minutes: 5, done: 6)
        let items = [taken, open]
        XCTAssertEqual(IntakeQueue.lastUndoable(items)?.id, open.id)
        XCTAssertEqual(IntakeQueue.removing(open.id, from: items, now: day)?.count, 1)
        XCTAssertNil(IntakeQueue.removing(taken.id, from: items, now: day))
        XCTAssertNil(IntakeQueue.removing(UUID().uuidString, from: items, now: day))
        XCTAssertNil(IntakeQueue.lastUndoable([taken]))
    }

    func testMarkingSetsDoneOnce() {
        let a = entry(250, minutes: 10)
        let first = IntakeQueue.marking([a.id], in: [a], now: day.addingTimeInterval(700))
        XCTAssertEqual(first.first?.doneAt, day.addingTimeInterval(700))
        let again = IntakeQueue.marking([a.id], in: first, now: day.addingTimeInterval(900))
        XCTAssertEqual(again, first)
    }

    func testTotalAddsWaitingEntriesOnTop() {
        let now = day.addingTimeInterval(3600)
        let t = WaterMath.total(health: 500, snapshotAt: day.addingTimeInterval(60), dayStart: day,
                                entries: [entry(250, minutes: 30), entry(500, minutes: 40)], now: now)
        XCTAssertEqual(t.milliliters, 1250)
        XCTAssertEqual(t.confirmed, 500)
        XCTAssertEqual(t.waiting, 2)
        XCTAssertFalse(t.stale)
    }

    func testDoneEntryCountsUntilTheSnapshotCatchesUp() {
        let now = day.addingTimeInterval(3600)
        let done = entry(250, minutes: 30, done: 35)
        let before = WaterMath.total(health: 500, snapshotAt: day.addingTimeInterval(20 * 60), dayStart: day, entries: [done], now: now)
        XCTAssertEqual(before.milliliters, 750)
        XCTAssertEqual(before.waiting, 0)
        let after = WaterMath.total(health: 750, snapshotAt: day.addingTimeInterval(36 * 60), dayStart: day, entries: [done], now: now)
        XCTAssertEqual(after.milliliters, 750)
    }

    func testYesterdaysEntriesAreNotInToday() {
        let now = day.addingTimeInterval(3600)
        let t = WaterMath.total(health: nil, snapshotAt: nil, dayStart: day, entries: [entry(250, minutes: -120)], now: now)
        XCTAssertEqual(t.milliliters, 0)
        XCTAssertEqual(t.waiting, 1)
        XCTAssertFalse(t.stale)
    }

    func testStaleAfterADayWithoutThePhone() {
        let now = day.addingTimeInterval(3600)
        let old = entry(250, minutes: -25 * 60)
        let t = WaterMath.total(health: 300, snapshotAt: day, dayStart: day, entries: [old, entry(250, minutes: 10)], now: now)
        XCTAssertTrue(t.stale)
        XCTAssertEqual(t.waiting, 1)
        XCTAssertEqual(t.milliliters, 550)
    }

    func testNoHealthValueStillShowsLoggedWater() {
        let t = WaterMath.total(health: nil, snapshotAt: nil, dayStart: day, entries: [entry(250, minutes: 10)], now: day.addingTimeInterval(1200))
        XCTAssertEqual(t.milliliters, 250)
        XCTAssertEqual(t.confirmed, 0)
    }

    func testTextFollowsTheLocale() {
        XCTAssertEqual(WaterMath.text(milliliters: 1250, locale: Locale(identifier: "en_GB")).label, "L WATER")
        XCTAssertEqual(WaterMath.text(milliliters: 1300, locale: Locale(identifier: "en_GB")).text, "1.3")
        XCTAssertEqual(WaterMath.text(milliliters: 473.176, locale: Locale(identifier: "en_US")).text, "16")
        XCTAssertEqual(WaterMath.amount(milliliters: 250, locale: Locale(identifier: "de_DE")), "250 ml")
        XCTAssertEqual(WaterMath.amount(milliliters: 236.588, locale: Locale(identifier: "en_US")), "8 fl oz")
    }

    func testMemoryStoreFlow() async throws {
        let store = MemoryIntakeStore(clock: { Date(timeIntervalSince1970: 1_800_000_600) })
        let a = entry(250, minutes: 5)
        try await store.add(a)
        try await store.add(a)
        var all = try await store.entries()
        XCTAssertEqual(all.count, 1)
        try await store.markDone([a.id])
        all = try await store.entries()
        XCTAssertTrue(all[0].done)
        let undone = try await store.undo(a.id)
        XCTAssertFalse(undone)
        let b = entry(500, minutes: 8)
        try await store.add(b)
        let removed = try await store.undo(b.id)
        XCTAssertTrue(removed)
    }

    func testCloudRecordMapping() {
        let record = CKRecord(recordType: GlowlineCloud.requestsRecordType, recordID: GlowlineCloud.requestsRecordID)
        let items = [entry(250, minutes: 5), entry(500, minutes: 6, done: 7)]
        CloudIntakeStore.write(items, to: record, now: day)
        XCTAssertEqual(CloudIntakeStore.entries(in: record), items)
        CloudIntakeStore.write([], to: record, now: day)
        XCTAssertEqual(CloudIntakeStore.entries(in: record), [])
        XCTAssertEqual(CloudIntakeStore.entries(in: nil), [])
    }

    func testSnapshotCarriesTheLogSwitch() {
        var s = HealthSnapshot(date: day, updatedAt: day)
        XCTAssertNil(HealthSnapshot(fields: s.fields)?.logsWater)
        s.logsWater = true
        XCTAssertEqual(HealthSnapshot(record: s.makeRecord())?.logsWater, true)
    }
}
