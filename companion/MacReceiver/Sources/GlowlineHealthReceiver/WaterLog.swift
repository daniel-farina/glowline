import Foundation
import GlowlineHealthKit

public enum WaterUndo: Equatable, Sendable {
    case removed(IntakeEntry)
    case nothing
    case taken
    case failed(String)
}

public actor WaterLog {
    private let store: IntakeStore?
    private let clock: @Sendable () -> Date
    private let persist: @Sendable ([IntakeEntry]) -> Void
    private var changed: (@Sendable ([IntakeEntry]) -> Void)?
    public private(set) var remote: [IntakeEntry] = []
    public private(set) var unsent: [IntakeEntry]
    public private(set) var lastError: String?

    public init(
        store: IntakeStore?,
        unsent: [IntakeEntry] = [],
        clock: @escaping @Sendable () -> Date = { Date() },
        persist: @escaping @Sendable ([IntakeEntry]) -> Void = { _ in }
    ) {
        self.store = store
        self.unsent = unsent.filter(\.valid)
        self.clock = clock
        self.persist = persist
    }

    public var canWrite: Bool {
        store != nil
    }

    public var entries: [IntakeEntry] {
        Self.merge(remote: remote, unsent: unsent)
    }

    public static func merge(remote: [IntakeEntry], unsent: [IntakeEntry]) -> [IntakeEntry] {
        let known = Set(remote.map(\.id))
        return (remote + unsent.filter { !known.contains($0.id) }).sorted { ($0.at, $0.id) < ($1.at, $1.id) }
    }

    public func onChange(_ handler: (@Sendable ([IntakeEntry]) -> Void)?) {
        changed = handler
        handler?(entries)
    }

    private func publish(_ before: [IntakeEntry]) {
        let now = entries
        if now != before { changed?(now) }
    }

    private func keep(_ next: [IntakeEntry]) {
        if next != unsent {
            unsent = next
            persist(next)
        }
    }

    @discardableResult
    public func log(milliliters: Double) async -> IntakeEntry? {
        let entry = IntakeEntry(milliliters: milliliters, at: clock())
        guard entry.valid else { return nil }
        let before = entries
        keep(unsent + [entry])
        publish(before)
        await flush()
        return entry
    }

    public func undoLast() async -> WaterUndo {
        guard let last = IntakeQueue.lastUndoable(entries) else {
            return entries.contains { $0.kind == .water && $0.done } ? .taken : .nothing
        }
        let before = entries
        if unsent.contains(where: { $0.id == last.id }) && !remote.contains(where: { $0.id == last.id }) {
            keep(unsent.filter { $0.id != last.id })
            publish(before)
            return .removed(last)
        }
        guard let store else { return .failed("no iCloud") }
        do {
            let removed = try await store.undo(last.id)
            lastError = nil
            if removed {
                remote.removeAll { $0.id == last.id }
                keep(unsent.filter { $0.id != last.id })
                publish(before)
                return .removed(last)
            }
            await fetch()
            return .taken
        } catch {
            lastError = String(describing: error)
            return .failed(lastError ?? "")
        }
    }

    public func refresh() async {
        await flush()
        await fetch()
    }

    private func flush() async {
        guard let store, !unsent.isEmpty else { return }
        let before = entries
        var sent: [IntakeEntry] = []
        for entry in unsent {
            do {
                try await store.add(entry)
                sent.append(entry)
                lastError = nil
            } catch {
                lastError = String(describing: error)
            }
        }
        if !sent.isEmpty {
            let known = Set(remote.map(\.id))
            remote += sent.filter { !known.contains($0.id) }
        }
        let gone = Set(sent.map(\.id))
        keep(unsent.filter { !gone.contains($0.id) })
        publish(before)
    }

    private func fetch() async {
        guard let store else { return }
        let before = entries
        do {
            remote = try await store.entries()
            lastError = nil
            let known = Set(remote.map(\.id))
            keep(unsent.filter { !known.contains($0.id) })
        } catch {
            lastError = String(describing: error)
        }
        publish(before)
    }
}
