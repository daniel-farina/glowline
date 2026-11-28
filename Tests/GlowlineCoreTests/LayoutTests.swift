import XCTest
@testable import GlowlineCore

final class LayoutTests: XCTestCase {
    func pill(_ key: String, _ zone: Zone, _ full: Double = 120, urgent: Bool = false, priority: Int = 0) -> LayoutPill {
        LayoutPill(key: key, zone: zone, urgent: urgent, priority: priority, full: full, compact: full * 0.6, icon: 30)
    }

    func health(_ n: Int = 4) -> [LayoutPill] {
        (0..<n).map { pill("h\($0)", .left, 110) }
    }

    func agents(_ n: Int = 3) -> [LayoutPill] {
        (0..<n).map { pill("a\($0)", .center, 130, priority: 2) }
    }

    func assertClear(_ r: LayoutResult, _ input: LayoutInput, margin: Double = 10, file: StaticString = #filePath, line: UInt = #line) {
        var blocked = input.barHidden ? [] : input.occupied
        if let n = input.notch { blocked.append(n) }
        let spans = r.placements.filter { $0.row == 0 }.map(\.span) + r.more.filter { $0.row == 0 }.map(\.span)
        for s in spans {
            XCTAssertGreaterThanOrEqual(s.min, 0, file: file, line: line)
            XCTAssertLessThanOrEqual(s.max, input.width + 0.001, file: file, line: line)
            for b in blocked {
                XCTAssertFalse(s.overlaps(Span(b.min - margin + 0.001, b.max + margin - 0.001)), "\(s) overlaps \(b)", file: file, line: line)
            }
        }
        let sorted = spans.sorted { $0.min < $1.min }
        for (a, b) in zip(sorted, sorted.dropFirst()) {
            XCTAssertLessThanOrEqual(a.max, b.min + 0.001, "pills overlap each other", file: file, line: line)
        }
    }

    func assertAccounted(_ r: LayoutResult, _ input: LayoutInput, file: StaticString = #filePath, line: UInt = #line) {
        let placed = Set(r.placements.map(\.key))
        let hidden = Set(r.hidden)
        XCTAssertTrue(placed.isDisjoint(with: hidden), file: file, line: line)
        XCTAssertEqual(placed.union(hidden), Set(input.pills.map(\.key)), file: file, line: line)
    }

    func testFreeSpaceLeavesMarginsAroundBlockedSpans() {
        let gaps = LayoutEngine.free(width: 3008, blocked: [Span(0, 648), Span(2222, 3008)], margin: 10)
        XCTAssertEqual(gaps, [Span(658, 2212)])
        XCTAssertEqual(LayoutEngine.free(width: 1000, blocked: [], margin: 10), [Span(10, 990)])
        XCTAssertEqual(LayoutEngine.free(width: 1000, blocked: [Span(0, 600), Span(590, 1000)], margin: 10), [])
        XCTAssertEqual(LayoutEngine.free(width: 1000, blocked: [Span(0, 480), Span(500, 1000)], margin: 10), [])
    }

    func testLargeDisplayKeepsFullPillsInTheirZones() {
        let input = LayoutInput(width: 3008, occupied: [Span(0, 420), Span(2222, 3008)], pills: health() + agents() + [pill("cal", .right, 160)])
        let r = LayoutEngine.layout(input)
        assertClear(r, input)
        assertAccounted(r, input)
        XCTAssertTrue(r.hidden.isEmpty)
        XCTAssertTrue(r.more.isEmpty)
        XCTAssertTrue(r.placements.allSatisfy { $0.form == .full })
        XCTAssertEqual(r.placement("h0")?.x, 430)
        XCTAssertEqual(r.placement("cal").map { $0.x + $0.width }, 2212)
        let mid = r.placements.filter { $0.key.hasPrefix("a") }
        XCTAssertEqual((mid.first!.x + mid.last!.x + mid.last!.width) / 2, 1504, accuracy: 0.5)
    }

