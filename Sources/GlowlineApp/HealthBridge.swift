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
    private let deliver: ([String]) -> Void
    private let moved: () -> Void
    private let changed: () -> Void

    init(deliver: @escaping ([String]) -> Void, moved: @escaping () -> Void, changed: @escaping () -> Void) {
        self.deliver = deliver
        self.moved = moved
        self.changed = changed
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
        return 300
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
        outcome = .pending
        account = .unknown
        problem = nil
        on = enable
        guard enable else { return changed() }
        let inner: SnapshotStore
        if let path = HealthBridge.file {
            inner = FileSnapshotStore(path: path)
            account = .available
        } else if let id = HealthBridge.container {
            let c = CloudSnapshotStore(containerID: id)
            cloud = c
            inner = c
        } else {
            return changed()
        }
        let watched = WatchedStore(inner: inner) { [weak self] result in
            DispatchQueue.main.async { self?.seen(result, run: mine) }
        }
        let sink = MainSink { [weak self] lines in
            guard let self, self.run == mine else { return }
            self.deliver(lines)
        }
        let s = HealthSource(store: watched, sink: sink)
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
        case .success(.some(let s)):
            outcome = s.isForDay(Date()) ? .today : .old
            problem = nil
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
