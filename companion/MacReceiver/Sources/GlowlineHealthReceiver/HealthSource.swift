import CloudKit
import Foundation
import GlowlineHealthKit

public actor HealthSource {
    public static let pollInterval: TimeInterval = 15 * 60

    private let store: SnapshotStore
    private let sink: LineSink
    private let locale: Locale
    private let clock: @Sendable () -> Date
    private var emitter = PillEmitter()
    private var previous: HealthSnapshot?
    private var poller: Task<Void, Never>?
    private var movement: (@Sendable (HealthSnapshot) -> Void)?
    public private(set) var lastError: String?
    public private(set) var latest: HealthSnapshot?

    public init(
        store: SnapshotStore,
        sink: LineSink = SocketSink(),
        locale: Locale = .current,
        clock: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.store = store
        self.sink = sink
        self.locale = locale
        self.clock = clock
    }

    public init(containerID: String, sink: LineSink = SocketSink()) {
        self.init(store: CloudSnapshotStore(containerID: containerID), sink: sink)
    }

    public func onMovement(_ handler: (@Sendable (HealthSnapshot) -> Void)?) {
        movement = handler
    }

    public func start(pollEvery interval: TimeInterval = HealthSource.pollInterval) {
        poller?.cancel()
        poller = Task { [weak self] in
            while !Task.isCancelled {
                await self?.refresh()
                try? await Task.sleep(nanoseconds: UInt64(max(1, interval) * 1_000_000_000))
            }
        }
    }

    public func stop() {
        poller?.cancel()
        poller = nil
        let lines = emitter.reset().map(\.line)
        _ = sink.send(lines)
    }

    public func remoteNotificationArrived() async {
        await refresh()
    }

    public func refresh() async {
        do {
            let snapshot = try await store.load()
            lastError = nil
            apply(snapshot)
        } catch {
            lastError = String(describing: error)
        }
    }

    private func apply(_ snapshot: HealthSnapshot?) {
        let now = clock()
        if let snapshot, Movement.moved(previous: previous, current: snapshot) {
            movement?(snapshot)
        }
        if let snapshot { previous = snapshot }
        latest = snapshot
        let before = emitter
        let lines = emitter.update(snapshot, now: now, locale: locale).map(\.line)
        if !sink.send(lines) {
            emitter = before
            emitter.forget()
        }
    }
}

public enum HealthSubscription {
    public static func register(containerID: String) async throws {
        try await CloudSnapshotStore(containerID: containerID).ensureSubscription()
    }
}
