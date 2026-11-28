import CloudKit
import Foundation

public enum IntakeKind: String, Codable, CaseIterable, Sendable {
    case water
}

public struct IntakeEntry: Codable, Equatable, Sendable {
    public static let maxMilliliters = 5000.0

    public var id: String
    public var kind: IntakeKind
    public var milliliters: Double
    public var at: Date
    public var doneAt: Date?

    public init(id: String = UUID().uuidString, kind: IntakeKind = .water, milliliters: Double, at: Date, doneAt: Date? = nil) {
        self.id = id
        self.kind = kind
        self.milliliters = min(Self.maxMilliliters, max(0, milliliters))
        self.at = at
        self.doneAt = doneAt
    }

    public var done: Bool {
        doneAt != nil
    }

    public var valid: Bool {
        milliliters > 0 && UUID(uuidString: id) != nil
    }
}

public enum IntakeQueue {
    public static let capacity = 50
    public static let doneLifetime: TimeInterval = 36 * 3600
    public static let pendingLifetime: TimeInterval = 7 * 86400

    public static func encode(_ entries: [IntakeEntry]) -> [String] {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .millisecondsSince1970
        encoder.outputFormatting = [.sortedKeys]
        return entries.compactMap { e in
            (try? encoder.encode(e)).flatMap { String(data: $0, encoding: .utf8) }
        }
    }

    public static func decode(_ items: [String]) -> [IntakeEntry] {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .millisecondsSince1970
        return items.compactMap { item in
            item.data(using: .utf8).flatMap { try? decoder.decode(IntakeEntry.self, from: $0) }
        }
    }

    public static func pruned(_ entries: [IntakeEntry], now: Date) -> [IntakeEntry] {
        let fresh = entries.filter { e in
            if let doneAt = e.doneAt { return now.timeIntervalSince(doneAt) < doneLifetime }
            return now.timeIntervalSince(e.at) < pendingLifetime
        }
        var ordered = fresh.sorted { ($0.at, $0.id) < ($1.at, $1.id) }
        while ordered.count > capacity {
            if let i = ordered.firstIndex(where: \.done) {
                ordered.remove(at: i)
            } else {
                ordered.removeFirst()
            }
        }
        return ordered
    }

    public static func appending(_ entry: IntakeEntry, to entries: [IntakeEntry], now: Date) -> [IntakeEntry] {
        guard entry.valid else { return pruned(entries, now: now) }
        if entries.contains(where: { $0.id == entry.id }) { return pruned(entries, now: now) }
        return pruned(entries + [entry], now: now)
    }

    public static func pending(_ entries: [IntakeEntry]) -> [IntakeEntry] {
        entries.filter { !$0.done && $0.valid }.sorted { ($0.at, $0.id) < ($1.at, $1.id) }
    }

    public static func lastUndoable(_ entries: [IntakeEntry], kind: IntakeKind = .water) -> IntakeEntry? {
        pending(entries).last { $0.kind == kind }
    }

    public static func removing(_ id: String, from entries: [IntakeEntry], now: Date) -> [IntakeEntry]? {
        guard let found = entries.first(where: { $0.id == id }), !found.done else { return nil }
        return pruned(entries.filter { $0.id != id }, now: now)
    }

    public static func marking(_ ids: Set<String>, in entries: [IntakeEntry], now: Date) -> [IntakeEntry] {
        pruned(entries.map { e in
            guard ids.contains(e.id), !e.done else { return e }
            var out = e
            out.doneAt = now
            return out
        }, now: now)
    }
}

public struct WaterTotal: Equatable, Sendable {
    public var milliliters: Double
    public var confirmed: Double
    public var waiting: Int
    public var stale: Bool

    public init(milliliters: Double, confirmed: Double, waiting: Int, stale: Bool) {
        self.milliliters = milliliters
        self.confirmed = confirmed
        self.waiting = waiting
        self.stale = stale
    }
}

public enum WaterMath {
    public static let staleAfter: TimeInterval = 24 * 3600
    public static let ouncesPerMilliliter = 1 / 29.5735

    public static func total(health: Double?, snapshotAt: Date?, dayStart: Date, entries: [IntakeEntry], now: Date) -> WaterTotal {
        let confirmed = max(0, health ?? 0)
        var extra = 0.0
        var waiting = 0
        var stale = false
        for e in entries where e.kind == .water && e.valid {
            if let doneAt = e.doneAt {
                let counted = snapshotAt.map { $0 >= doneAt } ?? false
                if !counted, e.at >= dayStart, e.at <= now.addingTimeInterval(300) { extra += e.milliliters }
                continue
            }
            if now.timeIntervalSince(e.at) >= staleAfter {
                stale = true
                continue
            }
            waiting += 1
            if e.at >= dayStart, e.at <= now.addingTimeInterval(300) { extra += e.milliliters }
        }
        return WaterTotal(milliliters: confirmed + extra, confirmed: confirmed, waiting: waiting, stale: stale)
    }

    public static func text(milliliters: Double, locale: Locale = .current) -> (text: String, label: String) {
        if locale.measurementSystem == .us {
            let oz = milliliters * ouncesPerMilliliter
            return (PillFormat.whole(Int(oz.rounded()), locale: locale), "FL OZ WATER")
        }
        return (PillFormat.oneDecimal(milliliters / 1000, locale: locale), "L WATER")
    }

