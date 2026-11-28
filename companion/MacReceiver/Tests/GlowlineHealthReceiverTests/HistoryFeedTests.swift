import XCTest
import GlowlineHealthKit
@testable import GlowlineHealthReceiver

final class HistoryFeedTests: XCTestCase {
    var folder: URL!

    override func setUp() {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("glowline-feed-\(UUID().uuidString)")
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: folder)
    }

    func sample(_ metric: String, _ values: [Double?], at: TimeInterval = 2_000_000_000) -> MetricHistory {
        MetricHistory(metric: metric, style: .sum, unit: "steps", timeZone: "UTC", firstDay: "2031-03-01", daily: values, updatedAt: Date(timeIntervalSince1970: at))
    }

    func testFetchFillsTheCacheAndAnswersFromIt() async throws {
        let cloud = MemoryHistoryStore([sample("steps", [1, 2, 3]), sample("water", [nil, nil])])
        let feed = HistoryFeed(store: cloud, folder: folder)
        let before = await feed.history("steps")
        XCTAssertNil(before)
        let changed = await feed.refresh(now: Date(timeIntervalSince1970: 100), force: false)
        XCTAssertTrue(changed)
        let steps = await feed.history("steps")
        XCTAssertEqual(steps?.daily, [1, 2, 3])
        let shown = await feed.available()
        XCTAssertEqual(shown, ["steps"])
        let again = HistoryFeed(store: MemoryHistoryStore(), folder: folder)
        let fromDisk = await again.history("steps")
        XCTAssertEqual(fromDisk?.daily, [1, 2, 3])
    }

    func testRefreshWaitsUntilDueUnlessForced() async throws {
        let cloud = MemoryHistoryStore([sample("steps", [1])])
        let feed = HistoryFeed(store: cloud, folder: folder)
        await feed.refresh(now: Date(timeIntervalSince1970: 1000))
        await feed.refresh(now: Date(timeIntervalSince1970: 1100))
        var loads = await cloud.loadCount
        XCTAssertEqual(loads, 1)
        await feed.refresh(now: Date(timeIntervalSince1970: 1100), force: true)
        await feed.refresh(now: Date(timeIntervalSince1970: 1100 + HistoryFeed.freshFor))
        loads = await cloud.loadCount
        XCTAssertEqual(loads, 3)
        XCTAssertTrue(HistoryFeed.due(last: nil, now: Date(), force: false))
    }

    func testHistoryRemovedOnThePhoneDisappearsHere() async throws {
        let cloud = MemoryHistoryStore([sample("steps", [1]), sample("sleep", [400])])
        let feed = HistoryFeed(store: cloud, folder: folder)
        await feed.refresh(force: true)
        try await cloud.delete(["sleep"])
        let changed = await feed.refresh(force: true)
        XCTAssertTrue(changed)
        let sleep = await feed.history("sleep")
        XCTAssertNil(sleep)
        XCTAssertFalse(FileManager.default.fileExists(atPath: folder.appendingPathComponent("sleep.bin").path))
        let unchanged = await feed.refresh(force: true)
        XCTAssertFalse(unchanged)
    }

    func testFailureKeepsWhatWasCached() async throws {
        let cloud = MemoryHistoryStore([sample("steps", [5, 6])])
        let feed = HistoryFeed(store: cloud, folder: folder)
        await feed.refresh(force: true)
        await cloud.fail(with: NSError(domain: "test", code: 1))
        let changed = await feed.refresh(force: true)
        XCTAssertFalse(changed)
        let steps = await feed.history("steps")
        XCTAssertEqual(steps?.daily, [5, 6])
        let status = await feed.status()
        XCTAssertTrue(status.failed)
        XCTAssertEqual(status.metrics, 1)
        XCTAssertGreaterThan(status.bytes, 0)
    }

    func testClearEmptiesMemoryAndDisk() async throws {
        let feed = HistoryFeed(store: MemoryHistoryStore([sample("steps", [5])]), folder: folder)
        await feed.refresh(force: true)
        await feed.clear()
        let steps = await feed.history("steps")
        XCTAssertNil(steps)
        XCTAssertFalse(FileManager.default.fileExists(atPath: folder.appendingPathComponent("steps.bin").path))
    }

    func testFileStoreReadsPlainJSONToo() async throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let e = JSONEncoder()
        e.dateEncodingStrategy = .secondsSince1970
        try e.encode(sample("flights", [3, 4])).write(to: folder.appendingPathComponent("flights.json"))
        let got = try await FileHistoryStore(folder: folder).load(["flights", "steps"])
        XCTAssertEqual(got.map(\.metric), ["flights"])
    }
}
