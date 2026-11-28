import XCTest
import GlowlineHealthKit
@testable import GlowlineHealthReceiver

final class RecordingSink: LineSink, @unchecked Sendable {
    private let lock = NSLock()
    private var stored: [String] = []
    private var accepting = true

    var lines: [String] {
        lock.lock(); defer { lock.unlock() }
        return stored
    }

    func accept(_ value: Bool) {
        lock.lock(); accepting = value; lock.unlock()
    }

    func send(_ lines: [String]) -> Bool {
        lock.lock(); defer { lock.unlock() }
        guard accepting else { return false }
        stored += lines
        return true
    }
}

final class GlowlineHealthReceiverTests: XCTestCase {
    let now = Date(timeIntervalSince1970: 1_800_000_000)
    let locale = Locale(identifier: "en_AU")

    func snapshot(steps: Int = 6240, stand: Int = 7, dayOffset: TimeInterval = 0) -> HealthSnapshot {
        HealthSnapshot(
            date: now.addingTimeInterval(dayOffset),
            steps: steps,
            activeEnergyKcal: 410,
            distanceMeters: 4100,
            standHours: stand,
            exerciseMinutes: 20,
            lastMovementAt: now,
            updatedAt: now
        )
    }

    func decode(_ line: String) -> [String: Any] {
        (try? JSONSerialization.jsonObject(with: Data(line.utf8))) as? [String: Any] ?? [:]
    }

    func testPillLineShape() {
        let obj = decode(PillMessage.pill(source: "health", id: "steps", text: "6,240 STEPS").line)
        XCTAssertEqual(obj["op"] as? String, "pill")
        XCTAssertEqual(obj["source"] as? String, "health")
        XCTAssertEqual(obj["id"] as? String, "steps")
        XCTAssertEqual(obj["kind"] as? String, "info")
        XCTAssertEqual(obj["text"] as? String, "6,240 STEPS")
        XCTAssertEqual(obj["zone"] as? String, "left")
        XCTAssertEqual(obj["ttl"] as? Int, 0)
        XCTAssertEqual(obj.count, 7)
    }

