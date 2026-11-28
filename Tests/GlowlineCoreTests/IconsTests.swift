import XCTest
@testable import GlowlineCore

final class IconsTests: XCTestCase {
    func measured(_ source: String, _ id: String, _ body: String, value: Double? = nil, label: String? = nil, icon: String? = nil, goal: Double? = nil) -> Pill {
        var p = Pill(source: source, id: id, kind: .info, text: body, zone: .left, metric: id, value: value, label: label, icon: icon, goal: goal)
        p.body = body
        return p
    }

    func names(_ spec: IconSpec?) -> [String] {
        if case let .symbol(n, _)? = spec { return n }
        return []
    }

    func testSymbolNamesAreToldFromEmojiAndWords() {
        XCTAssertTrue(Icons.symbolLike("figure.walk"))
        XCTAssertTrue(Icons.symbolLike("battery.75percent"))
        XCTAssertTrue(Icons.symbolLike("sf:Anything"))
        XCTAssertFalse(Icons.symbolLike("\u{1F525}"))
        XCTAssertFalse(Icons.symbolLike("OK"))
        XCTAssertFalse(Icons.symbolLike("a"))
        XCTAssertFalse(Icons.symbolLike("two words"))
        XCTAssertFalse(Icons.symbolLike("ends."))
        XCTAssertEqual(Icons.ref("sf:bolt.fill"), .symbol(names: ["bolt.fill"], variable: nil))
        XCTAssertEqual(Icons.ref("\u{1F680}"), .text("\u{1F680}"))
        XCTAssertNil(Icons.ref(""))
    }

    func testEveryBuiltInValueHasASymbol() {
        for id in ["steps", "energy", "distance", "stand", "exercise", "sleep", "restingHeart", "heart", "walkingHeart", "workouts", "mindful", "water", "flights", "battery"] {
            XCTAssertFalse(names(Icons.curated(measured("health", id, "1", value: 1))).isEmpty, id)
        }
        for id in ["cpu", "memory", "pressure", "disk", "thermal"] {
            XCTAssertFalse(names(Icons.curated(measured("system", id, "1", value: 1))).isEmpty, id)
        }
        for (s, id) in [("battery", "battery"), ("battery", "battery.keyboard"), ("battery", "battery.mouse"), ("battery", "battery.trackpad"),
                        ("network", "online"), ("network", "vpn"), ("focus", "focus"), ("clock", "tokyo"), ("weather", "temperature"),
                        ("weather", "condition"), ("calendar", "next"), ("sitting", "sitting"), ("phone", "m1")] {
            XCTAssertFalse(names(Icons.curated(measured(s, id, "X", value: 1))).isEmpty, s + "/" + id)
        }
        for k in Kind.allCases {
            XCTAssertFalse(Icons.agent(k).isEmpty)
            XCTAssertFalse(names(Icons.curated(Pill(source: "godterm", id: "t", kind: k, text: "docs", zone: .center))).isEmpty)
        }
        XCTAssertNil(Icons.curated(Pill(source: "godterm", id: "more", kind: .info, text: "+3", zone: .center)))
        XCTAssertNil(Icons.curated(measured("someapp", "x", "1", value: 1)))
    }

    func testBatteryFollowsLevelAndCharging() {
        XCTAssertEqual(Icons.battery(5, charging: false).first, "battery.0percent")
        XCTAssertEqual(Icons.battery(30, charging: false).first, "battery.25percent")
        XCTAssertEqual(Icons.battery(55, charging: false).first, "battery.50percent")
        XCTAssertEqual(Icons.battery(80, charging: false).first, "battery.75percent")
        XCTAssertEqual(Icons.battery(97, charging: false).first, "battery.100percent")
        XCTAssertEqual(Icons.battery(40, charging: true).first, "battery.100percent.bolt")
        XCTAssertEqual(names(Icons.curated(measured("health", "battery", "81%", value: 81, label: "PHONE CHARGING"))).first, "battery.100percent.bolt")
        XCTAssertEqual(names(Icons.curated(measured("battery", "battery", "18%", value: 18, label: "BATTERY"))).first, "battery.25percent")
    }

