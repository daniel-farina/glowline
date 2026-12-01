import Foundation
import GlowlineCore
import GlowlineHealthKit
import GlowlineHealthReceiver
import Security

struct MainSink: LineSink, @unchecked Sendable {
    let deliver: ([String]) -> Void

    func send(_ lines: [String]) -> Bool {
        if lines.isEmpty { return true }
        let deliver = self.deliver
        DispatchQueue.main.async { deliver(lines) }
        return true
    }
}

struct WatchedStore: SnapshotStore, @unchecked Sendable {
    let inner: SnapshotStore
    let seen: (Result<HealthSnapshot?, Error>) -> Void

    func load() async throws -> HealthSnapshot? {
        do {
            let s = try await inner.load()
            seen(.success(s))
            return s
        } catch {
            seen(.failure(error))
            throw error
        }
    }

    func save(_ snapshot: HealthSnapshot) async throws {
        try await inner.save(snapshot)
    }
}

struct FileSnapshotStore: SnapshotStore {
    let path: String

    func load() async throws -> HealthSnapshot? {
        guard let data = FileManager.default.contents(atPath: path) else { return nil }
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return try d.decode(HealthSnapshot.self, from: data)
    }

    func save(_ snapshot: HealthSnapshot) async throws {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        try e.encode(snapshot).write(to: URL(fileURLWithPath: path), options: [.atomic])
    }
}

final class HealthBridge: @unchecked Sendable {
    private var source: HealthSource?
    private var cloud: CloudSnapshotStore?
    private var outcome = HealthStatus.Outcome.pending
    private var account = HealthStatus.Account.unknown
    private var run = 0
    private(set) var on = false
    private(set) var problem: String?
    private let readings: ([Reading]?) -> Void
    private let phone: ([Command]) -> Void
    private let moved: () -> Void
    private let changed: () -> Void
    private let defaults: UserDefaults
    private var water: WaterLog?
    private var today: HealthSnapshot?
    private(set) var entries: [IntakeEntry] = []
    private(set) var phoneLogsWater: Bool?
    private(set) var waterTotal: WaterTotal?

    static let unsentKey = "waterUnsent"

    init(defaults: UserDefaults, readings: @escaping ([Reading]?) -> Void, phone: @escaping ([Command]) -> Void, moved: @escaping () -> Void,
         changed: @escaping () -> Void) {
        self.defaults = defaults
        self.readings = readings
        self.phone = phone
        self.moved = moved
        self.changed = changed
    }

    static var intakeFile: String? {
        guard let p = ProcessInfo.processInfo.environment["GLOWLINE_INTAKE_FILE"], !p.isEmpty else { return nil }
        return p
    }

    var canLogWater: Bool { water != nil && (HealthBridge.container != nil || HealthBridge.intakeFile != nil) }

    func logWater(_ milliliters: Double) -> String? {
        guard on, let water else { return "Health from iPhone is off, so there is nowhere to send water. Turn it on first." }
        guard canLogWater else { return "Logging water needs the signed build, which can reach iCloud. See docs/health.md." }
        Task { await water.log(milliliters: milliliters) }
        return nil
    }

    func undoWater(_ done: @escaping (WaterUndo) -> Void) {
        guard let water else { return done(.nothing) }
        Task {
            let result = await water.undoLast()
            DispatchQueue.main.async { done(result) }
        }
    }

    private func waterChanged(_ list: [IntakeEntry], run mine: Int) {
        guard run == mine else { return }
        entries = list
        compose()
    }

    func refreshUnits() {
        compose()
    }

    private func compose() {
        let now = Date()
        var list = today.map { HealthPills.from($0) }
        let shared = today.map { $0.shares(.water) && $0.waterMilliliters != nil } ?? false
        let start = today?.date ?? Calendar.current.startOfDay(for: now)
        let total = WaterMath.total(health: shared ? today?.waterMilliliters : nil, snapshotAt: today?.updatedAt, dayStart: start, entries: entries, now: now)
        let logged = total.waiting > 0 || total.stale || total.milliliters > total.confirmed
        waterTotal = shared || logged ? total : nil
        if shared || logged {
            let reading = HealthPills.water(total)
            var out = (list ?? []).filter { $0.id != reading.id }
            let at = (list ?? []).firstIndex { $0.id == reading.id } ?? out.count
            out.insert(reading, at: min(at, out.count))
            list = out
        }
        readings(list)
    }

