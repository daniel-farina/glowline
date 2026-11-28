import CloudKit
import XCTest
@testable import GlowlineHealthKit

final class ExtrasTests: XCTestCase {
    let day = Date(timeIntervalSince1970: 1_800_000_000)
    let locale = Locale(identifier: "en_AU")

    func full() -> HealthSnapshot {
        HealthSnapshot(
            date: day, steps: 1000, activeEnergyKcal: 100, distanceMeters: 2000, standHours: 3, exerciseMinutes: 12,
            lastMovementAt: day, updatedAt: day,
            sleepMinutes: 452, restingHeartRate: 55, heartRate: 70, heartRateAt: day, walkingHeartRate: 95,
            workoutCount: 2, workoutMinutes: 45, mindfulMinutes: 10, waterMilliliters: 1500, flightsClimbed: 8,
            batteryPercent: 80, charging: true, lowPower: false,
            shared: HealthMetric.allCases.map(\.rawValue)
        )
    }

    func testFullRecordRoundTrips() {
        let s = full()
        XCTAssertEqual(HealthSnapshot(record: s.makeRecord()), s)
    }

    func testAbsentValuesAreLeftOutOfTheRecord() {
        let record = HealthSnapshot(date: day, steps: 5, updatedAt: day).makeRecord()
        for key in ["sleepMinutes", "restingHeartRate", "heartRate", "waterMilliliters", "batteryPercent", "charging", "shared"] {
            XCTAssertNil(record[key], key)
        }
    }

    func testOldRecordStillReads() {
        let record = CKRecord(recordType: GlowlineCloud.recordType, recordID: GlowlineCloud.recordID)
        record["date"] = day as NSDate
        record["updatedAt"] = day as NSDate
        record["steps"] = NSNumber(value: 42)
        let s = HealthSnapshot(record: record)
        XCTAssertEqual(s?.steps, 42)
        XCTAssertNil(s?.sleepMinutes)
        XCTAssertNil(s?.shared)
        XCTAssertEqual(s?.shares(.steps), true)
        XCTAssertEqual(s?.shares(.sleep), false)
    }

    func testApplyClearsValuesNoLongerShared() {
        let record = full().makeRecord()
        HealthSnapshot(date: day, updatedAt: day, shared: ["steps"]).apply(to: record)
        XCTAssertNil(record["sleepMinutes"])
        XCTAssertNil(record["batteryPercent"])
        XCTAssertEqual(record["shared"] as? [String], ["steps"])
    }

    func testOldJSONStillDecodes() throws {
        let json = #"{"date":0,"steps":7,"activeEnergyKcal":1,"distanceMeters":2,"standHours":1,"exerciseMinutes":0,"updatedAt":0}"#
        let s = try JSONDecoder().decode(HealthSnapshot.self, from: Data(json.utf8))
        XCTAssertEqual(s.steps, 7)
        XCTAssertNil(s.heartRate)
    }

    func testShareSettingsDefaultsAndStorage() {
        XCTAssertEqual(ShareSettings(stored: nil), .standard)
        XCTAssertTrue(ShareSettings.standard.has(.steps))
        XCTAssertFalse(ShareSettings.standard.has(.sleep))
        XCTAssertFalse(ShareSettings.standard.has(.battery))
        var s = ShareSettings.standard
        s.set(.sleep, true)
        s.set(.steps, false)
        XCTAssertEqual(ShareSettings(stored: s.stored), s)
        XCTAssertEqual(ShareSettings(stored: ["none", "bogus"]).enabled, [])
    }

    func testReadingsCoverEverySharedValue() {
        let r = HealthReadings.all(for: full(), locale: locale)
        XCTAssertEqual(r.map(\.id), HealthMetric.allCases.map(\.rawValue))
        let by = Dictionary(uniqueKeysWithValues: r.map { ($0.id, $0) })
        XCTAssertEqual(by["sleep"]?.pillText, "7H 32M SLEEP")
        XCTAssertEqual(by["sleep"]?.value, 452)
        XCTAssertEqual(by["restingHeart"]?.pillText, "55 RESTING BPM")
        XCTAssertEqual(by["workouts"]?.pillText, "45 WORKOUT MIN")
        XCTAssertEqual(by["water"]?.pillText, "1.5 L WATER")
        XCTAssertEqual(by["battery"]?.pillText, "80% PHONE CHARGING")
        XCTAssertEqual(by["battery"]?.icon, "⚡")
        XCTAssertEqual(by["steps"]?.icon, "👟")
    }

    func testReadingsRespectSharing() {
        var s = full()
        s.shared = ["steps", "sleep"]
        XCTAssertEqual(HealthReadings.all(for: s, locale: locale).map(\.id), ["steps", "sleep"])
        s.shared = nil
        XCTAssertEqual(HealthReadings.all(for: s, locale: locale).map(\.id), ["steps", "energy", "distance", "stand", "exercise"])
    }

