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

    func testNamedContainersAndLitreVariantsParse() {
        XCTAssertEqual(WaterAmount.parse("sip"), 100)
        XCTAssertEqual(WaterAmount.parse("2 sips"), 200)
        XCTAssertEqual(WaterAmount.parse("cup"), 236.6)
        XCTAssertEqual(WaterAmount.parse("bottle"), 500)
        XCTAssertEqual(WaterAmount.parse("small bottle"), 500)
        XCTAssertEqual(WaterAmount.parse("2 bottles"), 1000)
        XCTAssertEqual(WaterAmount.parse("large bottle"), 1500)
        XCTAssertEqual(WaterAmount.parse("0.5l"), 500)
        XCTAssertEqual(WaterAmount.parse("1.5l"), 1500)
        XCTAssertEqual(WaterAmount.parse("1.5 liter"), 1500)
        XCTAssertEqual(WaterAmount.parse("1.5 liters"), 1500)
        XCTAssertEqual(WaterAmount.parse("1.5 litre"), 1500)
    }

    func testShortFormattingForMetricAndUS() {
        let metric = Locale(identifier: "en_GB")
        XCTAssertEqual(WaterAmount.short(100, locale: metric), "100 ml")
        XCTAssertEqual(WaterAmount.short(250, locale: metric), "250 ml")
        XCTAssertEqual(WaterAmount.short(350, locale: metric), "350 ml")
        XCTAssertEqual(WaterAmount.short(500, locale: metric), "0.5 L")
        XCTAssertEqual(WaterAmount.short(750, locale: metric), "750 ml")
        XCTAssertEqual(WaterAmount.short(1000, locale: metric), "1 L")
        XCTAssertEqual(WaterAmount.short(1200, locale: metric), "1.2 L")
        XCTAssertEqual(WaterAmount.short(1500, locale: metric), "1.5 L")
        XCTAssertEqual(WaterAmount.short(2000, locale: metric), "2 L")

        let us = Locale(identifier: "en_US")
        XCTAssertEqual(WaterAmount.short(118.3, locale: us), "4 oz")
        XCTAssertEqual(WaterAmount.short(236.6, locale: us), "8 oz")
        XCTAssertEqual(WaterAmount.short(473.2, locale: us), "16 oz")
        XCTAssertEqual(WaterAmount.short(709.8, locale: us), "24 oz")
        XCTAssertEqual(WaterAmount.short(946.4, locale: us), "32 oz")
        XCTAssertEqual(WaterAmount.short(1478.7, locale: us), "50 oz")
    }

    func testWaterPresetDefaultsForMetricAndUS() throws {
        let metric = WaterPreset.defaults(locale: Locale(identifier: "en_GB"))
        XCTAssertEqual(metric.count, 6)
        XCTAssertEqual(metric.map(\.label), ["Sip", "Cup", "Glass", "Small bottle", "1 L bottle", "1.5 L bottle"])
        XCTAssertEqual(metric.map(\.milliliters), [100, 250, 350, 500, 1000, 1500])
        XCTAssertEqual(metric.map(\.symbol), ["drop", "cup.and.saucer.fill", "mug.fill", "waterbottle.fill", "waterbottle.fill", "waterbottle.fill"])

        let us = WaterPreset.defaults(locale: Locale(identifier: "en_US"))
        XCTAssertEqual(us.count, 6)
        XCTAssertEqual(us.map(\.label), ["Sip", "Cup", "Bottle", "Large", "Quart", "Big bottle"])
        XCTAssertEqual(us.map(\.milliliters), [118.3, 236.6, 473.2, 709.8, 946.4, 1478.7])
        XCTAssertEqual(us.map(\.symbol), ["drop", "cup.and.saucer.fill", "waterbottle.fill", "waterbottle.fill", "waterbottle.fill", "waterbottle.fill"])

        let encoded = try JSONEncoder().encode(metric)
        let decoded = try JSONDecoder().decode([WaterPreset].self, from: encoded)
        XCTAssertEqual(decoded, metric)
    }

    func testWaterPresetParseListSupportsNumbersAndNamedAmounts() {
        let metric = Locale(identifier: "en_GB")
        let numeric = WaterPreset.parseList("100,250,500,1000,1500", locale: metric)
        XCTAssertEqual(numeric?.map(\.milliliters), [100, 250, 500, 1000, 1500])
        XCTAssertEqual(numeric?.map(\.label), ["100 ml", "250 ml", "0.5 L", "1 L", "1.5 L"])
        XCTAssertEqual(numeric?.map(\.symbol), ["drop", "cup.and.saucer.fill", "waterbottle.fill", "waterbottle.fill", "waterbottle.fill"])

        let named = WaterPreset.parseList("Sip=100ml,Bottle=500ml,Big=1.5l", locale: metric)
        XCTAssertEqual(named?.map(\.label), ["Sip", "Bottle", "Big"])
        XCTAssertEqual(named?.map(\.milliliters), [100, 500, 1500])

        let spaced = WaterPreset.parseList("Sip = 100 ml, Cup = 250 ml, Bottle = 1.5 l", locale: metric)
        XCTAssertEqual(spaced?.map(\.label), ["Sip", "Cup", "Bottle"])
        XCTAssertEqual(spaced?.map(\.milliliters), [100, 250, 1500])

        let dupes = WaterPreset.parseList("Cup=250ml,Cup=300ml", locale: metric)
        XCTAssertEqual(dupes?.count, 2)
        XCTAssertEqual(Set(dupes?.map(\.id) ?? []).count, 2)

        XCTAssertNil(WaterPreset.parseList(""))
        XCTAssertNil(WaterPreset.parseList("   "))
        XCTAssertNil(WaterPreset.parseList("100,nope"))
        XCTAssertNil(WaterPreset.parseList("=250ml"))
        XCTAssertNil(WaterPreset.parseList("Sip="))
        XCTAssertNil(WaterPreset.parseList("Sip=99999ml"))
        XCTAssertNil(WaterPreset.parseList(Array(repeating: "100", count: 13).joined(separator: ",")))
    }

    func testWaterPresetsConfigKeyRoundTripsAndValidates() throws {
        XCTAssertTrue(Control.Key.allCases.contains(.waterPresets))
        let textConfig = Control.config(key: Control.Key.waterPresets.rawValue, value: .text("Sip=100ml,Bottle=500ml,Big=1.5l"))
        XCTAssertEqual(try Control.parse(textConfig.line), textConfig)

        let listConfig = Control.config(key: Control.Key.waterPresets.rawValue, value: .list(["100", "250", "500"]))
        XCTAssertEqual(try Control.parse(listConfig.line), listConfig)

        let resetConfig = Control.config(key: Control.Key.waterPresets.rawValue, value: .none)
        XCTAssertEqual(try Control.parse(resetConfig.line), resetConfig)
        XCTAssertEqual(try Control.parse(#"{"op":"config","key":"waterPresets","value":""}"#), resetConfig)

        XCTAssertThrowsError(try Control.parse(#"{"op":"config","key":"waterPresets","value":"100,bogus"}"#))
        XCTAssertThrowsError(try Control.parse(#"{"op":"config","key":"waterPresets","value":250}"#))
        XCTAssertThrowsError(try Control.parse(#"{"op":"config","key":"waterPresets","value":["bad"]}"#))
    }
}