    static var messageFile: String? {
        guard let p = ProcessInfo.processInfo.environment["GLOWLINE_PHONE_FILE"], !p.isEmpty else { return nil }
        return p
    }

    static func phoneCommands(_ lines: [String]) -> [Command] {
        lines.compactMap { try? Command.parse($0) }.filter { c in
            switch c {
            case let .pill(source, _, _, _, _, _, _): return source == PhoneInbox.source
            default: return false
            }
        }
    }

    static let container: String? = {
        guard let task = SecTaskCreateFromSelf(nil) else { return nil }
        let services = SecTaskCopyValueForEntitlement(task, "com.apple.developer.icloud-services" as CFString, nil) as? [String] ?? []
        guard services.contains("CloudKit") else { return nil }
        let ids = SecTaskCopyValueForEntitlement(task, "com.apple.developer.icloud-container-identifiers" as CFString, nil) as? [String] ?? []
        return ids.first { !$0.isEmpty }
    }()

    static var file: String? {
        guard let p = ProcessInfo.processInfo.environment["GLOWLINE_HEALTH_FILE"], !p.isEmpty else { return nil }
        return p
    }

    static var interval: TimeInterval {
        if let s = ProcessInfo.processInfo.environment["GLOWLINE_HEALTH_POLL"].flatMap(Double.init), s > 0 { return s }
        return 60
    }

    static var entitled: Bool { file != nil || container != nil }

    static var pushes: Bool { file == nil && container != nil }

    var status: HealthStatus {
        HealthStatus.resolve(enabled: on, entitled: HealthBridge.entitled, account: account, outcome: outcome)
    }

    var note: String {
        let st = status
        guard st == .error, let p = problem else { return st.text }
        return "\(st.text) (\(p.split(separator: ":").first.map(String.init) ?? p))"
    }

    func set(_ enable: Bool) {
        run += 1
        let mine = run
        if let old = source { Task { await old.stop() } }
        source = nil
        cloud = nil
        water = nil
        today = nil
        entries = []
        phoneLogsWater = nil
        waterTotal = nil
        outcome = .pending
        account = .unknown
        problem = nil
        on = enable
        guard enable else { return changed() }
        let inner: SnapshotStore
        var messages: MessageStore?
        var intake: IntakeStore?
        if let path = HealthBridge.file {
            inner = FileSnapshotStore(path: path)
            messages = HealthBridge.messageFile.map { FileMessageStore(path: $0) }
            intake = HealthBridge.intakeFile.map { FileIntakeStore(path: $0) }
            account = .available
        } else if let id = HealthBridge.container {
            let c = CloudSnapshotStore(containerID: id)
            cloud = c
            inner = c
            messages = CloudMessageStore(containerID: id)
            intake = CloudIntakeStore(containerID: id)
        } else {
            return changed()
        }
        nonisolated(unsafe) let defaults = self.defaults
        let kept = IntakeQueue.decode(defaults.stringArray(forKey: HealthBridge.unsentKey) ?? [])
        let log = WaterLog(store: intake, unsent: kept, persist: { list in
            defaults.set(IntakeQueue.encode(list), forKey: HealthBridge.unsentKey)
        })
        water = log
        Task { [weak self] in
            await log.onChange { list in
                DispatchQueue.main.async { self?.waterChanged(list, run: mine) }
            }
        }
        let watched = WatchedStore(inner: inner) { [weak self] result in
            DispatchQueue.main.async { self?.seen(result, run: mine) }
            Task { await log.refresh() }
        }
        let phone = self.phone
        let sink = MainSink { [weak self] lines in
            guard let self, self.run == mine else { return }
            let commands = HealthBridge.phoneCommands(lines)
            if !commands.isEmpty { phone(commands) }
        }
        let s = HealthSource(store: watched, messages: messages, sink: sink)
        source = s
        let moved = self.moved
        let every = HealthBridge.interval
        Task {
            await s.onMovement { _ in DispatchQueue.main.async { moved() } }
            await s.start(pollEvery: every)
        }
        if let c = cloud {
            Task { [weak self] in
                let state = await c.accountState()
                DispatchQueue.main.async { self?.signedIn(state, run: mine) }
                if state == .available { try? await c.ensureSubscription() }
            }
        }
        changed()
    }

