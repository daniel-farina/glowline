import XCTest
@testable import GlowlineCore

final class PillsTests: XCTestCase {
    let t0 = Date(timeIntervalSince1970: 1_000_000)
    let us = Locale(identifier: "en_US")

    func utc() -> Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC") ?? .current
        return c
    }

    func at(_ hour: Int, _ minute: Int = 0) -> Date {
        utc().date(from: DateComponents(year: 2030, month: 3, day: 4, hour: hour, minute: minute)) ?? t0
    }

    func steps(_ value: Double, goal: Double? = nil, source: String = "walk") -> Command {
        .data(DataPill(source: source, id: "steps", zone: .left, metric: "steps", value: value, label: "steps", goal: goal))
    }

    func shown(_ set: RuleSet, _ commands: [Command], now: Date? = nil) -> [Pill] {
        let e = Engine(set)
        let s = Store()
        let when = now ?? at(12)
        for c in commands { e.route(c, now: when, calendar: utc()).forEach { s.apply($0, now: when) } }
        return e.present(s.snapshot().pills, now: when, calendar: utc())
    }

    func testPlainPillStillParsesAsBefore() throws {
        let c = try Command.parse(#"{"op":"pill","source":"a","id":"b","text":"hi"}"#)
        XCTAssertEqual(c, .pill(source: "a", id: "b", kind: .info, text: "hi", zone: .center, ttl: nil, open: nil))
    }

    func testMetricPillParsesAndRoundTrips() throws {
        let line = #"{"op":"pill","source":"walk","id":"steps","metric":"steps","value":6240,"unit":"steps","label":"Steps","icon":"S","goal":8000,"zone":"left"}"#
        let c = try Command.parse(line)
        guard case let .data(d) = c else { return XCTFail("expected a measured pill") }
        XCTAssertEqual(d.value, 6240)
        XCTAssertEqual(d.goal, 8000)
        XCTAssertEqual(d.metric, "steps")
        XCTAssertNil(d.text)
        XCTAssertEqual(try Command.parse(c.line), c)
    }

    func testMetricPillNeedsTextOrValue() {
        XCTAssertThrowsError(try Command.parse(#"{"op":"pill","source":"a","id":"b","metric":"steps"}"#))
        XCTAssertThrowsError(try Command.parse(#"{"op":"pill","source":"a","id":"b","value":"12"}"#))
    }

    func testTextIsMadeFromTheValueWhenLeftOut() {
        XCTAssertEqual(Metric.body(value: 6240, unit: "steps", label: "Steps", locale: us), "6,240 STEPS")
        XCTAssertEqual(Metric.body(value: 4.13, unit: "km", label: nil, locale: us), "4.1 KM")
        XCTAssertEqual(DataPill(source: "a", id: "b", text: "As sent", value: 3).body, "As sent")
    }

    func testIconLeadsTheText() {
        let p = shown(RuleSet(), [.data(DataPill(source: "a", id: "b", text: "42 THINGS", value: 42, icon: "*"))])
        XCTAssertEqual(p.first?.text, "* 42 THINGS")
        XCTAssertEqual(p.first?.body, "42 THINGS")
    }

    func testReadingBecomesAMetricPill() {
        let r = Reading(id: "battery", label: "BATTERY", value: 82, text: "82%", unit: "%", icon: "B")
        let d = r.pill(source: "power", zone: .right)
        XCTAssertEqual(d.body, "82% BATTERY")
        XCTAssertEqual(d.metric, "battery")
        XCTAssertEqual(d.zone, .right)
        XCTAssertEqual(d.value, 82)
    }

    func testBelowWithTimeWindowOnlyAppliesAfterTheHour() {
        let rule = Rule(id: "low", metric: "steps", below: 3000, after: "15:00", action: .restyle, setKind: .needs, setMark: ":(")
        let set = RuleSet(rules: [rule])
        XCTAssertEqual(shown(set, [steps(1200)], now: at(14, 59)).first?.kind, .info)
        let late = shown(set, [steps(1200)], now: at(15, 0)).first
        XCTAssertEqual(late?.kind, .needs)
        XCTAssertEqual(late?.mark, ":(")
        XCTAssertTrue(late?.text.hasSuffix(" :(") ?? false)
        XCTAssertEqual(shown(set, [steps(3000)], now: at(16)).first?.kind, .info)
    }

    func testBetweenUsesAtLeastAndBelow() {
        let rule = Rule(id: "mid", metric: "steps", below: 200, atLeast: 100, action: .restyle, setKind: .violet)
        let set = RuleSet(rules: [rule])
        XCTAssertEqual(shown(set, [steps(99)]).first?.kind, .info)
        XCTAssertEqual(shown(set, [steps(100)]).first?.kind, .violet)
        XCTAssertEqual(shown(set, [steps(200)]).first?.kind, .info)
    }

    func testGoalPercentUsesThePillGoalThenTheSharedGoal() {
        let rule = Rule(id: "goal", metric: "steps", goalPercent: 100, action: .restyle, setKind: .done, setMark: "ok")
        XCTAssertEqual(shown(RuleSet(rules: [rule]), [steps(500, goal: 400)]).first?.kind, .done)
        XCTAssertEqual(shown(RuleSet(rules: [rule]), [steps(500)]).first?.kind, .info)
        let shared = RuleSet(rules: [rule], goals: ["steps": 8000])
        XCTAssertEqual(shown(shared, [steps(7999)]).first?.kind, .info)
        XCTAssertEqual(shown(shared, [steps(8000)]).first?.mark, "ok")
    }

    func testPaceBehindComparesWithTheTimeOfDay() {
        let rule = Rule(id: "stand", metric: "stand", pace: .behind, action: .restyle, setMark: "!")
        let set = RuleSet(rules: [rule], goals: ["stand": 12])
        func stand(_ v: Double) -> Command { .data(DataPill(source: "h", id: "stand", metric: "stand", value: v)) }
        XCTAssertNil(shown(set, [stand(0)], now: at(8)).first?.mark)
        XCTAssertEqual(shown(set, [stand(2)], now: at(15)).first?.mark, "!")
        XCTAssertNil(shown(set, [stand(6)], now: at(15)).first?.mark)
    }

    func testTemplateFillsPlaceholders() {
        let rule = Rule(id: "t", metric: "steps", action: .restyle, template: "{value} of {goal} {label} ({percent}%)")
        let p = shown(RuleSet(rules: [rule], goals: ["steps": 8000]), [steps(2000)]).first
        XCTAssertEqual(p?.body, "\(Metric.number(2000)) of \(Metric.number(8000)) steps (25%)")
    }

    func testFirstMatchWinsUnlessTheRuleContinues() {
        let a = Rule(id: "a", metric: "steps", action: .restyle, setKind: .violet)
        let b = Rule(id: "b", metric: "steps", action: .restyle, setKind: .magenta, setMark: "b")
        XCTAssertNil(shown(RuleSet(rules: [a, b]), [steps(1)]).first?.mark)
        var first = a
        first.goesOn = true
        let p = shown(RuleSet(rules: [first, b]), [steps(1)]).first
        XCTAssertEqual(p?.kind, .violet)
        XCTAssertEqual(p?.mark, "b")
    }

    func testHideDropsThePill() {
        let rule = Rule(id: "h", metric: "steps", below: 10, action: .mute)
        XCTAssertTrue(shown(RuleSet(rules: [rule]), [steps(3)]).isEmpty)
        XCTAssertEqual(shown(RuleSet(rules: [rule]), [steps(30)]).count, 1)
    }

    func testEscalateOnAValueFiresAStrip() {
        let rule = Rule(id: "sit", source: "sitting", metric: "sitting", atLeast: 90, action: .escalate, setKind: .blocked, effect: .needs, seconds: 10)
        let e = Engine(RuleSet(rules: [rule]))
        func sit(_ m: Double) -> Command { .data(DataPill(source: "sitting", id: "move", kind: .needs, text: "SITTING", zone: .left, metric: "sitting", value: m)) }
        XCTAssertEqual(e.route(sit(60)).count, 1)
        let out = e.route(sit(90))
        XCTAssertEqual(out.last, .strip(source: "sitting" + Engine.escalated, effect: .needs, ttl: 10))
    }

    func testValueRulesNeverMatchStrips() {
        let rule = Rule(id: "m", metric: "steps", action: .mute)
        let e = Engine(RuleSet(rules: [rule]))
        XCTAssertEqual(e.effect([(source: "walk", effect: .working)], now: t0), .working)
    }

    func testDisabledPillIsHiddenAndOthersStay() {
        var set = RuleSet()
        set.setPill(source: "walk", id: "steps", enabled: false)
        let other = Command.data(DataPill(source: "walk", id: "energy", value: 5))
        XCTAssertEqual(shown(set, [steps(5), other]).map(\.id), ["energy"])
        XCTAssertFalse(Engine(set).wanted(source: "walk", ids: ["steps"]))
        XCTAssertTrue(Engine(set).wanted(source: "walk", ids: ["steps", "energy"]))
        set.setPill(source: "walk", id: "steps", enabled: true)
        XCTAssertEqual(shown(set, [steps(5)]).count, 1)
    }

    func testUserOrderBeatsArrivalOrder() {
        func p(_ id: String) -> Command { .pill(source: "s", id: id, kind: .info, text: id, zone: .left, ttl: nil, open: nil) }
        var set = RuleSet()
        let arrival = [(source: "s", id: "a"), (source: "s", id: "b"), (source: "s", id: "c")]
        XCTAssertEqual(shown(set, [p("a"), p("b"), p("c")]).map(\.id), ["a", "b", "c"])
        set.placePill(source: "s", id: "c", zone: .left, index: 0, order: arrival)
        XCTAssertEqual(shown(set, [p("a"), p("b"), p("c")]).map(\.id), ["c", "a", "b"])
        XCTAssertEqual(shown(set, [p("b"), p("d"), p("c"), p("a")]).map(\.id), ["c", "a", "b", "d"])
    }

    func testMovingToAnotherZoneKeepsTheOtherZoneOrder() {
        func p(_ id: String, _ z: Zone) -> Command { .pill(source: "s", id: id, kind: .info, text: id, zone: z, ttl: nil, open: nil) }
        var set = RuleSet()
        set.placePill(source: "s", id: "b", zone: .left, index: 0, order: [(source: "s", id: "a"), (source: "s", id: "b")])
        set.placePill(source: "s", id: "a", zone: .right, index: Int.max, order: [(source: "s", id: "x")])
        let out = shown(set, [p("a", .left), p("b", .left), p("x", .right)])
        XCTAssertEqual(out.filter { $0.zone == .left }.map(\.id), ["b"])
        XCTAssertEqual(out.filter { $0.zone == .right }.map(\.id), ["x", "a"])
    }

    func testExamplesAreSeededOnceAndNeverReturnAfterDeletion() {
        var set = RuleSet()
        XCTAssertTrue(set.seed())
        XCTAssertEqual(set.rules.map(\.id), RuleSet.examples.map(\.id))
        XCTAssertEqual(set.goals["steps"], 8000)
        XCTAssertFalse(set.seed())
        set.rules.removeAll { $0.id == "example.failed" }
        set.goals["steps"] = 5000
        XCTAssertFalse(set.seed())
        XCTAssertFalse(set.rules.contains { $0.id == "example.failed" })
        XCTAssertEqual(set.goals["steps"], 5000)
        XCTAssertTrue(set.problems.isEmpty)
    }

    func testSeedingKeepsTheUsersOwnRules() throws {
        var set = try RuleSet.parse(Data(#"{"rules":[{"id":"mine","source":"ci","action":"mute"}]}"#.utf8))
        XCTAssertTrue(set.seed())
        XCTAssertEqual(set.rules.first?.id, "mine")
        XCTAssertEqual(set.rules.count, 1 + RuleSet.examples.count)
    }

    func testExampleRulesBehaveAsDescribed() {
        var set = RuleSet()
        _ = set.seed()
        XCTAssertEqual(shown(set, [steps(8000, source: "health")]).first?.kind, .done)
        XCTAssertEqual(shown(set, [steps(2000, source: "health")], now: at(16)).first?.kind, .needs)
        XCTAssertEqual(shown(set, [steps(2000, source: "health")], now: at(10)).first?.kind, .info)
        let failed = shown(set, [.pill(source: "ci", id: "x", kind: .info, text: "build failed", zone: .center, ttl: nil, open: nil)])
        XCTAssertEqual(failed.first?.kind, .blocked)
    }

    func testRulesFileRoundTripsNewFields() throws {
        var set = RuleSet()
        _ = set.seed()
        set.setPill(source: "health", id: "energy", enabled: false)
        set.rules[0].goesOn = true
        let back = try RuleSet.parse(set.json())
        XCTAssertEqual(back, set)
        let text = String(decoding: set.json(), as: UTF8.self)
        XCTAssertTrue(text.contains("\"continue\" : true"))
    }

    func testBadTimesAndGoalsAreReported() {
        var set = RuleSet(rules: [Rule(id: "x", metric: "steps", after: "25:00")])
        set.goals["steps"] = 0
        XCTAssertEqual(set.problems.count, 2)
    }

    func testOwnedRulesMergeAndRemove() {
        var set = RuleSet(rules: [Rule(id: "mine", source: "ci")])
        XCTAssertEqual(set.merge([Rule(id: "one", metric: "steps"), Rule(id: "mine", metric: "x")], owner: "app"), 2)
        XCTAssertEqual(set.rules.map(\.id), ["mine", "one", "app.mine"])
        XCTAssertEqual(set.merge([Rule(id: "two")], owner: "app"), 1)
        XCTAssertEqual(set.rules.map(\.id), ["mine", "two"])
        XCTAssertEqual(set.remove(owner: "app"), 1)
        XCTAssertEqual(set.rules.map(\.id), ["mine"])
    }

    func testStatusCarriesTheMeasure() {
        let s = Store()
        s.apply(steps(12, goal: 20), now: t0)
        let sources = s.status()["sources"] as? [String: [String: Any]]
        let pill = (sources?["walk"]?["pills"] as? [[String: Any]])?.first
        XCTAssertEqual(pill?["value"] as? Double, 12)
        XCTAssertEqual(pill?["metric"] as? String, "steps")
    }
}
