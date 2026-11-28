import XCTest
@testable import GlowlineCore

final class WaterTests: XCTestCase {
    func testPlainNumbersAreMilliliters() {
        XCTAssertEqual(WaterAmount.parse("250"), 250)
        XCTAssertEqual(WaterAmount.parse("250ml"), 250)
        XCTAssertEqual(WaterAmount.parse("250 ML"), 250)
        XCTAssertEqual(WaterAmount.parse("0.5l"), 500)
        XCTAssertEqual(WaterAmount.parse("0,5 l"), 500)
        XCTAssertEqual(WaterAmount.parse("33cl"), 330)
    }

    func testOuncesAndCups() {
        XCTAssertEqual(WaterAmount.parse("8oz"), 236.6)
        XCTAssertEqual(WaterAmount.parse("8 fl oz"), 236.6)
        XCTAssertEqual(WaterAmount.parse("1 cup"), 236.6)
    }

    func testGlassesUseTheConfiguredSize() {
        XCTAssertEqual(WaterAmount.parse("1 glass"), 250)
        XCTAssertEqual(WaterAmount.parse("glass"), 250)
        XCTAssertEqual(WaterAmount.parse("2 glasses", glass: 300), 600)
        XCTAssertEqual(WaterAmount.parse("1.5 glass", glass: 200), 300)
    }

    func testRejectsNonsenseAndExtremes() {
        XCTAssertNil(WaterAmount.parse(""))
        XCTAssertNil(WaterAmount.parse("lots"))
        XCTAssertNil(WaterAmount.parse("250 beers"))
        XCTAssertNil(WaterAmount.parse("0"))
        XCTAssertNil(WaterAmount.parse("-250"))
        XCTAssertNil(WaterAmount.parse("9000"))
        XCTAssertNil(WaterAmount.parse("30 glasses"))
    }

    func testGlassSizeFallsBackWhenOutOfRange() {
        XCTAssertEqual(WaterAmount.glass(nil), 250)
        XCTAssertEqual(WaterAmount.glass(10), 250)
        XCTAssertEqual(WaterAmount.glass(330), 330)
        XCTAssertEqual(WaterAmount.describe(236.6), "236.6 ml")
        XCTAssertEqual(WaterAmount.describe(250), "250 ml")
    }

    func testWaterOpRoundTrips() throws {
        for action in [WaterAction.log(milliliters: 250), .glasses(2), .undo] {
            XCTAssertEqual(try Control.parse(Control.water(action).line), .water(action))
        }
    }

    func testWaterOpRejectsBadInput() {
        XCTAssertThrowsError(try Control.parse(#"{"op":"water"}"#))
        XCTAssertThrowsError(try Control.parse(#"{"op":"water","ml":0}"#))
        XCTAssertThrowsError(try Control.parse(#"{"op":"water","ml":"250"}"#))
        XCTAssertThrowsError(try Control.parse(#"{"op":"water","ml":99999}"#))
        XCTAssertThrowsError(try Control.parse(#"{"op":"water","glasses":0}"#))
        XCTAssertThrowsError(try Control.parse(#"{"op":"water","action":"spill"}"#))
    }

    func testGlassSettingIsRangeChecked() throws {
        XCTAssertEqual(try Control.parse(#"{"op":"config","key":"waterGlass","value":300}"#), .config(key: "waterGlass", value: .number(300)))
        XCTAssertThrowsError(try Control.parse(#"{"op":"config","key":"waterGlass","value":5}"#))
    }

    func testWaterGoalAndExamplesAreSeededOnce() {
        var fresh = RuleSet()
        XCTAssertTrue(fresh.seed())
        XCTAssertEqual(fresh.goals["water"], 2000)
        XCTAssertTrue(fresh.rules.contains { $0.id == "example.water-goal" })
        XCTAssertTrue(fresh.rules.contains { $0.id == "example.water-low" })
        XCTAssertFalse(fresh.seed())
        var old = RuleSet(goals: ["steps": 9000, "water": 3000], seeded: ["goals"] + RuleSet.examples.prefix(5).map(\.id))
        XCTAssertTrue(old.seed())
        XCTAssertEqual(old.goals["water"], 3000)
        XCTAssertEqual(old.goals["steps"], 9000)
        XCTAssertEqual(old.rules.map(\.id), ["example.water-goal", "example.water-low"])
        old.rules.removeAll()
        XCTAssertFalse(old.seed())
        XCTAssertEqual(old.rules, [])
    }

    func testWaterRulesJudgeMilliliters() {
        var set = RuleSet()
        _ = set.seed()
        let e = Engine(set)
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(identifier: "UTC") ?? .current
        func at(_ hour: Int) -> Date {
            utc.date(from: DateComponents(year: 2030, month: 3, day: 4, hour: hour)) ?? Date(timeIntervalSince1970: 0)
        }
        func shown(_ ml: Double, at now: Date) -> Pill? {
            let r = Reading(id: "water", label: "L WATER", value: ml, text: "x", unit: "ml", icon: "W")
            let store = Store()
            e.route(.data(r.pill(source: "health", zone: .left)), now: now, calendar: utc).forEach { store.apply($0, now: now) }
            return e.present(store.snapshot().pills, now: now, calendar: utc).first
        }
        XCTAssertEqual(shown(2100, at: at(12))?.kind, .done)
        XCTAssertNotNil(shown(2100, at: at(12))?.mark)
        XCTAssertEqual(shown(400, at: at(16))?.kind, .needs)
        XCTAssertEqual(shown(400, at: at(12))?.kind, .info)
        XCTAssertEqual(shown(1500, at: at(16))?.kind, .info)
    }
}
