import XCTest
import GlowlineHealthKit
@testable import GlowlineHealthReceiver

final class Saved: @unchecked Sendable {
    private let lock = NSLock()
    private var value: [[IntakeEntry]] = []

    func put(_ entries: [IntakeEntry]) {
        lock.lock()
        value.append(entries)
        lock.unlock()
    }

    var last: [IntakeEntry]? {
        lock.lock()
        defer { lock.unlock() }
        return value.last
    }
}

struct Offline: Error {}

final class WaterLogTests: XCTestCase {
    let now = Date(timeIntervalSince1970: 1_800_000_000)

    func testLogReachesTheStoreAndLeavesNothingUnsent() async {
        let store = MemoryIntakeStore()
        let saved = Saved()
        let log = WaterLog(store: store, clock: { [now] in now }, persist: { saved.put($0) })
        let entry = await log.log(milliliters: 250)
        let all = await store.all()
        XCTAssertEqual(all.map(\.id), [entry?.id])
        let unsent = await log.unsent
        XCTAssertEqual(unsent, [])
        XCTAssertEqual(saved.last, [])
        let shown = await log.entries
        XCTAssertEqual(shown.count, 1)
    }

    func testOfflineEntriesAreKeptAndSentLater() async {
        let store = MemoryIntakeStore()
        await store.fail(with: Offline())
        let saved = Saved()
        let log = WaterLog(store: store, clock: { [now] in now }, persist: { saved.put($0) })
        await log.log(milliliters: 250)
        await log.log(milliliters: 500)
        var unsent = await log.unsent
        XCTAssertEqual(unsent.map(\.milliliters), [250, 500])
        XCTAssertEqual(saved.last?.count, 2)
        var shown = await log.entries
        XCTAssertEqual(shown.count, 2)
        await store.fail(with: nil)
        await log.refresh()
        unsent = await log.unsent
        XCTAssertEqual(unsent, [])
        let all = await store.all()
        XCTAssertEqual(all.count, 2)
        shown = await log.entries
        XCTAssertEqual(shown.count, 2)
    }

    func testRestoredUnsentEntriesAreNotSentTwice() async {
        let old = IntakeEntry(milliliters: 250, at: now)
        let store = MemoryIntakeStore([old])
        let log = WaterLog(store: store, unsent: [old], clock: { [now] in now })
        await log.refresh()
        let all = await store.all()
        XCTAssertEqual(all.count, 1)
        let shown = await log.entries
        XCTAssertEqual(shown.count, 1)
    }

    func testUndoRemovesAnUnsentEntryLocally() async {
        let store = MemoryIntakeStore()
        await store.fail(with: Offline())
        let log = WaterLog(store: store, clock: { [now] in now })
        let entry = await log.log(milliliters: 250)
        let result = await log.undoLast()
        XCTAssertEqual(result, .removed(entry!))
        let shown = await log.entries
        XCTAssertEqual(shown, [])
    }

    func testUndoRemovesAWaitingEntryFromTheStore() async {
        let store = MemoryIntakeStore()
        let log = WaterLog(store: store, clock: { [now] in now })
        let entry = await log.log(milliliters: 250)
        let result = await log.undoLast()
        XCTAssertEqual(result, .removed(entry!))
        let all = await store.all()
        XCTAssertEqual(all, [])
    }

    func testUndoIsRefusedOnceThePhoneTookIt() async {
        let store = MemoryIntakeStore(clock: { [now] in now })
        let log = WaterLog(store: store, clock: { [now] in now })
        let entry = await log.log(milliliters: 250)
        try? await store.markDone([entry!.id])
        var result = await log.undoLast()
        XCTAssertEqual(result, .taken)
        let shown = await log.entries
        XCTAssertEqual(shown.first?.done, true)
        result = await log.undoLast()
        XCTAssertEqual(result, .taken)
    }

    func testUndoWithNothingLogged() async {
        let log = WaterLog(store: MemoryIntakeStore())
        let result = await log.undoLast()
        XCTAssertEqual(result, .nothing)
    }

    func testWithoutAStoreEntriesStayLocal() async {
        let log = WaterLog(store: nil, clock: { [now] in now })
        let can = await log.canWrite
        XCTAssertFalse(can)
        await log.log(milliliters: 250)
        let unsent = await log.unsent
        XCTAssertEqual(unsent.count, 1)
    }

    func testChangeHandlerSeesEachStep() async {
        let seen = Saved()
        let log = WaterLog(store: MemoryIntakeStore(), clock: { [now] in now })
        await log.onChange { seen.put($0) }
        await log.log(milliliters: 250)
        XCTAssertEqual(seen.last?.count, 1)
    }

    func testInvalidAmountIsIgnored() async {
        let log = WaterLog(store: MemoryIntakeStore())
        let entry = await log.log(milliliters: 0)
        XCTAssertNil(entry)
    }
}