    func testRemoveAndClearLines() {
        XCTAssertEqual(PillMessage.remove(source: "health", id: "steps").line, #"{"id":"steps","op":"pill_rm","source":"health"}"#)
        XCTAssertEqual(PillMessage.clear(source: "health").line, #"{"op":"clear","source":"health"}"#)
    }

    func testLinesAreSingleLine() {
        XCTAssertFalse(PillMessage.pill(source: "health", id: "a", text: "x\ny").line.contains("\n"))
    }

    func testFirstUpdateEmitsAllPills() {
        var emitter = PillEmitter()
        let out = emitter.update(snapshot(), now: now, locale: locale)
        XCTAssertEqual(out.map(\.id), ["steps", "energy", "distance", "stand"])
        XCTAssertEqual(out.first?.text, "6,240 STEPS")
    }

    func testUnchangedSnapshotEmitsNothing() {
        var emitter = PillEmitter()
        _ = emitter.update(snapshot(), now: now, locale: locale)
        XCTAssertTrue(emitter.update(snapshot(), now: now, locale: locale).isEmpty)
    }

    func testOnlyChangedPillsAreSent() {
        var emitter = PillEmitter()
        _ = emitter.update(snapshot(), now: now, locale: locale)
        let out = emitter.update(snapshot(steps: 6300), now: now, locale: locale)
        XCTAssertEqual(out, [.pill(source: "health", id: "steps", text: "6,300 STEPS")])
    }

    func testVanishedPillIsRemoved() {
        var emitter = PillEmitter()
        _ = emitter.update(snapshot(), now: now, locale: locale)
        let out = emitter.update(snapshot(stand: 0), now: now, locale: locale)
        XCTAssertEqual(out, [.remove(source: "health", id: "stand")])
    }

    func testYesterdayClearsPills() {
        var emitter = PillEmitter()
        _ = emitter.update(snapshot(), now: now, locale: locale)
        let out = emitter.update(snapshot(dayOffset: -86_400 * 2), now: now, locale: locale)
        XCTAssertEqual(out, [.clear(source: "health")])
        XCTAssertTrue(emitter.update(nil, now: now, locale: locale).isEmpty)
    }

    func testNoSnapshotAndNothingShownIsSilent() {
        var emitter = PillEmitter()
        XCTAssertTrue(emitter.update(nil, now: now, locale: locale).isEmpty)
    }

    func testSocketPathHonoursEnvironment() {
        let home = URL(fileURLWithPath: "/tmp/home")
        XCTAssertEqual(GlowlineSocket.path(environment: ["GLOWLINE_SOCK": "/tmp/x.sock"], home: home), "/tmp/x.sock")
        XCTAssertEqual(GlowlineSocket.path(environment: [:], home: home), "/tmp/home/Library/Application Support/Glowline/glowline.sock")
    }

    func testSocketSinkFailsQuietlyWithoutServer() {
        let path = NSTemporaryDirectory() + "glowline-missing-\(UUID().uuidString).sock"
        XCTAssertFalse(SocketSink(path: path).send(["{}"]))
    }

    func testSocketSinkDeliversLines() throws {
        let path = NSTemporaryDirectory() + "gl-\(UUID().uuidString.prefix(8)).sock"
        let server = socket(AF_UNIX, SOCK_STREAM, 0)
        XCTAssertGreaterThanOrEqual(server, 0)
        defer { close(server); unlink(path) }
        var addr = sockaddr_un()
        addr.sun_family = sa_family_t(AF_UNIX)
        let bytes = Array(path.utf8)
        withUnsafeMutableBytes(of: &addr.sun_path) { raw in
            for (i, b) in bytes.enumerated() { raw[i] = b }
            raw[bytes.count] = 0
        }
        let bound = withUnsafePointer(to: &addr) { ptr in
            ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { Darwin.bind(server, $0, socklen_t(MemoryLayout<sockaddr_un>.size)) }
        }
        XCTAssertEqual(bound, 0)
        XCTAssertEqual(listen(server, 1), 0)
        XCTAssertTrue(SocketSink(path: path).send(["one", "two"]))
        let client = accept(server, nil, nil)
        XCTAssertGreaterThanOrEqual(client, 0)
        defer { close(client) }
        var buffer = [UInt8](repeating: 0, count: 64)
        let n = read(client, &buffer, buffer.count)
        XCTAssertEqual(String(decoding: buffer[..<max(0, n)], as: UTF8.self), "one\ntwo\n")
    }

    func testSourceEmitsFromStore() async {
        let store = MemorySnapshotStore(snapshot())
        let sink = RecordingSink()
        let clockNow = now
        let source = HealthSource(store: store, sink: sink, locale: locale, clock: { clockNow })
        await source.refresh()
        XCTAssertEqual(sink.lines.count, 4)
        XCTAssertEqual(decode(sink.lines[0])["text"] as? String, "6,240 STEPS")
        await source.refresh()
        XCTAssertEqual(sink.lines.count, 4)
    }

    func testSourceResendsEverythingAfterAFailedSend() async {
        let store = MemorySnapshotStore(snapshot())
        let sink = RecordingSink()
        let clockNow = now
        let source = HealthSource(store: store, sink: sink, locale: locale, clock: { clockNow })
        sink.accept(false)
        await source.refresh()
        XCTAssertTrue(sink.lines.isEmpty)
        sink.accept(true)
        await source.refresh()
        XCTAssertEqual(sink.lines.count, 4)
    }

    func testSourceReportsMovement() async {
        let store = MemorySnapshotStore(snapshot(steps: 1000))
        let sink = RecordingSink()
        let clockNow = now
        let source = HealthSource(store: store, sink: sink, locale: locale, clock: { clockNow })
        let moved = expectation(description: "moved")
        await source.onMovement { _ in moved.fulfill() }
        await source.refresh()
        await store.set(snapshot(steps: 1200))
        await source.refresh()
        await fulfillment(of: [moved], timeout: 2)
    }

    func testSourceKeepsPillsWhenStoreFails() async {
        let store = MemorySnapshotStore(snapshot())
        let sink = RecordingSink()
        let clockNow = now
        let source = HealthSource(store: store, sink: sink, locale: locale, clock: { clockNow })
        await source.refresh()
        await store.fail(with: NSError(domain: "test", code: 1))
        await source.refresh()
        XCTAssertEqual(sink.lines.count, 4)
        let message = await source.lastError
        XCTAssertNotNil(message)
    }

    func testStopClearsPills() async {
        let store = MemorySnapshotStore(snapshot())
        let sink = RecordingSink()
        let clockNow = now
        let source = HealthSource(store: store, sink: sink, locale: locale, clock: { clockNow })
        await source.refresh()
        await source.stop()
        XCTAssertEqual(sink.lines.last, #"{"op":"clear","source":"health"}"#)
    }

    func message(_ id: String, _ text: String = "Arrived home", kind: MessageKind = .done, seconds: Int? = 20, age: TimeInterval = 10) -> PhoneMessage {
        PhoneMessage(id: id, text: text, kind: kind, seconds: seconds, createdAt: now.addingTimeInterval(-age))
    }

    func testInboxEmitsEachMessageOnce() {
        var inbox = PhoneInbox()
        let first = inbox.take([message("ABCDEFGH-1")], now: now)
        XCTAssertEqual(first.pills, [.pill(source: "phone", id: "msg-abcdefgh", kind: "done", text: "Arrived home", zone: "center", ttl: 20)])
        XCTAssertEqual(first.consumed, ["ABCDEFGH-1"])
        let again = inbox.take([message("ABCDEFGH-1")], now: now)
        XCTAssertEqual(again.pills, [])
        XCTAssertEqual(again.consumed, ["ABCDEFGH-1"])
    }

    func testInboxSkipsStaleMessagesButConsumesThem() {
        var inbox = PhoneInbox()
        let step = inbox.take([message("old", age: 3600), message("new", age: 5)], now: now)
        XCTAssertEqual(step.pills.map(\.id), ["msg-new"])
        XCTAssertEqual(step.consumed, ["old", "new"])
    }

    func testInboxForgetsMessagesThatAreGone() {
        var inbox = PhoneInbox()
        _ = inbox.take([message("a")], now: now)
        _ = inbox.take([], now: now)
        XCTAssertEqual(inbox.seen, [])
    }

    func testInboxOrdersByTime() {
        var inbox = PhoneInbox()
        let step = inbox.take([message("b", age: 5), message("a", age: 50)], now: now)
        XCTAssertEqual(step.pills.map(\.id), ["msg-a", "msg-b"])
    }

    func testSourceDeliversPhoneMessagesOnceAndRemovesThem() async {
        let fixed = now
        let sink = RecordingSink()
        let messages = MemoryMessageStore([message("m1", kind: .needs)], clock: { fixed })
        let source = HealthSource(store: MemorySnapshotStore(nil), messages: messages, sink: sink, locale: locale, clock: { fixed })
        await source.refresh()
        await source.refresh()
        XCTAssertEqual(sink.lines.filter { $0.contains("\"source\":\"phone\"") }.count, 1)
        XCTAssertTrue(sink.lines.contains { $0.contains("\"kind\":\"needs\"") && $0.contains("\"ttl\":20") })
        let left = await messages.all()
        XCTAssertEqual(left, [])
    }

    func testSourceRetriesMessagesAfterAFailedSend() async {
        let fixed = now
        let sink = RecordingSink()
        sink.accept(false)
        let messages = MemoryMessageStore([message("m1")], clock: { fixed })
        let source = HealthSource(store: MemorySnapshotStore(nil), messages: messages, sink: sink, locale: locale, clock: { fixed })
        await source.refresh()
        let kept = await messages.all()
        XCTAssertEqual(kept.count, 1)
        sink.accept(true)
        await source.refresh()
        XCTAssertEqual(sink.lines.filter { $0.contains("msg-m1") }.count, 1)
    }

    func testSourceDoesNotRepeatAMessageThatIsStillStored() async {
        let fixed = now
        let sink = RecordingSink()
        let messages = MemoryMessageStore([message("m1")], clock: { fixed })
        let source = HealthSource(store: MemorySnapshotStore(nil), messages: messages, sink: sink, locale: locale, clock: { fixed })
        await source.refresh()
        await messages.set([message("m1")])
        await source.refresh()
        XCTAssertEqual(sink.lines.filter { $0.contains("msg-m1") }.count, 1)
    }

    func testSourcePublishesReadings() async {
        let fixed = now
        var s = snapshot()
        s.sleepMinutes = 400
        s.shared = ["steps", "sleep"]
        let source = HealthSource(store: MemorySnapshotStore(s), sink: RecordingSink(), locale: locale, clock: { fixed })
        await source.refresh()
        let readings = await source.readings
        XCTAssertEqual(readings.map(\.id), ["steps", "sleep"])
        XCTAssertEqual(readings.last?.text, "6H 40M")
    }

    func testExtraValuesBecomePills() {
        var emitter = PillEmitter()
        var s = snapshot()
        s.heartRate = 64
        s.shared = ["steps", "heart"]
        let out = emitter.update(s, now: now, locale: locale)
        XCTAssertEqual(out, [
            .pill(source: "health", id: "steps", text: "6,240 STEPS"),
            .pill(source: "health", id: "heart", text: "64 BPM")
        ])
    }
}
