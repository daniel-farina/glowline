import XCTest
@testable import GlowlineCore

final class LooksTests: XCTestCase {
    func testRegistryIdsAreUniqueAndCoverTheDefaults() {
        let ids = StripStyles.all.map(\.id)
        XCTAssertEqual(Set(ids).count, ids.count)
        XCTAssertGreaterThanOrEqual(ids.count, 16)
        for e in Effect.allCases { XCTAssertTrue(StripStyles.known(Looks.standard(e).style), e.rawValue) }
        for k in Kind.allCases { XCTAssertTrue(PillStyles.known(Looks.standard(k).style), k.rawValue) }
        XCTAssertEqual(Set(PillStyles.all.map(\.id)).count, PillStyles.all.count)
    }

    func testEveryStyleButOffHasColors() {
        for s in StripStyles.all where s.id != StripStyles.none {
            XCTAssertFalse(s.colors.isEmpty, s.id)
            XCTAssertEqual(HexColor.clean(s.colors), s.colors, s.id)
        }
    }

    func testDefaultsKeepTodaysLook() {
        let l = Looks.standard
        XCTAssertEqual(l.strip(.working).style, "comets")
        XCTAssertEqual(l.strip(.needs).style, "chase")
        XCTAssertEqual(l.strip(.blocked).style, "breath")
        XCTAssertEqual(l.strip(.critical).style, "strobe")
        XCTAssertEqual(l.strip(.done).style, "burst")
        XCTAssertEqual(l.strip(.rainbow).style, "rainbow")
        XCTAssertEqual(l.strip(.wave).style, "wave")
        XCTAssertEqual(l.strip(.idle).style, "none")
        XCTAssertEqual(l.pill(.critical).attention, .alarm)
        XCTAssertEqual(l.pill(.working).attention, .shimmer)
        XCTAssertEqual(l.pill(.needs).attention, .pulse)
        XCTAssertEqual(l.pill(.info), PillLook())
    }

    func testRoundTrip() {
        var l = Looks.standard
        l.strips[.needs] = StripLook(style: "police", colors: ["#FF0000", "#0000FF"], enabled: false, speed: 2, intensity: 0.5, thickness: 2, glow: 0.3)
        l.pills[.done] = PillLook(style: "glass", attention: .flash, entrance: .pop)
        let back = Looks.parse(l.data)
        XCTAssertEqual(back.looks, l)
        XCTAssertTrue(back.problems.isEmpty)
    }

    func testBadValuesFallBackAndAreReported() {
        let text = ##"{"strips":{"working":{"style":"nope","speed":99,"colors":["#12","#0f0"]},"bogus":{},"needs":{"enabled":false}},"pills":{"info":{"style":"x","attention":"y","entrance":"z"}}}"##
        let r = Looks.parse(Data(text.utf8))
        XCTAssertEqual(r.looks.strip(.working).style, "comets")
        XCTAssertEqual(r.looks.strip(.working).speed, 3)
        XCTAssertEqual(r.looks.strip(.working).colors, ["#00FF00"])
        XCTAssertFalse(r.looks.strip(.needs).enabled)
        XCTAssertEqual(r.looks.strip(.needs).style, "chase")
        XCTAssertEqual(r.looks.pill(.info), PillLook())
        XCTAssertEqual(r.problems.count, 6)
        XCTAssertEqual(Looks.parse(Data("[]".utf8)).looks, Looks.standard)
        XCTAssertEqual(Looks.parse(Data("[]".utf8)).problems.count, 1)
    }

    func testChangingStyleDropsTheOldPalette() {
        let r = Looks.parse(Data(##"{"strips":{"working":{"style":"police"}}}"##.utf8))
        XCTAssertEqual(r.looks.strip(.working).colors, [])
        XCTAssertEqual(r.looks.strip(.working).palette, [Palette.red, Palette.blue])
    }

    func testSaveAndLoadInAFolder() throws {
        let dir = NSTemporaryDirectory() + "glowline-looks-" + UUID().uuidString
        let path = dir + "/" + Looks.fileName
        defer { try? FileManager.default.removeItem(atPath: dir) }
        XCTAssertEqual(Looks.load(path).looks, Looks.standard)
        var l = Looks.standard
        l.strips[.working] = StripLook(style: "aurora")
        XCTAssertTrue(l.save(path))
        XCTAssertEqual(Looks.load(path).looks.strip(.working).style, "aurora")
    }

    func testHexColors() {
        XCTAssertEqual(HexColor("#0f0")?.hex, "#00FF00")
        XCTAssertEqual(HexColor("FF2846")?.hex, "#FF2846")
        XCTAssertEqual(HexColor("#FF284680")?.hex, "#FF284680")
        XCTAssertNil(HexColor("#GGGGGG"))
        XCTAssertNil(HexColor("#12345"))
        XCTAssertEqual(HexColor.clean(["#fff", "nope", "#000000"]), ["#FFFFFF", "#000000"])
    }

    func testFlashingNeverExceedsTwoPerSecond() {
        for speed in [0.25, 1, 2, 3, 50] {
            XCTAssertGreaterThanOrEqual(StripTiming.flashPeriod(base: 0.5, speed: speed), 0.5)
        }
        XCTAssertEqual(StripTiming.flashPeriod(base: 0.5, speed: 0.5), 1.0)
        XCTAssertEqual(StripTiming.duration(3, speed: 100), 1.0)
    }

    func testStripRequestParsing() {
        let r = StripRequest.parse(##"{"op":"strip","source":"ci","effect":"working","style":"aurora","colors":["#0f0","nope"]}"##)
        XCTAssertEqual(r, StripRequest(source: "ci", effect: .working, style: "aurora", colors: ["#00FF00"]))
        XCTAssertNil(StripRequest.parse(##"{"op":"pill","source":"ci","effect":"working"}"##))
        XCTAssertNil(StripRequest.parse("junk"))
        let unknown = StripRequest.parse(##"{"op":"strip","source":"ci","effect":"needs","style":"nope"}"##)
        XCTAssertNil(unknown?.style)
        XCTAssertEqual(unknown?.asks, false)
    }

    func testRequestsOverrideTheMappingUntilCleared() {
        var q = StripRequests()
        let base = Looks.standard(Effect.working)
        q.note(##"{"op":"strip","source":"ci","effect":"working","style":"police"}"##)
        XCTAssertEqual(q.look(for: .working, base: base).style, "police")
        XCTAssertEqual(q.look(for: .working, base: base).palette, [Palette.red, Palette.blue])
        XCTAssertEqual(q.look(for: .needs, base: Looks.standard(Effect.needs)).style, "chase")
        q.note(##"{"op":"strip","source":"ci","effect":"working","colors":["#fff"]}"##)
        XCTAssertEqual(q.look(for: .working, base: base).style, "comets")
        XCTAssertEqual(q.look(for: .working, base: base).colors, ["#FFFFFF"])
        q.note(##"{"op":"strip","source":"ci","effect":"working","style":"nope"}"##)
        XCTAssertEqual(q.look(for: .working, base: base), base)
        q.note(##"{"op":"strip","source":"ci","effect":"working","style":"plasma"}"##)
        q.note(##"{"op":"clear","source":"ci"}"##)
        XCTAssertTrue(q.isEmpty)
        q.note(##"{"op":"strip","source":"ci","effect":"working","style":"plasma"}"##)
        q.note(##"{"op":"strip","source":"ci","effect":"idle"}"##)
        XCTAssertTrue(q.isEmpty)
    }
}