    func testLongBrowserMenusPushTheLeftGroupPastThem() {
        let short = LayoutInput(width: 3008, occupied: [Span(0, 380), Span(2222, 3008)], pills: health())
        let long = LayoutInput(width: 3008, occupied: [Span(0, 760), Span(2222, 3008)], pills: health())
        let a = LayoutEngine.layout(short)
        let b = LayoutEngine.layout(long)
        XCTAssertEqual(a.placement("h0")?.x, 390)
        XCTAssertEqual(b.placement("h0")?.x, 770)
        assertClear(b, long)
        XCTAssertTrue(b.hidden.isEmpty)
    }

    func testCenterGroupSlidesAsideWhenTheLeftGroupReachesTheMiddle() {
        let input = LayoutInput(width: 1920, occupied: [Span(0, 700), Span(1500, 1920)], pills: health(2) + agents(2))
        let r = LayoutEngine.layout(input)
        assertClear(r, input)
        assertAccounted(r, input)
        let leftEnd = r.placement("h1").map { $0.x + $0.width }!
        XCTAssertGreaterThanOrEqual(r.placement("a0")!.x, leftEnd)
    }

    func testDegradesStepByStep() {
        let pills = health(4)
        func run(_ gapWidth: Double) -> LayoutResult {
            LayoutEngine.layout(LayoutInput(width: 3008, occupied: [Span(0, 400), Span(420 + gapWidth, 3008)], pills: pills))
        }
        let roomy = run(600)
        XCTAssertTrue(roomy.placements.allSatisfy { $0.form == .full })
        XCTAssertEqual(roomy.placements[1].x - roomy.placements[0].x, 120)
        let tight = run(460)
        XCTAssertTrue(tight.placements.allSatisfy { $0.form == .full })
        XCTAssertEqual(tight.placements[1].x - tight.placements[0].x, 114)
        let compact = run(300)
        XCTAssertEqual(compact.placements.count, 4)
        XCTAssertTrue(compact.placements.allSatisfy { $0.form == .compact })
        let icons = run(160)
        XCTAssertEqual(icons.placements.count, 4)
        XCTAssertTrue(icons.placements.allSatisfy { $0.form == .icon })
        let folded = run(120)
        XCTAssertEqual(folded.placements.count, 2)
        XCTAssertEqual(folded.more.first?.count, 2)
        XCTAssertEqual(Set(folded.hidden), ["h2", "h3"])
        let none = run(40)
        XCTAssertTrue(none.placements.isEmpty)
        XCTAssertEqual(none.hidden.count, 4)
        XCTAssertTrue(none.more.isEmpty)
    }

    func testUrgentPillsSurviveAndStayReadable() {
        var pills = health(3)
        pills.append(pill("blocked", .center, 200, urgent: true, priority: 4))
        pills.append(pill("needs", .center, 200, urgent: true, priority: 3))
        let input = LayoutInput(width: 1440, occupied: [Span(0, 600), Span(940, 1440)], pills: pills)
        let r = LayoutEngine.layout(input)
        assertClear(r, input)
        assertAccounted(r, input)
        XCTAssertNotNil(r.placement("blocked"))
        XCTAssertNotNil(r.placement("needs"))
        XCTAssertNotEqual(r.placement("blocked")?.form, .icon)
        XCTAssertTrue(r.hidden.allSatisfy { $0.hasPrefix("h") })
    }

    func testLowerPriorityGoesFirstThenLaterInOrder() {
        let pills = [pill("keep", .left, 100, priority: 2), pill("drop1", .left, 100, priority: 0), pill("drop2", .left, 100, priority: 0), pill("keep2", .left, 100, priority: 1)]
        var s = LayoutSettings()
        s.compact = .never
        let r = LayoutEngine.layout(LayoutInput(width: 2000, occupied: [Span(0, 400), Span(710, 2000)], pills: pills), s)
        XCTAssertEqual(Set(r.hidden), ["drop1", "drop2"])
        XCTAssertEqual(r.placements.map(\.key), ["keep", "keep2"])
        XCTAssertEqual(r.more.first?.count, 2)
        let one = LayoutEngine.layout(LayoutInput(width: 2000, occupied: [Span(0, 400), Span(780, 2000)], pills: pills), s)
        XCTAssertEqual(one.hidden, ["drop2", "drop1"].filter { one.hidden.contains($0) })
        XCTAssertTrue(one.hidden.contains("drop2"))
    }