    public static func amount(milliliters: Double, locale: Locale = .current) -> String {
        if locale.measurementSystem == .us {
            let oz = milliliters * ouncesPerMilliliter
            return "\(PillFormat.whole(Int(oz.rounded()), locale: locale)) fl oz"
        }
        return "\(PillFormat.whole(Int(milliliters.rounded()), locale: locale)) ml"
    }
}

public protocol IntakeStore: Sendable {
    func entries() async throws -> [IntakeEntry]
    func add(_ entry: IntakeEntry) async throws
    func undo(_ id: String) async throws -> Bool
    func markDone(_ ids: Set<String>) async throws
}

public actor MemoryIntakeStore: IntakeStore {
    private var items: [IntakeEntry]
    private var failure: Error?
    private let clock: @Sendable () -> Date
    public private(set) var writes = 0

    public init(_ items: [IntakeEntry] = [], clock: @escaping @Sendable () -> Date = { Date() }) {
        self.items = items
        self.clock = clock
    }

    public func fail(with error: Error?) {
        failure = error
    }

    public func all() -> [IntakeEntry] {
        items
    }

    public func entries() async throws -> [IntakeEntry] {
        if let failure { throw failure }
        return items
    }

    public func add(_ entry: IntakeEntry) async throws {
        if let failure { throw failure }
        writes += 1
        items = IntakeQueue.appending(entry, to: items, now: clock())
    }

    public func undo(_ id: String) async throws -> Bool {
        if let failure { throw failure }
        guard let after = IntakeQueue.removing(id, from: items, now: clock()) else { return false }
        writes += 1
        items = after
        return true
    }

    public func markDone(_ ids: Set<String>) async throws {
        if let failure { throw failure }
        writes += 1
        items = IntakeQueue.marking(ids, in: items, now: clock())
    }
}

public struct CloudIntakeStore: IntakeStore {
    public static let itemsField = "items"
    public static let updatedField = "updatedAt"
    private let containerID: String

    public init(containerID: String) {
        self.containerID = containerID
    }

    private var database: CKDatabase {
        CKContainer(identifier: containerID).privateCloudDatabase
    }

    private func current() async throws -> CKRecord? {
        do {
            return try await database.record(for: GlowlineCloud.requestsRecordID)
        } catch let error as CKError where error.code == .unknownItem {
            return nil
        }
    }

    public static func entries(in record: CKRecord?) -> [IntakeEntry] {
        IntakeQueue.decode(record?[itemsField] as? [String] ?? [])
    }

    public static func write(_ entries: [IntakeEntry], to record: CKRecord, now: Date) {
        let items = IntakeQueue.encode(entries)
        record[itemsField] = items.isEmpty ? nil : items as NSArray
        record[updatedField] = now as NSDate
    }

    public func entries() async throws -> [IntakeEntry] {
        Self.entries(in: try await current())
    }

    @discardableResult
    private func change(create: Bool = true, _ edit: @Sendable ([IntakeEntry], Date) -> [IntakeEntry]?) async throws -> Bool {
        var last: Error?
        for _ in 0..<4 {
            let now = Date()
            let existing = try await current()
            if existing == nil && !create { return false }
            let before = Self.entries(in: existing)
            guard let after = edit(before, now) else { return false }
            let record = existing ?? CKRecord(recordType: GlowlineCloud.requestsRecordType, recordID: GlowlineCloud.requestsRecordID)
            Self.write(after, to: record, now: now)
            do {
                let result = try await database.modifyRecords(saving: [record], deleting: [], savePolicy: .ifServerRecordUnchanged, atomically: true)
                if case .failure(let error)? = result.saveResults[record.recordID] { throw error }
                return true
            } catch let error as CKError where error.code == .serverRecordChanged || error.code == .partialFailure {
                last = error
                continue
            }
        }
        if let last { throw last }
        return false
    }

    public func add(_ entry: IntakeEntry) async throws {
        try await change { before, now in
            if before.contains(where: { $0.id == entry.id }) { return nil }
            return IntakeQueue.appending(entry, to: before, now: now)
        }
    }

    public func undo(_ id: String) async throws -> Bool {
        try await change(create: false) { before, now in
            IntakeQueue.removing(id, from: before, now: now)
        }
    }

    public func markDone(_ ids: Set<String>) async throws {
        guard !ids.isEmpty else { return }
        try await change(create: false) { before, now in
            let after = IntakeQueue.marking(ids, in: before, now: now)
            return after == before ? nil : after
        }
    }

    public func prepare() async throws {
        if try await current() != nil { return }
        try await change { before, _ in before }
    }

    public func ensureSubscription() async throws {
        let subscription = CKQuerySubscription(
            recordType: GlowlineCloud.requestsRecordType,
            predicate: NSPredicate(value: true),
            subscriptionID: GlowlineCloud.requestsSubscriptionID,
            options: [.firesOnRecordCreation, .firesOnRecordUpdate]
        )
        let info = CKSubscription.NotificationInfo()
        info.shouldSendContentAvailable = true
        subscription.notificationInfo = info
        _ = try await database.modifySubscriptions(saving: [subscription], deleting: [])
    }
}
