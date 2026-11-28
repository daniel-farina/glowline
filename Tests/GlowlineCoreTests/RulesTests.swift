import XCTest
@testable import GlowlineCore

final class RulesTests: XCTestCase {
    let t0 = Date(timeIntervalSince1970: 1_000_000)

    func pill(_ source: String, _ text: String, _ kind: Kind = .info, _ zone: Zone = .center, ttl: Double? = nil) -> Command {
        .pill(source: source, id: "x", kind: kind, text: text, zone: zone, ttl: ttl, open: nil)
    }

    func shown(_ engine: Engine, _ commands: [Command]) -> [Pill] {
        let s = Store()
        for c in commands { engine.route(c).forEach { s.apply($0, now: t0) } }
        return engine.present(s.snapshot().pills)
    }

    func utc() -> Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC") ?? .current
        return c
    }

    func at(_ hour: Int, _ minute: Int) -> Date {
        utc().date(from: DateComponents(year: 2030, month: 3, day: 4, hour: hour, minute: minute)) ?? t0
    }

    func testNoRulesShowsEverythingAsSent() {
        let e = Engine()
        let c = pill("build", "api", .working, .left, ttl: 9)
        XCTAssertEqual(e.route(c), [c])
        let p = shown(e, [c])
        XCTAssertEqual(p.map(\.kind), [.working])
        XCTAssertEqual(p.map(\.zone), [.left])
        XCTAssertEqual(e.effect([(source: "build", effect: .working)], now: t0), .working)
    }

    func testFirstMatchingRuleWinsAndDisabledRulesAreSkipped() {
        let e = Engine(RuleSet(rules: [
            Rule(id: "0", enabled: false, source: "build", action: .mute),
            Rule(id: "1", source: "build", contains: "API", action: .restyle, setKind: .magenta),
            Rule(id: "2", source: "*", action: .mute),
        ]))
        XCTAssertEqual(shown(e, [pill("build", "recipe-api")]).map(\.kind), [.magenta])
        XCTAssertEqual(shown(e, [pill("build", "docs")]).count, 0)
        XCTAssertEqual(shown(e, [pill("other", "recipe-api")]).count, 0)
    }

    func testMatchesOnKindContainsAndRegex() {
        let e = Engine(RuleSet(rules: [
            Rule(id: "k", source: "*", kind: .done, action: .mute),
            Rule(id: "r", source: "mail", regex: "^invoice \\d+$", action: .restyle, setZone: .right),
        ]))
        XCTAssertEqual(shown(e, [pill("a", "finished", .done)]).count, 0)
        XCTAssertEqual(shown(e, [pill("a", "finished", .info)]).count, 1)
        XCTAssertEqual(shown(e, [pill("mail", "Invoice 42")]).map(\.zone), [.right])
        XCTAssertEqual(shown(e, [pill("mail", "invoice due")]).map(\.zone), [.center])
    }

    func testRestyleOverridesKindZoneAndTtl() {
        let e = Engine(RuleSet(rules: [Rule(id: "1", source: "chat", action: .restyle, setKind: .violet, setZone: .left, setTtl: 5)]))
        XCTAssertEqual(e.route(pill("chat", "hi", ttl: 60)), [pill("chat", "hi", ttl: 5)])
        let p = shown(e, [pill("chat", "hi")])
        XCTAssertEqual(p.map(\.kind), [.violet])
        XCTAssertEqual(p.map(\.zone), [.left])
        let forever = Engine(RuleSet(rules: [Rule(id: "1", source: "chat", action: .restyle, setTtl: 0)]))
        XCTAssertEqual(forever.route(pill("chat", "hi", ttl: 60)), [pill("chat", "hi", ttl: nil)])
    }

    func testEscalateAddsAStripThatEndsByItselfAndClearGoesWithTheSource() {
        let e = Engine(RuleSet(rules: [Rule(id: "1", source: "ci", contains: "failed", action: .escalate, effect: .critical, seconds: 3)]))
        let s = Store()
        e.route(pill("ci", "build failed")).forEach { s.apply($0, now: t0) }
        XCTAssertEqual(e.effect(s.effects, now: t0), .critical)
        s.expire(now: t0.addingTimeInterval(3.1))
        XCTAssertEqual(e.effect(s.effects, now: t0), .idle)
        XCTAssertEqual(s.snapshot().pills.count, 1)
        e.route(pill("ci", "tests failed")).forEach { s.apply($0, now: t0) }
        e.route(.clear(source: "ci")).forEach { s.apply($0, now: t0) }
        XCTAssertEqual(e.effect(s.effects, now: t0), .idle)
        XCTAssertEqual(s.snapshot().pills.count, 0)
        let plain = Engine(RuleSet(rules: [Rule(id: "1", source: "ci", action: .escalate)]))
        XCTAssertEqual(plain.route(pill("ci", "x")).last, .strip(source: "ci/escalated", effect: .needs, ttl: 10))
    }

    func testQuietKeepsPillsAndDropsThatSourcesStrip() {
        let e = Engine(RuleSet(rules: [Rule(id: "1", source: "agents", action: .quiet)]))
        XCTAssertEqual(shown(e, [pill("agents", "docs", .working)]).count, 1)
        XCTAssertEqual(e.effect([(source: "agents", effect: .working), (source: "ci", effect: .done)], now: t0), .done)
        let muted = Engine(RuleSet(rules: [Rule(id: "1", source: "agents", kind: .working, action: .mute)]))
        XCTAssertEqual(muted.effect([(source: "agents", effect: .working)], now: t0), .idle)
        XCTAssertEqual(muted.effect([(source: "agents", effect: .critical)], now: t0), .critical)
        let texty = Engine(RuleSet(rules: [Rule(id: "1", source: "agents", contains: "docs", action: .mute)]))
        XCTAssertEqual(texty.effect([(source: "agents", effect: .working)], now: t0), .working)
    }

    func testSourceSwitchHidesPillsStripsAndEscalationsAndZoneMovesPills() {
        var set = RuleSet(sources: ["chat": SourcePrefs(enabled: false), "stats": SourcePrefs(zone: .right)],
                          rules: [Rule(id: "1", source: "chat", action: .escalate, effect: .critical)])
        let off = Engine(set)
        XCTAssertEqual(shown(off, [pill("chat", "hi"), pill("stats", "6,240 steps", .info, .left)]).map(\.zone), [.right])
        XCTAssertEqual(off.route(pill("chat", "hi")).count, 1)
        XCTAssertEqual(off.effect([(source: "chat", effect: .critical), (source: "chat/escalated", effect: .critical)], now: t0), .idle)
        set.sources["chat"] = SourcePrefs()
        XCTAssertEqual(shown(Engine(set), [pill("chat", "hi")]).count, 1)
    }

    func testQuietHoursOnlyLetCriticalThroughAndWrapPastMidnight() {
        let q = QuietHours(enabled: true, start: "22:00", end: "07:00")
        let cal = utc()
        XCTAssertTrue(q.active(at: at(23, 0), calendar: cal))
        XCTAssertTrue(q.active(at: at(6, 59), calendar: cal))
        XCTAssertFalse(q.active(at: at(7, 0), calendar: cal))
        XCTAssertFalse(q.active(at: at(12, 0), calendar: cal))
        XCTAssertTrue(QuietHours(enabled: true, start: "09:00", end: "17:00").active(at: at(12, 0), calendar: cal))
        XCTAssertFalse(QuietHours(enabled: true, start: "09:00", end: "17:00").active(at: at(17, 0), calendar: cal))
        XCTAssertFalse(QuietHours(enabled: false, start: "22:00", end: "07:00").active(at: at(23, 0), calendar: cal))
        XCTAssertFalse(QuietHours(enabled: true, start: "08:00", end: "08:00").active(at: at(8, 0), calendar: cal))
        let e = Engine(RuleSet(quietHours: q))
        XCTAssertEqual(e.effect([(source: "a", effect: .needs)], now: at(23, 0), calendar: cal), .idle)
        XCTAssertEqual(e.effect([(source: "a", effect: .needs), (source: "b", effect: .critical)], now: at(23, 0), calendar: cal), .critical)
        XCTAssertEqual(e.effect([(source: "a", effect: .needs)], now: at(12, 0), calendar: cal), .needs)
        XCTAssertEqual(shown(e, [pill("a", "still here", .needs)]).count, 1)
    }

    func testReservedSourceBypassesRulesAndSwitches() {
        let e = Engine(RuleSet(sources: ["glowline": SourcePrefs(enabled: false, zone: .left)], rules: [Rule(id: "1", source: "*", action: .mute)]))
        let p = shown(e, [pill("glowline", "RULES FILE ERROR", .info, .right), pill("glowline.test", "sample")])
        XCTAssertEqual(p.map(\.zone), [.right, .center])
    }

    func testFileRoundTripsAndFillsDefaults() throws {
        let set = RuleSet(sources: ["chat": SourcePrefs(enabled: false, zone: .left)],
                          rules: [Rule(id: "1", name: "Loud failures", source: "ci", contains: "failed", action: .escalate, effect: .critical, seconds: 8)],
                          quietHours: QuietHours(enabled: true, start: "21:30", end: "06:15"))
        XCTAssertEqual(try RuleSet.parse(set.json()), set)
        let loose = try RuleSet.parse(Data(#"{"rules":[{"source":"ci","action":"mute"},{}]}"#.utf8))
        XCTAssertEqual(loose.rules.count, 2)
        XCTAssertEqual(loose.rules[0].action, .mute)
        XCTAssertEqual(loose.rules[1].source, "*")
        XCTAssertEqual(loose.rules[1].action, .show)
        XCTAssertTrue(loose.rules[1].enabled)
        XCTAssertFalse(loose.rules[0].id.isEmpty)
        XCTAssertEqual(loose.quietHours, QuietHours())
        XCTAssertEqual(try RuleSet.parse(Data("{}".utf8)), RuleSet())
    }

    func testBadFilesNameTheProblem() {
        func problems(_ json: String) -> String {
            do {
                _ = try RuleSet.parse(Data(json.utf8))
                return ""
            } catch {
                return "\(error)"
            }
        }
        XCTAssertEqual(problems("not json"), "the file is not valid JSON")
        XCTAssertEqual(problems(#"{"rules":[{"action":"fly"}]}"#), "rules[0].action: expected one of: show, mute, restyle, escalate, quiet")
        XCTAssertEqual(problems(#"{"rules":[{},{"setZone":"up"}]}"#), "rules[1].setZone: expected one of: left, center, right")
        XCTAssertEqual(problems(#"{"rules":[{"enabled":"yes"}]}"#), "rules[0].enabled: has the wrong type")
        XCTAssertEqual(problems(#"{"rules":[{"regex":"("}]}"#), "rules[0].regex: \"(\" is not a valid regular expression")
        XCTAssertEqual(problems(#"{"quietHours":{"start":"25:00"}}"#), "quietHours.start: \"25:00\" is not a time like 22:00")
        XCTAssertEqual(problems(#"{"rules":[{"id":"a"},{"id":"a"}]}"#), "rules: two rules share the same id")
        XCTAssertEqual(problems(#"{"version":2}"#), "version: 2 is not supported, expected 1")
    }

    func testDescribeSaysWhatARuleDoesToASample() {
        let r = Rule(id: "1", source: "ci", action: .escalate, setKind: .critical, setZone: .left, effect: .critical, seconds: 5)
        let e = Engine(RuleSet(rules: [r]))
        XCTAssertEqual(e.describe(r, sample: pill("ci", "x")), "Shown as critical in the left zone, plus the critical strip for 5 s")
        XCTAssertEqual(e.describe(r, sample: pill("other", "x")), "The sample does not match this rule")
        let m = Rule(id: "2", source: "*", action: .mute)
        XCTAssertEqual(Engine(RuleSet(rules: [m])).describe(m, sample: pill("a", "x")), "Muted: nothing is shown")
        XCTAssertEqual(r.summary, "ci -> escalate kind critical, zone left + critical strip 5 s")
    }

    func testSourceLogRemembersLastMessageAndSkipsInternalSources() {
        var log = SourceLog(names: ["old"])
        log.note(pill("chat", "hello"), now: t0)
        log.note(.strip(source: "chat", effect: .needs, ttl: nil), now: t0)
        log.note(.clear(source: "ci"), now: t0)
        log.note(pill("glowline", "RULES FILE ERROR"), now: t0)
        log.note(.strip(source: "chat/escalated", effect: .needs, ttl: 3), now: t0)
        XCTAssertEqual(log.names, ["chat", "ci", "old"])
        XCTAssertEqual(log.entries["chat"], SourceLog.Entry(last: "strip: needs", at: t0, count: 2))
        XCTAssertEqual(log.entries["ci"]?.count, 0)
    }

    func testCalendarPillCountsDownTurnsUrgentAndLeaves() {
        let cal = utc()
        let start = at(10, 0)
        let ev = [CalendarEvent(title: "Standup", start: start, allDay: false),
                  CalendarEvent(title: "Holiday", start: at(0, 0), allDay: true),
                  CalendarEvent(title: "Review", start: at(15, 30), allDay: false)]
        func next(_ h: Int, _ m: Int) -> String {
            CalendarPill.next(ev, now: at(h, m), calendar: cal).map { "\($0.text)|\($0.kind.rawValue)" } ?? "none"
        }
        XCTAssertEqual(next(7, 55), "Standup IN 2 H 5 MIN|info")
        XCTAssertEqual(next(8, 0), "Standup IN 2 H|info")
        XCTAssertEqual(next(9, 48), "Standup IN 12 MIN|info")
        XCTAssertEqual(next(9, 55), "Standup IN 5 MIN|needs")
        XCTAssertEqual(next(10, 0), "Standup NOW|needs")
        XCTAssertEqual(next(10, 4), "Standup NOW|needs")
        XCTAssertEqual(next(10, 5), "Review IN 5 H 25 MIN|info")
        XCTAssertEqual(next(15, 34), "Review NOW|needs")
        XCTAssertEqual(next(15, 35), "none")
        XCTAssertNil(CalendarPill.next([CalendarEvent(title: "Tomorrow", start: at(10, 0).addingTimeInterval(86400), allDay: false)], now: at(9, 0), calendar: cal))
        let long = CalendarPill.next([CalendarEvent(title: String(repeating: "a", count: 60), start: start, allDay: false)], now: at(9, 0), calendar: cal)
        XCTAssertEqual(long?.text.count, CalendarPill.maxTitle + " IN 1 H".count)
        let only = CalendarPill.next([CalendarEvent(title: "Standup", start: start, allDay: false)], now: at(10, 3), calendar: cal)
        XCTAssertEqual(only?.text, "Standup NOW")
    }
}