    func testNotchLaptopStartsCompactAndAvoidsTheNotch() {
        for width in [1440.0, 1512.0, 1728.0] {
            let notch = Span(width / 2 - 92, width / 2 + 92)
            let input = LayoutInput(width: width, occupied: [Span(0, 420), Span(width - 380, width)], notch: notch, pills: health(3) + agents(2) + [pill("cal", .right, 150)])
            XCTAssertTrue(LayoutEngine.startsCompact(input, LayoutSettings()))
            let r = LayoutEngine.layout(input)
            assertClear(r, input)
            assertAccounted(r, input)
            XCTAssertTrue(r.placements.allSatisfy { $0.form != .full }, "\(width)")
            for p in r.placements where p.key.hasPrefix("h") { XCTAssertLessThan(p.x + p.width, notch.min) }
            for p in r.placements where p.key.hasPrefix("a") || p.key == "cal" { XCTAssertGreaterThan(p.x, notch.max) }
        }
    }

    func testNotchWithBrowserMenusLeavesNothingOnTheLeft() {
        let width = 1512.0
        let notch = Span(664, 848)
        let input = LayoutInput(width: width, occupied: [Span(0, 650), Span(1150, width)], notch: notch, pills: health(3) + agents(2))
        let r = LayoutEngine.layout(input)
        assertClear(r, input)
        assertAccounted(r, input)
        XCTAssertTrue(r.placements.allSatisfy { $0.x > notch.max })
        XCTAssertFalse(r.placements.isEmpty)
    }

    func testNarrowScreenWithoutNotchIsCompactButNeverModeKeepsFull() {
        let input = LayoutInput(width: 1440, occupied: [Span(0, 400), Span(1100, 1440)], pills: health(3))
        XCTAssertTrue(LayoutEngine.layout(input).placements.allSatisfy { $0.form == .compact })
        var s = LayoutSettings()
        s.compact = .never
        let r = LayoutEngine.layout(input, s)
        XCTAssertTrue(r.placements.allSatisfy { $0.form == .full })
        assertClear(r, input)
        s.compact = .always
        let wide = LayoutInput(width: 3008, occupied: [Span(0, 400), Span(2200, 3008)], pills: health(3))
        XCTAssertTrue(LayoutEngine.layout(wide, s).placements.allSatisfy { $0.form == .compact })
    }

    func testManyStatusItemsSqueezeTheRightGroup() {
        let input = LayoutInput(width: 1728, occupied: [Span(0, 500), Span(700, 1728)], pills: [pill("cal", .right, 170), pill("w", .right, 120), pill("b", .right, 90)])
        let r = LayoutEngine.layout(input)
        assertClear(r, input)
        assertAccounted(r, input)
        XCTAssertLessThanOrEqual(r.placements.map { $0.x + $0.width }.max() ?? 0, 690)
    }

    func testHiddenBarModes() {
        let pills = health(2) + [pill("needs", .center, 180, urgent: true, priority: 3)]
        let input = LayoutInput(width: 3008, occupied: [Span(0, 900), Span(2000, 3008)], barHidden: true, pills: pills)
        var s = LayoutSettings()
        let urgent = LayoutEngine.layout(input, s)
        XCTAssertEqual(urgent.placements.map(\.key), ["needs"])
        XCTAssertEqual(urgent.placement("needs")!.x + 90, 1504, accuracy: 0.5)
        XCTAssertEqual(Set(urgent.hidden), ["h0", "h1"])
        s.hiddenBar = .stripOnly
        let strip = LayoutEngine.layout(input, s)
        XCTAssertTrue(strip.placements.isEmpty)
        XCTAssertEqual(strip.hidden.count, 3)
        s.hiddenBar = .all
        let all = LayoutEngine.layout(input, s)
        XCTAssertEqual(all.placements.count, 3)
        XCTAssertEqual(all.placement("h0")?.x, 10)
        s.dropBelow = true
        XCTAssertTrue(LayoutEngine.layout(input, s).placements.allSatisfy { $0.row == 0 })
    }

