import XCTest
@testable import GlowlineCore

final class ClicksTests: XCTestCase {
    func testOnlySafeLinksOpen() {
        XCTAssertNotNil(Actions.url("https://example.com/build/7"))
        XCTAssertNotNil(Actions.url("http://localhost:8080/"))
        XCTAssertNotNil(Actions.url("myapp://approve/1"))
        XCTAssertNotNil(Actions.url("x-apple.systempreferences:com.apple.preference.displays"))
        XCTAssertNil(Actions.url(nil))
        XCTAssertNil(Actions.url(""))
        XCTAssertNil(Actions.url("file:///etc/passwd"))
        XCTAssertNil(Actions.url("FILE:///etc/passwd"))
        XCTAssertNil(Actions.url("javascript:alert(1)"))
        XCTAssertNil(Actions.url("data:text/html,hi"))
        XCTAssertNil(Actions.url("ssh://host"))
        XCTAssertNil(Actions.url("x-man-page://ls"))
        XCTAssertNil(Actions.url("/usr/bin/say hi"))
        XCTAssertNil(Actions.url("rm -rf x"))
        XCTAssertNil(Actions.url("https://"))
        XCTAssertNil(Actions.url("1app://x"))
        XCTAssertNil(Actions.url("my app://x"))
    }

    func testActionsAreReadFromAPillMessage() {
        let line = #"{"op":"pill","source":"ci","id":"b7","text":"build 7 waiting","actions":[{"title":"Approve","open":"myapp://approve/7"},{"title":"Logs","open":"https://example.com/7"},{"title":"Bad","open":"file:///x"},{"title":"","open":"myapp://x"},{"open":"myapp://x"},{"title":"C","open":"myapp://c"},{"title":"D","open":"myapp://d"},{"title":"E","open":"myapp://e"}]}"#
        let got = Actions.parse(line)
        XCTAssertEqual(got?.key, Pill.key("ci", "b7"))
        XCTAssertEqual(got?.actions.map(\.title), ["Approve", "Logs", "C", "D"])
        XCTAssertEqual(got?.actions.first?.open, "myapp://approve/7")
        XCTAssertEqual(Actions.parse(#"{"op":"pill","source":"ci","id":"b7","text":"x"}"#)?.actions, [])
        XCTAssertNil(Actions.parse(#"{"op":"strip","source":"ci","effect":"working"}"#))
        XCTAssertNil(Actions.parse("not json"))
        XCTAssertNoThrow(try Command.parse(line))
    }

    func testAges() {
        XCTAssertEqual(Actions.age(2), "just now")
        XCTAssertEqual(Actions.age(45), "45 s ago")
        XCTAssertEqual(Actions.age(200), "3 min ago")
        XCTAssertEqual(Actions.age(7300), "2 h ago")
        XCTAssertEqual(Actions.age(200_000), "2 d ago")
    }

    func testHideMuteFormAndShowAll() throws {
        let store = Store()
        let now = Date()
        store.apply(.pill(source: "ci", id: "a", kind: .info, text: "A 1", zone: .center, ttl: nil, open: nil), now: now)
        store.apply(.pill(source: "ci", id: "b", kind: .info, text: "B 2", zone: .center, ttl: nil, open: nil), now: now)
        store.apply(.pill(source: "other", id: "c", kind: .info, text: "C 3", zone: .center, ttl: nil, open: nil), now: now)
        var set = RuleSet()
        set.setPill(source: "ci", id: "a", enabled: false)
        set.mutePill(source: "ci", id: "b", until: now.addingTimeInterval(3600))
        set.setPill(source: "other", id: "c", form: .icon)
        set.sources["gone"] = SourcePrefs(enabled: false)
        let back = try RuleSet.parse(set.json())
        XCTAssertEqual(back, set)
        let shown = Engine(back).present(store.snapshot().pills, now: now)
        XCTAssertEqual(shown.map(\.id), ["c"])
        XCTAssertEqual(shown[0].pinned, .icon)
        let later = Engine(back).present(store.snapshot().pills, now: now.addingTimeInterval(3601))
        XCTAssertEqual(later.map(\.id), ["b", "c"])
        var all = back
        XCTAssertEqual(all.showAll(), 3)
        XCTAssertEqual(Engine(all).present(store.snapshot().pills, now: now).map(\.id), ["a", "b", "c"])
        XCTAssertEqual(Engine(all).present(store.snapshot().pills, now: now)[2].pinned, .icon)
        XCTAssertNil(all.sources["gone"])
        XCTAssertEqual(all.showAll(), 0)
        let old = try RuleSet.parse(Data(#"{"pills":[{"source":"ci","id":"a","enabled":false}]}"#.utf8))
        XCTAssertNil(old.pills[0].form)
        XCTAssertNil(old.pills[0].mutedUntil)
    }

    func testLoopbackPostActionsAndPillMeta() {
        XCTAssertNotNil(Actions.loopbackPostURL("http://127.0.0.1:7878/api/glowline/act?op=approve"))
        XCTAssertNotNil(Actions.loopbackPostURL("http://localhost:7878/api/glowline/act"))
        XCTAssertNil(Actions.loopbackPostURL("https://example.com/api"))
        XCTAssertNil(Actions.loopbackPostURL("http://192.168.1.5:7878/api"))
        XCTAssertNil(Actions.loopbackPostURL("file:///etc/passwd"))

        let line = #"{"op":"pill","source":"godterm","id":"t42","text":"hyper needs you","label":"hyper","detail":"Allow Bash(npm test)?","ephemeral":true,"actions":[{"title":"Approve","post":"http://127.0.0.1:7878/api/glowline/act?op=approve"},{"title":"RemoteBad","post":"https://evil.com/steal"},{"title":"Open tab","open":"http://127.0.0.1:7878/?tab=t42"}]}"#
        let m = Actions.parseMeta(line)
        XCTAssertEqual(m?.key, Pill.key("godterm", "t42"))
        XCTAssertEqual(m?.detail, "Allow Bash(npm test)?")
        XCTAssertEqual(m?.ephemeral, true)
        XCTAssertEqual(m?.actions.map(\.title), ["Approve", "Open tab"])
        XCTAssertEqual(m?.actions.first?.post, "http://127.0.0.1:7878/api/glowline/act?op=approve")
        XCTAssertEqual(m?.actions.last?.open, "http://127.0.0.1:7878/?tab=t42")
    }
}