    func refresh() {
        guard let s = source else { return }
        Task { await s.refresh() }
    }

    private func signedIn(_ state: CloudAccountState, run mine: Int) {
        guard run == mine else { return }
        let next: HealthStatus.Account = state == .available ? .available : (state == .signedOut ? .signedOut : .unknown)
        if next == account { return }
        account = next
        changed()
    }

    private func seen(_ result: Result<HealthSnapshot?, Error>, run mine: Int) {
        guard run == mine else { return }
        let before = status
        switch result {
        case .success(.none):
            outcome = .missing
            problem = nil
            today = nil
            compose()
        case .success(.some(let s)):
            let fresh = s.isForDay(Date())
            outcome = fresh ? .today : .old
            problem = nil
            today = fresh ? s : nil
            phoneLogsWater = s.logsWater
            compose()
        case .failure(let error):
            let e = error as NSError
            outcome = .failed
            problem = "\(e.domain) \(e.code): \(e.localizedDescription)"
            if let c = cloud {
                Task { [weak self] in
                    let state = await c.accountState()
                    DispatchQueue.main.async { self?.signedIn(state, run: mine) }
                }
            }
        }
        if status != before { changed() }
    }
}

enum HealthPills {
    static let ids = HealthMetric.allCases.map(\.rawValue)

    static func water(_ total: WaterTotal, locale: Locale = WaterUnit.locale()) -> Reading {
        let shown = WaterMath.text(milliliters: total.milliliters, locale: locale)
        let mark = total.stale ? "\u{26A0}\u{FE0F}" : (total.waiting > 0 ? "\u{23F3}" : "")
        let label = total.stale ? shown.label + ", PHONE HAS NOT SYNCED" : shown.label
        return Reading(id: HealthMetric.water.rawValue, label: label, value: total.milliliters.rounded(), text: shown.text, unit: "ml",
                       icon: HealthMetric.water.icon + mark)
    }

    static func from(_ s: HealthSnapshot, locale: Locale = .current) -> [Reading] {
        HealthReadings.all(for: s, locale: locale).map { r in
            var value = r.value
            if let v = value {
                value = r.id == HealthMetric.distance.rawValue || r.id == HealthMetric.water.rawValue ? (v * 10).rounded() / 10 : v.rounded()
            }
            return Reading(id: r.id, label: r.label, value: value, text: r.text, unit: r.unit, icon: r.icon, goal: r.goal)
        }
    }
}

struct FileMessageStore: MessageStore {
    let path: String

    private func decoder() -> JSONDecoder {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }

    private func all() -> [PhoneMessage] {
        guard let data = FileManager.default.contents(atPath: path) else { return [] }
        return (try? decoder().decode([PhoneMessage].self, from: data)) ?? []
    }

    private func write(_ messages: [PhoneMessage]) throws {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        try e.encode(messages).write(to: URL(fileURLWithPath: path), options: [.atomic])
    }

    func pending() async throws -> [PhoneMessage] {
        all()
    }

    func send(_ message: PhoneMessage) async throws {
        try write(Inbox.appending(message, to: all(), now: Date()))
    }

    func remove(_ ids: Set<String>) async throws {
        let before = all()
        let after = before.filter { !ids.contains($0.id) }
        if after != before { try write(after) }
    }
}

struct FileIntakeStore: IntakeStore {
    let path: String

    private func all() -> [IntakeEntry] {
        guard let data = FileManager.default.contents(atPath: path),
              let items = try? JSONDecoder().decode([String].self, from: data) else { return [] }
        return IntakeQueue.decode(items)
    }

    private func write(_ entries: [IntakeEntry]) throws {
        try JSONEncoder().encode(IntakeQueue.encode(entries)).write(to: URL(fileURLWithPath: path), options: [.atomic])
    }

    func entries() async throws -> [IntakeEntry] {
        all()
    }

    func add(_ entry: IntakeEntry) async throws {
        try write(IntakeQueue.appending(entry, to: all(), now: Date()))
    }

    func undo(_ id: String) async throws -> Bool {
        guard let after = IntakeQueue.removing(id, from: all(), now: Date()) else { return false }
        try write(after)
        return true
    }

    func markDone(_ ids: Set<String>) async throws {
        try write(IntakeQueue.marking(ids, in: all(), now: Date()))
    }
}
