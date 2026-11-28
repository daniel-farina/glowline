import XCTest
@testable import GlowlineCore

final class RulesMergeTests: XCTestCase {
    func base() -> RuleSet {
        RuleSet(sources: ["a": SourcePrefs(enabled: true, zone: .left)],
                rules: [Rule(id: "r1", name: "one"), Rule(id: "r2", name: "two"), Rule(id: "r3", name: "three")],
                pills: [PillPrefs(source: "health", id: "steps"), PillPrefs(source: "health", id: "water")],
                goals: ["steps": 8000], seeded: ["goals"])
    }

    func testNothingMineKeepsTheDiskVersion() {
        var disk = base()
        disk.goals["steps"] = 9000
        XCTAssertEqual(RuleSet.merged(base: base(), mine: base(), disk: disk), disk)
    }

    func testUntouchedDiskTakesMine() {
        var mine = base()
        mine.goals["water"] = 2500
        XCTAssertEqual(RuleSet.merged(base: base(), mine: mine, disk: base()), mine)
    }

    func testAnAppEditDoesNotUndoACommandLineEdit() {
        var disk = base()
        disk.pills[1].enabled = false
        disk.rules.append(Rule(id: "pack", name: "from a file", owner: "tool"))
        var mine = base()
        mine.goals["steps"] = 10000
        mine.pills[0].zone = .right
        let out = RuleSet.merged(base: base(), mine: mine, disk: disk)
        XCTAssertEqual(out.goals["steps"], 10000)
        XCTAssertEqual(out.pills[0].zone, .right)
        XCTAssertEqual(out.pills[1].enabled, false)
        XCTAssertEqual(out.rules.map(\.id), ["r1", "r2", "r3", "pack"])
    }

    func testBothSidesAddAndRemove() {
        var disk = base()
        disk.rules.removeAll { $0.id == "r1" }
        disk.sources["b"] = SourcePrefs(enabled: false)
        var mine = base()
        mine.rules.removeAll { $0.id == "r3" }
        mine.rules.append(Rule(id: "new", name: "mine"))
        mine.sources["a"] = nil
        let out = RuleSet.merged(base: base(), mine: mine, disk: disk)
        XCTAssertEqual(out.rules.map(\.id), ["r2", "new"])
        XCTAssertNil(out.sources["a"])
        XCTAssertEqual(out.sources["b"]?.enabled, false)
    }

    func testMyChangeWinsOnTheSameItem() {
        var disk = base()
        disk.rules[0].name = "disk"
        disk.goals["steps"] = 5000
        var mine = base()
        mine.rules[0].name = "mine"
        mine.goals["steps"] = 12000
        let out = RuleSet.merged(base: base(), mine: mine, disk: disk)
        XCTAssertEqual(out.rules[0].name, "mine")
        XCTAssertEqual(out.goals["steps"], 12000)
    }

    func testMyReorderIsKeptAroundNewDiskItems() {
        var disk = base()
        disk.rules.insert(Rule(id: "pack", name: "added"), at: 1)
        var mine = base()
        mine.rules = [mine.rules[2], mine.rules[0], mine.rules[1]]
        let out = RuleSet.merged(base: base(), mine: mine, disk: disk)
        XCTAssertEqual(out.rules.map(\.id), ["r3", "pack", "r1", "r2"])
    }

    func testQuietHoursAndSeedsMerge() {
        var disk = base()
        disk.seeded.append("x")
        var mine = base()
        mine.quietHours.enabled = true
        mine.seeded.append("y")
        let out = RuleSet.merged(base: base(), mine: mine, disk: disk)
        XCTAssertTrue(out.quietHours.enabled)
        XCTAssertEqual(out.seeded, ["goals", "x", "y"])
    }
}
