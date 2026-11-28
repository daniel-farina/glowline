import XCTest
@testable import GlowlineCore

final class CoreTests: XCTestCase {
    let t0 = Date(timeIntervalSince1970: 1_000_000)

    func testParsesEachOp() throws {
        XCTAssertEqual(try Command.parse(#"{"op":"strip","source":"a","effect":"critical"}"#), .strip(source: "a", effect: .critical, ttl: nil))
        XCTAssertEqual(try Command.parse(#"{"op":"pill","source":"a","id":"x","text":"hi"}"#),
                       .pill(source: "a", id: "x", kind: .info, text: "hi", zone: .center, ttl: nil, open: nil))
        XCTAssertEqual(try Command.parse(#"{"op":"pill","source":"a","id":"x","text":"hi","kind":"needs","zone":"left","ttl":2.5}"#),
                       .pill(source: "a", id: "x", kind: .needs, text: "hi", zone: .left, ttl: 2.5, open: nil))
        XCTAssertEqual(try Command.parse(#"{"op":"pill_rm","source":"a","id":"x"}"#), .unpill(source: "a", id: "x"))
        XCTAssertEqual(try Command.parse(#"{"op":"clear","source":"a"}"#), .clear(source: "a"))
        XCTAssertEqual(try Command.parse(#"{"op":"status"}"#), .status)
    }

    func testRejectsBadMessages() {
        for bad in ["", "[]", "nope", #"{"source":"a"}"#, #"{"op":"fly"}"#, #"{"op":"strip","source":"a"}"#,
                    #"{"op":"strip","source":"a","effect":"disco"}"#, #"{"op":"strip","effect":"done"}"#,
                    #"{"op":"pill","source":"a","id":"x"}"#, #"{"op":"pill","source":"a","id":"x","text":"t","zone":"up"}"#,
                    #"{"op":"pill","source":"a","id":"x","text":"t","ttl":-1}"#, #"{"op":"pill","source":"a","id":"x","text":"t","ttl":"soon"}"#] {
            XCTAssertThrowsError(try Command.parse(bad), bad)
        }
    }

    func testTtlZeroMeansUntilRemovedAndUnknownFieldsAreIgnored() throws {
        XCTAssertEqual(try Command.parse(#"{"op":"pill","source":"a","id":"x","text":"hi","ttl":0,"open":"https://example.com/x","later":[1,2]}"#),
                       .pill(source: "a", id: "x", kind: .info, text: "hi", zone: .center, ttl: nil, open: "https://example.com/x"))
        XCTAssertEqual(try Command.parse(#"{"op":"strip","source":"a","effect":"idle","extra":true}"#), .strip(source: "a", effect: .idle, ttl: nil))
    }

    func testStatusListsSourcesWithEffectPillsAndVersion() {
        let s = Store()
        s.apply(.strip(source: "a", effect: .working, ttl: nil), now: t0)
        s.apply(.pill(source: "a", id: "1", kind: .working, text: "one", zone: .center, ttl: nil, open: "https://example.com/1"), now: t0)
        s.apply(.pill(source: "b", id: "2", kind: .info, text: "two", zone: .left, ttl: nil, open: nil), now: t0)
        let o = s.status()
        XCTAssertEqual(o["version"] as? String, GlowlineCore.version)
        XCTAssertEqual(o["effect"] as? String, "working")
        let sources = o["sources"] as? [String: [String: Any]]
        XCTAssertEqual(sources?["a"]?["effect"] as? String, "working")
        XCTAssertEqual(sources?["b"]?["effect"] as? String, "idle")
        let pill = (sources?["a"]?["pills"] as? [[String: Any]])?.first
        XCTAssertEqual(pill?["open"] as? String, "https://example.com/1")
        XCTAssertEqual(pill?["id"] as? String, "1")
        XCTAssertNotNil(try? JSONSerialization.data(withJSONObject: o))
    }

    func testNamesTheValidValuesInErrors() {
        XCTAssertThrowsError(try Command.parse(#"{"op":"strip","source":"a","effect":"disco"}"#)) { e in
            XCTAssertTrue("\(e)".contains("critical"), "\(e)")
        }
    }

    func testLongTextIsCut() throws {
        let long = String(repeating: "x", count: 500)
        guard case let .pill(_, _, _, text, _, _, _) = try Command.parse(encode(["op": "pill", "source": "a", "id": "x", "text": long])) else {
            return XCTFail("not a pill")
        }
        XCTAssertEqual(text.count, Command.maxText)
    }

    func testLineRoundTrips() throws {
        let all: [Command] = [
            .strip(source: "a", effect: .rainbow, ttl: 3), .strip(source: "a", effect: .idle, ttl: nil),
            .pill(source: "a", id: "x", kind: .working, text: "say \"hi\" / ok", zone: .right, ttl: nil, open: "https://example.com/t/1"),
            .unpill(source: "a", id: "x"), .clear(source: "a"), .status,
        ]
        for c in all { XCTAssertEqual(try Command.parse(c.line), c) }
    }

    func testHighestPriorityAcrossSourcesWins() {
        let s = Store()
        XCTAssertEqual(s.effect, .idle)
        s.apply(.strip(source: "a", effect: .working, ttl: nil), now: t0)
        s.apply(.strip(source: "b", effect: .critical, ttl: nil), now: t0)
        s.apply(.strip(source: "c", effect: .needs, ttl: nil), now: t0)
        XCTAssertEqual(s.effect, .critical)
        s.apply(.strip(source: "b", effect: .idle, ttl: nil), now: t0)
        XCTAssertEqual(s.effect, .needs)
        s.apply(.clear(source: "c"), now: t0)
        XCTAssertEqual(s.effect, .working)
    }

    func testPriorityOrder() {
        let order: [Effect] = [.critical, .blocked, .needs, .working, .rainbow, .done, .wave, .idle]
        XCTAssertEqual(Effect.allCases.sorted { $0.priority > $1.priority }, order)
    }

    func testPillUpsertKeepsPlaceAndSourcesAreSeparate() {
        let s = Store()
        s.apply(.pill(source: "a", id: "1", kind: .working, text: "one", zone: .center, ttl: nil, open: nil), now: t0)
        s.apply(.pill(source: "b", id: "1", kind: .working, text: "other", zone: .center, ttl: nil, open: nil), now: t0)
        s.apply(.pill(source: "a", id: "1", kind: .needs, text: "one!", zone: .center, ttl: nil, open: nil), now: t0)
        XCTAssertEqual(s.snapshot().pills.map(\.text), ["one!", "other"])
        s.apply(.unpill(source: "a", id: "1"), now: t0)
        XCTAssertEqual(s.snapshot().pills.map(\.text), ["other"])
    }

    func testClearOnlyTouchesItsSource() {
        let s = Store()
        s.apply(.strip(source: "a", effect: .blocked, ttl: nil), now: t0)
        s.apply(.pill(source: "a", id: "1", kind: .blocked, text: "a", zone: .center, ttl: nil, open: nil), now: t0)
        s.apply(.pill(source: "b", id: "1", kind: .info, text: "b", zone: .left, ttl: nil, open: nil), now: t0)
        s.apply(.clear(source: "a"), now: t0)
        XCTAssertEqual(s.effect, .idle)
        XCTAssertEqual(s.snapshot().pills.map(\.text), ["b"])
    }

    func testTtlExpires() {
        let s = Store()
        s.apply(.strip(source: "a", effect: .working, ttl: 2), now: t0)
        s.apply(.pill(source: "a", id: "1", kind: .working, text: "a", zone: .center, ttl: 5, open: nil), now: t0)
        XCTAssertFalse(s.expire(now: t0.addingTimeInterval(1)))
        XCTAssertTrue(s.expire(now: t0.addingTimeInterval(2.1)))
        XCTAssertEqual(s.effect, .idle)
        XCTAssertEqual(s.snapshot().pills.count, 1)
        XCTAssertTrue(s.expire(now: t0.addingTimeInterval(5)))
        XCTAssertTrue(s.snapshot().pills.isEmpty)
    }

    func testDoneDismissesItself() {
        let s = Store()
        s.apply(.strip(source: "a", effect: .done, ttl: nil), now: t0)
        s.apply(.pill(source: "a", id: "1", kind: .done, text: "finished", zone: .center, ttl: nil, open: nil), now: t0)
        s.apply(.pill(source: "a", id: "2", kind: .working, text: "stays", zone: .center, ttl: nil, open: nil), now: t0)
        s.expire(now: t0.addingTimeInterval(Store.donePill + 0.1))
        XCTAssertEqual(s.effect, .idle)
        XCTAssertEqual(s.snapshot().pills.map(\.text), ["stays"])
    }

    func testEachDoneReplaysTheBurst() {
        let s = Store()
        s.apply(.strip(source: "a", effect: .done, ttl: nil), now: t0)
        let first = s.snapshot()
        s.apply(.strip(source: "a", effect: .done, ttl: nil), now: t0)
        XCTAssertNotEqual(first, s.snapshot())
        let w = Store()
        w.apply(.strip(source: "a", effect: .working, ttl: nil), now: t0)
        let again = w.snapshot()
        w.apply(.strip(source: "a", effect: .working, ttl: nil), now: t0)
        XCTAssertEqual(again, w.snapshot())
    }

    func testSittingAlertsAfterThresholdAndClearsAfterABreak() {
        var t = SittingTracker(threshold: 3600, breakLength: 300)
        XCTAssertNil(t.tick(idle: 2, now: t0))
        XCTAssertNil(t.tick(idle: 10, now: t0.addingTimeInterval(3000)))
        XCTAssertNil(t.tick(idle: 200, now: t0.addingTimeInterval(3500)))
        let sat = t.tick(idle: 1, now: t0.addingTimeInterval(3700))
        XCTAssertNotNil(sat)
        XCTAssertEqual(SittingTracker.label(sat ?? 0), "SITTING 61 MIN, MOVE")
        XCTAssertNil(t.tick(idle: 300, now: t0.addingTimeInterval(4100)))
        XCTAssertNil(t.tick(idle: 1, now: t0.addingTimeInterval(4200)))
        XCTAssertNil(t.tick(idle: 1, now: t0.addingTimeInterval(7700)))
        XCTAssertNotNil(t.tick(idle: 1, now: t0.addingTimeInterval(7900)))
    }

    func testSittingLabelForShortTestThresholds() {
        XCTAssertEqual(SittingTracker.label(20.4), "SITTING 20 SEC, MOVE")
    }

    func testDemoUsesOnlyItsOwnSource() {
        for c in Demo.steps.flatMap(\.commands) + Demo.end {
            XCTAssertTrue(c.line.contains("\"source\":\"demo\""), c.line)
        }
    }
}

final class HealthStatusTests: XCTestCase {
    func testOffWinsOverEverything() {
        XCTAssertEqual(HealthStatus.resolve(enabled: false, entitled: true, account: .available, outcome: .today), .off)
    }

    func testUnsignedBuildIsNamedBeforeAnyCloudState() {
        XCTAssertEqual(HealthStatus.resolve(enabled: true, entitled: false, account: .unknown, outcome: .pending), .unsigned)
        XCTAssertEqual(HealthStatus.resolve(enabled: true, entitled: false, account: .signedOut, outcome: .failed), .unsigned)
    }

    func testSignedOutBeatsLoadResults() {
        XCTAssertEqual(HealthStatus.resolve(enabled: true, entitled: true, account: .signedOut, outcome: .failed), .signedOut)
    }

    func testLoadResultsMapToStates() {
        let cases: [(HealthStatus.Outcome, HealthStatus)] = [(.pending, .checking), (.missing, .waiting), (.old, .stale), (.today, .live), (.failed, .error)]
        for (outcome, want) in cases {
            XCTAssertEqual(HealthStatus.resolve(enabled: true, entitled: true, account: .available, outcome: outcome), want)
            XCTAssertEqual(HealthStatus.resolve(enabled: true, entitled: true, account: .unknown, outcome: outcome), want)
        }
    }

    func testEveryStateHasItsOwnText() {
        let texts = HealthStatus.allCases.map(\.text)
        XCTAssertEqual(Set(texts).count, texts.count)
        XCTAssertFalse(texts.contains(""))
    }

    func testMovementRestartsTheSittingClock() {
        var t = SittingTracker(threshold: 60, breakLength: 30)
        let start = Date(timeIntervalSince1970: 1000)
        XCTAssertNil(t.tick(idle: 0, now: start))
        XCTAssertNotNil(t.tick(idle: 1, now: start.addingTimeInterval(90)))
        t.moved()
        XCTAssertNil(t.tick(idle: 1, now: start.addingTimeInterval(91)))
        XCTAssertNotNil(t.tick(idle: 1, now: start.addingTimeInterval(160)))
    }
}
