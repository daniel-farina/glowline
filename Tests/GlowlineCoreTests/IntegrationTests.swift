import XCTest
@testable import GlowlineCore

final class IntegrationTests: XCTestCase {
    func utc() -> Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC") ?? .current
        return c
    }

    func at(_ hour: Int, _ minute: Int = 0) -> Date {
        utc().date(from: DateComponents(year: 2030, month: 3, day: 4, hour: hour, minute: minute)) ?? Date(timeIntervalSince1970: 0)
    }

    func seeded() -> RuleSet {
        var set = RuleSet()
        _ = set.seed()
        return set
    }

    func shown(_ readings: [Reading], source: String = "health", zone: Zone = .left, now: Date) -> [String: Pill] {
        let e = Engine(seeded())
        let s = Store()
        for r in readings {
            e.route(.data(r.pill(source: source, zone: zone)), now: now, calendar: utc()).forEach { s.apply($0, now: now) }
        }
        var out: [String: Pill] = [:]
        for p in e.present(s.snapshot().pills, now: now, calendar: utc()) { out[p.id] = p }
        return out
    }

    func testFewStepsInTheAfternoonAreMarkedOnAHealthPill() {
        let low = Reading(id: "steps", label: "STEPS", value: 2000, text: "2,000", unit: "steps", icon: "S")
        let late = shown([low], now: at(16))
        XCTAssertEqual(late["steps"]?.kind, .needs)
        XCTAssertNotNil(late["steps"]?.mark)
        let early = shown([low], now: at(10))
        XCTAssertEqual(early["steps"]?.kind, .info)
        XCTAssertNil(early["steps"]?.mark)
    }

    func testReachedStepGoalIsMarkedDone() {
        let many = Reading(id: "steps", label: "STEPS", value: 9000, text: "9,000", unit: "steps")
        let p = shown([many], now: at(11))["steps"]
        XCTAssertEqual(p?.kind, .done)
        XCTAssertEqual(p?.mark, "checkmark.circle.fill")
    }

    func testStandBehindGetsAWarningAndOtherValuesStayAsSent() {
        let stand = Reading(id: "stand", label: "STAND HR", value: 1, text: "1", unit: "hours")
        let sleep = Reading(id: "sleep", label: "SLEEP", value: 431, text: "7H 11M", unit: "min", icon: "Z")
        let heart = Reading(id: "restingHeart", label: "RESTING BPM", value: 58, text: "58", unit: "bpm")
        let pills = shown([stand, sleep, heart], now: at(20))
        XCTAssertEqual(pills["stand"]?.mark, "exclamationmark.triangle.fill")
        XCTAssertEqual(pills["sleep"]?.kind, .info)
        XCTAssertNil(pills["sleep"]?.mark)
        XCTAssertTrue(pills["sleep"]?.text.contains("7H 11M") ?? false)
        XCTAssertNil(pills["restingHeart"]?.mark)
    }

    func testFailedTextTurnsRedForAnySourceIncludingThePhone() throws {
        let e = Engine(seeded())
        let s = Store()
        let now = at(12)
        let c = try Command.parse(#"{"op":"pill","source":"phone","id":"msg-1","kind":"info","text":"Backup failed","zone":"center","ttl":15}"#)
        e.route(c, now: now, calendar: utc()).forEach { s.apply($0, now: now) }
        let p = e.present(s.snapshot().pills, now: now, calendar: utc()).first
        XCTAssertEqual(p?.kind, .blocked)
        XCTAssertEqual(p?.source, "phone")
    }

    func testSystemReadingsCanBeJudgedByAUserRule() {
        var set = seeded()
        set.rules.append(Rule(id: "t", name: "low battery", metric: "battery", below: 20, action: .restyle, setKind: .needs))
        let e = Engine(set)
        let s = Store()
        let now = at(12)
        let r = Reading(id: "battery", label: "BATTERY", value: 12, text: "12%", unit: "%")
        e.route(.data(r.pill(source: "battery", zone: .right)), now: now, calendar: utc()).forEach { s.apply($0, now: now) }
        XCTAssertEqual(e.present(s.snapshot().pills, now: now, calendar: utc()).first?.kind, .needs)
    }

    func testFocusControlParses() throws {
        XCTAssertEqual(try Control.parse(#"{"op":"focus","action":"start","minutes":25}"#), .focus(.start(minutes: 25)))
        XCTAssertEqual(try Control.parse(#"{"op":"focus","action":"start"}"#), .focus(.start(minutes: 25)))
        XCTAssertEqual(try Control.parse(#"{"op":"focus","action":"break"}"#), .focus(.rest(minutes: 5)))
        XCTAssertEqual(try Control.parse(#"{"op":"focus","action":"pause"}"#), .focus(.pause))
        XCTAssertThrowsError(try Control.parse(#"{"op":"focus","action":"start","minutes":0}"#))
        XCTAssertThrowsError(try Control.parse(#"{"op":"focus","action":"dance"}"#))
        XCTAssertNil(try Control.parse(#"{"op":"status"}"#))
        XCTAssertNil(try Control.parse("not json"))
    }

    func testSourceAndConfigControlsParseAndRoundTrip() throws {
        let all: [Control] = [
            .focus(.rest(minutes: 10)), .focus(.resume), .focus(.cancel),
            .source(id: "battery", on: true), .source(id: "system", on: false),
            .config(key: "clockZones", value: .list(["Asia/Tokyo", "HQ=America/New_York"])),
            .config(key: "clockTwelveHour", value: .flag(true)),
            .config(key: "weatherCity", value: .text("Lisbon")),
            .config(key: "weatherLatitude", value: .number(-33.5)),
            .config(key: "weatherCity", value: .none),
        ]
        for c in all { XCTAssertEqual(try Control.parse(c.line), c) }
        XCTAssertThrowsError(try Control.parse(#"{"op":"config","key":"clockZones","value":["Nowhere/Atlantis"]}"#))
        XCTAssertThrowsError(try Control.parse(#"{"op":"config","key":"weatherLatitude","value":120}"#))
        XCTAssertThrowsError(try Control.parse(#"{"op":"config","key":"thickness","value":2}"#))
        XCTAssertThrowsError(try Control.parse(#"{"op":"source","id":"battery","on":"yes"}"#))
    }
}