    func testDropBelowHangsWhatDoesNotFitRightAligned() {
        var s = LayoutSettings()
        s.dropBelow = true
        let input = LayoutInput(width: 1440, occupied: [Span(0, 700), Span(760, 1440)], pills: health(3))
        let r = LayoutEngine.layout(input, s)
        XCTAssertEqual(r.placements.count, 3)
        XCTAssertTrue(r.placements.allSatisfy { $0.row == 1 && $0.form == .full })
        XCTAssertEqual(r.placements.last.map { $0.x + $0.width }, 1430)
        XCTAssertTrue(r.hidden.isEmpty)
        XCTAssertTrue(r.more.isEmpty)
        s.dropBelow = false
        let off = LayoutEngine.layout(input, s)
        XCTAssertTrue(off.placements.isEmpty)
        XCTAssertEqual(off.hidden.count, 3)
    }

    func testDropBelowKeepsWhatFitsInTheBar() {
        var s = LayoutSettings()
        s.dropBelow = true
        s.compact = .never
        let input = LayoutInput(width: 2000, occupied: [Span(0, 400), Span(710, 2000)], pills: health(4))
        let r = LayoutEngine.layout(input, s)
        XCTAssertEqual(r.placements.filter { $0.row == 0 }.count, 2)
        XCTAssertEqual(r.placements.filter { $0.row == 1 }.count, 2)
        XCTAssertTrue(r.more.isEmpty)
        assertClear(r, input)
    }

    func testPlacingPreferenceMovesAGroup() {
        var s = LayoutSettings()
        s.left = .beforeStatus
        let input = LayoutInput(width: 3008, occupied: [Span(0, 400), Span(2200, 3008)], pills: health(2))
        let r = LayoutEngine.layout(input, s)
        XCTAssertEqual(r.placements.last.map { $0.x + $0.width }, 2190)
        s.left = .centered
        let c = LayoutEngine.layout(input, s)
        XCTAssertEqual((c.placements.first!.x + c.placements.last!.x + c.placements.last!.width) / 2, 1504, accuracy: 0.5)
    }

    func testNoPillsAndNoSpace() {
        XCTAssertEqual(LayoutEngine.layout(LayoutInput(width: 1440, pills: [])), LayoutResult())
        let jammed = LayoutInput(width: 1440, occupied: [Span(0, 800), Span(790, 1440)], pills: health(2))
        let r = LayoutEngine.layout(jammed)
        XCTAssertTrue(r.placements.isEmpty)
        XCTAssertEqual(r.hidden, ["h0", "h1"])
    }