    func testStatesPickTheirOwnSymbols() {
        XCTAssertEqual(names(Icons.curated(measured("network", "online", "OFFLINE NET", value: 0))).first, "wifi.slash")
        XCTAssertEqual(names(Icons.curated(measured("network", "online", "WI-FI NET", value: 1))).first, "wifi")
        XCTAssertEqual(names(Icons.curated(measured("network", "vpn", "ON VPN", value: 1))).first, "lock.shield.fill")
        XCTAssertEqual(names(Icons.curated(measured("system", "thermal", "SERIOUS", value: 2))).first, "thermometer.high")
        XCTAssertEqual(names(Icons.curated(measured("focus", "focus", "10:00", value: 600, label: "FOCUS PAUSED"))).first, "pause.circle.fill")
        XCTAssertEqual(names(Icons.curated(measured("health", "water", "1.2 L", value: 1.2, icon: "\u{1F4A7}"))).first, "drop.fill")
        XCTAssertEqual(names(Icons.curated(measured("health", "water", "1.2 L", value: 1.2, icon: "\u{1F4A7}\u{23F3}"))).first, "drop.halffull")
        XCTAssertEqual(names(Icons.curated(measured("health", "water", "1.2 L", value: 1.2, icon: "\u{1F4A7}\u{26A0}\u{FE0F}"))).first, "drop.triangle.fill")
        XCTAssertEqual(Icons.weather(code: 0, day: true).first, "sun.max.fill")
        XCTAssertEqual(Icons.weather(code: 0, day: false).first, "moon.stars.fill")
        XCTAssertEqual(Icons.weather(code: 63, day: true).first, "cloud.rain.fill")
        XCTAssertEqual(Icons.weather(code: 75, day: true).first, "cloud.snow.fill")
        XCTAssertEqual(Icons.weather(code: 96, day: true).first, "cloud.bolt.rain.fill")
        XCTAssertEqual(names(Icons.curated(measured("weather", "condition", "CLEAR SKY", value: 0, icon: "\u{1F319}"))).first, "moon.stars.fill")
    }

    func testIconSetDecidesWhatIsDrawn() {
        let steps = measured("health", "steps", "8,412 STEPS", value: 8412, icon: "\u{1F45F}")
        XCTAssertEqual(names(Icons.resolve(steps, set: .symbols)), ["figure.walk"])
        XCTAssertEqual(Icons.resolve(steps, set: .emoji), .text("\u{1F45F}"))
        XCTAssertNil(Icons.resolve(steps, set: .none))
        let d = steps.display(as: .full, icons: .symbols)
        XCTAssertEqual(d.text, "8,412 STEPS")
        XCTAssertNotNil(d.leading)
        XCTAssertEqual(steps.display(as: .full, icons: .emoji).text, "\u{1F45F} 8,412 STEPS")
        XCTAssertNil(steps.display(as: .full, icons: .emoji).leading)
        XCTAssertEqual(steps.display(as: .full, icons: .none).text, "8,412 STEPS")
    }

    func testAChosenIconWinsAndForeignIconsStayAsSent() {
        var steps = measured("health", "steps", "8,412 STEPS", value: 8412)
        steps.chosen = "star.fill"
        XCTAssertEqual(names(Icons.resolve(steps, set: .symbols)), ["star.fill"])
        steps.chosen = "\u{1F3C3}"
        XCTAssertEqual(Icons.resolve(steps, set: .symbols), .text("\u{1F3C3}"))
        let rocket = measured("someapp", "x", "LAUNCH", icon: "\u{1F680}")
        XCTAssertEqual(rocket.display(as: .full, icons: .symbols).text, "\u{1F680} LAUNCH")
        let bolt = measured("someapp", "y", "42 BOLTS", value: 42, icon: "sf:bolt.fill")
        XCTAssertEqual(names(bolt.display(as: .full, icons: .symbols).leading), ["bolt.fill"])
        XCTAssertEqual(names(bolt.display(as: .full, icons: .emoji).leading), ["bolt.fill"])
    }

    func testAGoalFillsAVariableSymbol() {
        let vol = measured("someapp", "v", "40", value: 40, icon: "speaker.wave.3.fill", goal: 100)
        XCTAssertEqual(Icons.resolve(vol, set: .symbols), .symbol(names: ["speaker.wave.3.fill"], variable: 0.4))
        let over = measured("someapp", "v", "140", value: 140, icon: "chart.bar.fill", goal: 100)
        XCTAssertEqual(Icons.resolve(over, set: .symbols), .symbol(names: ["chart.bar.fill"], variable: 1))
    }

