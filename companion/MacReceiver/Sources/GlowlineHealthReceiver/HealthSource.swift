import CloudKit
import Foundation
import GlowlineHealthKit

public actor HealthSource {
    public static let pollInterval: TimeInterval = 15 * 60

    private let store: SnapshotStore
    private let messages: MessageStore?
    private var inbox = PhoneInbox()
    private var readingsChanged: (@Sendable ([HealthReading]) -> Void)?
    public private(set) var readings: [HealthReading] = []
    public private(set) var lastMessageError: String?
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
        messages: MessageStore? = nil,
        sink: LineSink = SocketSink(),
        locale: Locale = .current,
        clock: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.store = store
        self.messages = messages
        self.sink = sink
        self.locale = locale
        self.clock = clock
    }

    public init(containerID: String, sink: LineSink = SocketSink()) {
        self.init(store: CloudSnapshotStore(containerID: containerID), messages: CloudMessageStore(containerID: containerID), sink: sink)
    }

    public func onMovement(_ handler: (@Sendable (HealthSnapshot) -> Void)?) {
        movement = handler
    }

    public func onReadings(_ handler: (@Sendable ([HealthReading]) -> Void)?) {
        readingsChanged = handler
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
        await deliverMessages()
    }

    private func deliverMessages() async {
        guard let messages else { return }
        do {
            let pending = try await messages.pending()
            lastMessageError = nil
            let before = inbox
            let step = inbox.take(pending, now: clock())
            if !sink.send(step.pills.map(\.line)) {
                inbox = before
                return
            }
            if !step.consumed.isEmpty {
                try? await messages.remove(step.consumed)
            }
        } catch {
            lastMessageError = String(describing: error)
        }
    }

    private func apply(_ snapshot: HealthSnapshot?) {
        let now = clock()
        if let snapshot, Movement.moved(previous: previous, current: snapshot) {
            movement?(snapshot)
        }
        if let snapshot { previous = snapshot }
        latest = snapshot
        let next = snapshot.flatMap { $0.isForDay(now) ? HealthReadings.all(for: $0, locale: locale) : nil } ?? []
        if next != readings {
            readings = next
            readingsChanged?(next)
        }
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