    func testSettingsDecodeWithMissingAndBadFields() throws {
        let s = try JSONDecoder().decode(LayoutSettings.self, from: Data(#"{"compact":"always","margin":500,"gap":0,"left":"sideways"}"#.utf8))
        XCTAssertEqual(s.compact, .always)
        XCTAssertEqual(s.margin, 60)
        XCTAssertEqual(s.gap, 2)
        XCTAssertEqual(s.left, .auto)
        XCTAssertEqual(s.hiddenBar, .urgent)
        XCTAssertFalse(s.useAccessibility)
        let round = try JSONDecoder().decode(LayoutSettings.self, from: JSONEncoder().encode(LayoutSettings(dropBelow: true, center: .beforeStatus)))
        XCTAssertEqual(round, LayoutSettings(dropBelow: true, center: .beforeStatus))
    }

    func testCompactText() {
        XCTAssertEqual(PillText.compact("8,723 STEPS"), "8,723 STEPS")
        XCTAssertEqual(PillText.compact("8,723 STEPS", keepWord: false), "8,723")
        XCTAssertEqual(PillText.compact("9 STAND HR"), "9 STAND")
        XCTAssertEqual(PillText.compact("9 STAND HR", keepWord: false), "9")
        XCTAssertEqual(PillText.compact("3.5 MI", keepWord: false), "3.5 MI")
        XCTAssertEqual(PillText.compact("3.5 MI"), "3.5 MI")
        XCTAssertEqual(PillText.compact("STANDUP IN 12 MIN"), "12 MIN")
        XCTAssertEqual(PillText.compact("FOCUS 18:42"), "18:42")
        XCTAssertEqual(PillText.compact("82%"), "82%")
        XCTAssertEqual(PillText.compact("recipe-api needs approval"), "recipe-api")
        XCTAssertEqual(PillText.compact("weather-station: build broken"), "weather-sta\u{2026}")
        XCTAssertEqual(PillText.compact("docs: blocked"), "docs")
        XCTAssertEqual(PillText.compact(""), "")
        XCTAssertEqual(PillText.text("8,723 STEPS", .icon), "")
        XCTAssertEqual(PillText.text("8,723 STEPS", .full), "8,723 STEPS")
    }

    func testPillFormsKeepIdentity() {
        let store = Store()
        store.apply(.pill(source: "health", id: "steps", kind: .info, text: "8,723 STEPS", zone: .left, ttl: nil, open: nil), now: Date())
        let p = store.snapshot().pills[0]
        XCTAssertEqual(p.shown(as: .full), p)
        XCTAssertEqual(p.shown(as: .compact).text, "8,723 STEPS")
        XCTAssertEqual(p.shown(as: .compact).key, p.key)
        XCTAssertEqual(Pill.more(3, zone: .left, urgent: false).text, "+3")
        XCTAssertEqual(Pill.more(1, zone: .center, urgent: true).kind, .needs)
        XCTAssertTrue(Kind.blocked.urgent)
        XCTAssertFalse(Kind.working.urgent)
        XCTAssertGreaterThan(Kind.working.layoutPriority, Kind.info.layoutPriority)
    }

    func testCompactKeepsTheIconNextToTheValue() {
        let store = Store()
        store.apply(.data(DataPill(source: "health", id: "steps", zone: .left, metric: "steps", value: 8412, label: "steps", icon: "S")), now: Date())
        store.apply(.data(DataPill(source: "health", id: "stand", text: "9 STAND HR", zone: .left, metric: "stand", value: 9, icon: "H")), now: Date())
        var set = RuleSet()
        set.rules = [Rule(id: "goal", name: "", source: "health", metric: "steps", atLeast: 8000, action: .restyle, setMark: "OK")]
        let shown = Engine(set).present(store.snapshot().pills)
        let steps = shown[0], stand = shown[1]
        XCTAssertEqual(steps.text, "S " + Metric.number(8412) + " STEPS OK")
        XCTAssertEqual(steps.shown(as: .compact).text, "S " + Metric.number(8412) + " OK")
        XCTAssertEqual(steps.shown(as: .icon).text, "S")
        XCTAssertEqual(stand.shown(as: .compact).text, "H 9")
        XCTAssertEqual(steps.shown(as: .compact).icon, "S")
        XCTAssertEqual(steps.shown(as: .compact).open, steps.open)
    }

    func testWideDisplayWithTwoFullSideGroupsKeepsEveryLabel() {
        let left = (0..<8).map { pill("l\($0)", .left, 120) }
        let right = (0..<7).map { pill("r\($0)", .right, 115) }
        let input = LayoutInput(width: 3008, occupied: [Span(0, 270), Span(2260, 3008)], pills: left + right)
        let r = LayoutEngine.layout(input)
        XCTAssertEqual(r.placements.count, 15)
        XCTAssertTrue(r.placements.allSatisfy { $0.form == .full })
        XCTAssertTrue(r.more.isEmpty)
        XCTAssertEqual(r.placement("l0")?.x, 280)
        XCTAssertEqual(r.placements.last.map { $0.x + $0.width }, 2250)
        assertClear(r, input)
        assertAccounted(r, input)
    }

    func testOnlyAsManyPillsLoseTheirLabelAsNeeded() {
        let left = (0..<8).map { pill("l\($0)", .left, 150) }
        let right = (0..<7).map { pill("r\($0)", .right, 150) }
        let input = LayoutInput(width: 3008, occupied: [Span(0, 560), Span(2260, 3008)], pills: left + right)
        let r = LayoutEngine.layout(input)
        XCTAssertEqual(r.placements.count, 15)
        let full = r.placements.filter { $0.form == .full }.count
        let compact = r.placements.filter { $0.form == .compact }.count
        XCTAssertEqual(full + compact, 15)
        XCTAssertGreaterThan(full, 0)
        XCTAssertGreaterThan(compact, 0)
        let needed = 15 * 150 + 4 * 13 + 8
        let room = 2250 - 570
        XCTAssertEqual(compact, Int((Double(needed - room) / 60).rounded(.up)))
        assertClear(r, input)
    }

    func testLowPriorityLosesItsLabelBeforeUrgentAndAgents() {
        let pills = [pill("info", .left, 150), pill("agent", .left, 150, priority: 2), pill("needs", .left, 150, urgent: true, priority: 3)]
        let input = LayoutInput(width: 3008, occupied: [Span(0, 400), Span(420 + 400, 3008)], pills: pills)
        let r = LayoutEngine.layout(input)
        XCTAssertEqual(r.placement("info")?.form, .compact)
        XCTAssertEqual(r.placement("agent")?.form, .full)
        XCTAssertEqual(r.placement("needs")?.form, .full)
    }

    func testAPinnedFormIsKept() {
        var a = pill("a", .left, 150)
        a.pinned = .icon
        var b = pill("b", .left, 150)
        b.pinned = .full
        let roomy = LayoutEngine.layout(LayoutInput(width: 3008, occupied: [Span(0, 270), Span(2260, 3008)], pills: [a, b, pill("c", .left, 150)]))
        XCTAssertEqual(roomy.placement("a")?.form, .icon)
        XCTAssertEqual(roomy.placement("a")?.width, 30)
        XCTAssertEqual(roomy.placement("c")?.form, .full)
        let tight = LayoutEngine.layout(LayoutInput(width: 3008, occupied: [Span(0, 400), Span(420 + 290, 3008)], pills: [a, b, pill("c", .left, 150)]))
        XCTAssertEqual(tight.placement("b")?.form, .full)
        XCTAssertEqual(tight.placement("c")?.form, .compact)
    }

    func testMenuEstimateMatchesMeasuredPadding() {
        let widths = [22.0, 25, 31, 46, 52]
        XCTAssertEqual(MenuEstimate.end(appNameWidth: 63, titleWidths: widths, known: true), 43 + 84 + 43 + 46 + 52 + 67 + 73)
        XCTAssertEqual(MenuEstimate.end(appNameWidth: 63, titleWidths: widths, known: false) - MenuEstimate.end(appNameWidth: 63, titleWidths: widths, known: true), 70)
        XCTAssertTrue(MenuEstimate.titles(bundleID: "com.google.Chrome").known)
        XCTAssertEqual(MenuEstimate.titles(bundleID: "com.google.Chrome").titles.count, 9)
        XCTAssertFalse(MenuEstimate.titles(bundleID: "org.example.unknown").known)
        XCTAssertFalse(MenuEstimate.titles(bundleID: nil).known)
    }

    func testRightZoneSafetyMarginClearsInaccurateEdgeProbe() {
        let width = 3008.0
        let realFirstStatusX = 2222.0
        let offBySevenEdgeX = realFirstStatusX + 7.0
        let estStatusWidth = MenuEstimate.statusWidth(edgeX: offBySevenEdgeX, screenWidth: width, exact: false)
        let exactStatusWidth = MenuEstimate.statusWidth(edgeX: realFirstStatusX, screenWidth: width, exact: true)
        XCTAssertGreaterThan(estStatusWidth, width - realFirstStatusX)
        XCTAssertGreaterThan(exactStatusWidth, width - realFirstStatusX)
        let input = LayoutInput(width: width, occupied: [Span(0, 420), Span(width - estStatusWidth, width)], pills: [pill("vpn", .right, 100)])
        let r = LayoutEngine.layout(input)
        let vpnEnd = r.placement("vpn").map { $0.x + $0.width } ?? width
        XCTAssertLessThanOrEqual(vpnEnd, realFirstStatusX - 10)
    }
}