    func testFormsKeepTheIconAndDropTheLabel() {
        var steps = measured("health", "steps", "8,412 STEPS", value: 8412)
        steps.mark = "checkmark.circle.fill"
        let compact = steps.display(as: .compact, icons: .symbols)
        XCTAssertEqual(compact.text, "8,412")
        XCTAssertNotNil(compact.leading)
        XCTAssertEqual(names(compact.trailing), ["checkmark.circle.fill"])
        let icon = steps.display(as: .icon, icons: .symbols)
        XCTAssertEqual(icon.text, "")
        XCTAssertNotNil(icon.leading)
        XCTAssertNil(icon.trailing)
        XCTAssertEqual(steps.display(as: .compact, icons: .none).text, "8,412 STEPS \u{2713}")
        XCTAssertNotEqual(steps.display(as: .full, icons: .symbols).signature, compact.signature)
    }

    func testMarksFollowTheIconSet() {
        XCTAssertEqual(Icons.mark("checkmark.circle.fill", set: .symbols), .symbol(names: ["checkmark.circle.fill"], variable: nil))
        XCTAssertEqual(Icons.mark("checkmark.circle.fill", set: .emoji), .text("\u{2713}"))
        XCTAssertEqual(Icons.mark("exclamationmark.triangle.fill", set: .none), .text("!"))
        XCTAssertEqual(Icons.mark("\u{2B50}", set: .symbols), .text("\u{2B50}"))
        XCTAssertNil(Icons.mark(nil, set: .symbols))
        XCTAssertEqual(Icons.plain("checkmark.circle.fill"), "\u{2713}")
        XCTAssertNil(Icons.plain("figure.walk"))
        XCTAssertEqual(Icons.plain("\u{1F525}"), "\u{1F525}")
    }

    func testExampleRulesMoveToSymbolsOnlyWhenUntouched() {
        var old = RuleSet()
        old.rules = RuleSet.examples.map { r in
            var q = r
            if let m = RuleSet.emojiMarks[r.id] { q.setMark = m }
            return q
        }
        old.seeded = RuleSet.examples.map(\.id) + ["goals"]
        var edited = old
        let i = edited.rules.firstIndex { $0.id == "example.steps-low" }!
        edited.rules[i].setMark = "\u{1F422}"
        let j = edited.rules.firstIndex { $0.id == "example.steps-goal" }!
        edited.rules[j].name = "Mine"
        XCTAssertTrue(old.seed())
        XCTAssertEqual(old.rules.first { $0.id == "example.steps-goal" }?.setMark, "checkmark.circle.fill")
        XCTAssertEqual(old.rules.first { $0.id == "example.steps-low" }?.setMark, "arrow.down.circle.fill")
        XCTAssertEqual(old.rules.first { $0.id == "example.stand-behind" }?.setMark, "exclamationmark.triangle.fill")
        XCTAssertFalse(old.seed())
        XCTAssertTrue(edited.seed())
        XCTAssertEqual(edited.rules[i].setMark, "\u{1F422}")
        XCTAssertEqual(edited.rules[j].setMark, "\u{2713}")
        XCTAssertEqual(edited.rules.first { $0.id == "example.stand-behind" }?.setMark, "exclamationmark.triangle.fill")
    }

    func testAPillIconPreferenceIsSavedAndApplied() throws {
        var set = RuleSet()
        set.setPill(source: "health", id: "steps", icon: "star.fill")
        let data = try JSONEncoder().encode(set)
        let back = try JSONDecoder().decode(RuleSet.self, from: data)
        XCTAssertEqual(back.pref("health", "steps")?.icon, "star.fill")
        let engine = Engine(back)
        let shown = engine.present([measured("health", "steps", "8,412 STEPS", value: 8412)])
        XCTAssertEqual(shown.first?.chosen, "star.fill")
        XCTAssertEqual(shown.first?.text, "8,412 STEPS")
        set.setPill(source: "health", id: "steps", icon: nil)
        XCTAssertNil(set.pref("health", "steps")?.icon)
    }

    func testSearchAndListing() {
        XCTAssertTrue(Icons.search("steps").contains { $0.name == "figure.walk" })
        XCTAssertTrue(Icons.search("bolt").contains { $0.name == "bolt.fill" })
        XCTAssertTrue(Icons.search("").count > 200)
        XCTAssertTrue(Icons.text("zzzz").contains("no curated name"))
        XCTAssertEqual(Set(Icons.search("").map(\.name)).count, Icons.search("").count)
    }

    func testIconSetIsAConfigKey() throws {
        XCTAssertEqual(try Control.parse(#"{"op":"config","key":"iconSet","value":"emoji"}"#), .config(key: "iconSet", value: .text("emoji")))
        XCTAssertThrowsError(try Control.parse(#"{"op":"config","key":"iconSet","value":"clipart"}"#))
    }
}