    func testWaterUsesFluidOuncesInTheUS() {
        let r = HealthReadings.all(for: full(), locale: Locale(identifier: "en_US")).first { $0.id == "water" }
        XCTAssertEqual(r?.pillText, "51 FL OZ WATER")
    }

    func testWorkoutsWithoutMinutesShowTheCount() {
        var s = full()
        s.workoutMinutes = 0
        s.workoutCount = 1
        XCTAssertEqual(HealthReadings.all(for: s, locale: locale).first { $0.id == "workouts" }?.pillText, "1 WORKOUT")
    }

    func testOriginalPillsAreUnchangedForAnOldRecord() {
        let s = HealthSnapshot(date: day, steps: 6240, activeEnergyKcal: 410.4, distanceMeters: 4100, standHours: 7, exerciseMinutes: 22, updatedAt: day)
        XCTAssertEqual(PillFormat.pills(for: s, locale: locale).map(\.text), ["6,240 STEPS", "410 KCAL", "4.1 KM", "7 STAND HR"])
    }

    func testDurationText() {
        XCTAssertEqual(HealthReadings.duration(minutes: 45), "45M")
        XCTAssertEqual(HealthReadings.duration(minutes: 425), "7H 05M")
    }

    func testSleepMergesOverlappingSources() {
        let a = DateInterval(start: day, duration: 3600)
        let b = DateInterval(start: day.addingTimeInterval(1800), duration: 3600)
        let c = DateInterval(start: day.addingTimeInterval(4 * 3600), duration: 1800)
        XCTAssertEqual(SleepMath.asleepMinutes([c, b, a]), 120)
        XCTAssertEqual(SleepMath.asleepMinutes([]), 0)
    }

    func testNightWindowEndsNoLaterThanNow() {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "UTC")!
        let morning = cal.startOfDay(for: day).addingTimeInterval(8 * 3600)
        let w = SleepMath.night(endingOn: morning, calendar: cal)
        XCTAssertEqual(w.start, cal.startOfDay(for: day).addingTimeInterval(-6 * 3600))
        XCTAssertEqual(w.end, morning)
        let evening = cal.startOfDay(for: day).addingTimeInterval(20 * 3600)
        XCTAssertEqual(SleepMath.night(endingOn: evening, calendar: cal).end, cal.startOfDay(for: day).addingTimeInterval(14 * 3600))
    }

    func testMessageIsTrimmedAndBounded() {
        let m = PhoneMessage(text: "  hello\nthere " + String(repeating: "x", count: 200), kind: .needs, seconds: 99999, createdAt: day)
        XCTAssertEqual(m.text.count, PhoneMessage.maxText)
        XCTAssertTrue(m.text.hasPrefix("hello there"))
        XCTAssertEqual(m.seconds, PhoneMessage.maxSeconds)
        XCTAssertEqual(PhoneMessage(text: "a", createdAt: day).seconds, PhoneMessage.defaultSeconds)
        XCTAssertEqual(PhoneMessage(text: "a", seconds: 0, createdAt: day).seconds, 1)
    }

    func testInboxKeepsTheNewestTwentyAndDropsOldOnes() {
        var list: [PhoneMessage] = [PhoneMessage(id: "old", text: "old", createdAt: day.addingTimeInterval(-2 * 86400))]
        for i in 0..<25 {
            list = Inbox.appending(PhoneMessage(id: "m\(i)", text: "t\(i)", createdAt: day.addingTimeInterval(Double(i))), to: list, now: day.addingTimeInterval(30))
        }
        XCTAssertEqual(list.count, Inbox.capacity)
        XCTAssertEqual(list.first?.id, "m5")
        XCTAssertEqual(list.last?.id, "m24")
        XCTAssertEqual(Inbox.removing(["m24", "m5"], from: list, now: day.addingTimeInterval(30)).count, 18)
    }

    func testInboxRoundTripsThroughARecord() {
        let messages = [PhoneMessage(id: "a", text: "Home", kind: .done, seconds: 20, createdAt: day)]
        let record = CKRecord(recordType: GlowlineCloud.inboxRecordType, recordID: GlowlineCloud.inboxRecordID)
        CloudMessageStore.write(messages, to: record, now: day)
        XCTAssertEqual(CloudMessageStore.messages(in: record), messages)
        CloudMessageStore.write([], to: record, now: day)
        XCTAssertNil(record[CloudMessageStore.itemsField])
        XCTAssertEqual(CloudMessageStore.messages(in: nil), [])
        XCTAssertEqual(Inbox.decode(["not json"]), [])
    }

    func testMemoryMessageStore() async throws {
        let now = day
        let store = MemoryMessageStore(clock: { now })
        try await store.send(PhoneMessage(id: "a", text: "one", createdAt: day))
        try await store.send(PhoneMessage(id: "b", text: "two", createdAt: day))
        let pending = try await store.pending()
        XCTAssertEqual(pending.map(\.id), ["a", "b"])
        try await store.remove(["a"])
        let left = try await store.pending()
        XCTAssertEqual(left.map(\.id), ["b"])
    }
}
