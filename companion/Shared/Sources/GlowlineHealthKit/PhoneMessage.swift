import CloudKit
import Foundation

public enum MessageKind: String, CaseIterable, Codable, Sendable {
    case info
    case working
    case needs
    case blocked
    case critical
    case done
}

public struct PhoneMessage: Codable, Equatable, Sendable {
    public static let maxText = 80
    public static let defaultSeconds = 15
    public static let maxSeconds = 3600

    public var id: String
    public var text: String
    public var kind: MessageKind
    public var seconds: Int
    public var createdAt: Date

    public init(id: String = UUID().uuidString, text: String, kind: MessageKind = .info, seconds: Int? = nil, createdAt: Date) {
        self.id = id
        self.text = String(text.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "\n", with: " ").prefix(Self.maxText))
        self.kind = kind
        self.seconds = min(Self.maxSeconds, max(1, seconds ?? Self.defaultSeconds))
        self.createdAt = createdAt
    }
}

public enum Inbox {
    public static let capacity = 20
    public static let lifetime: TimeInterval = 24 * 3600

    public static func encode(_ messages: [PhoneMessage]) -> [String] {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .millisecondsSince1970
        encoder.outputFormatting = [.sortedKeys]
        return messages.compactMap { m in
            (try? encoder.encode(m)).flatMap { String(data: $0, encoding: .utf8) }
        }
    }

    public static func decode(_ items: [String]) -> [PhoneMessage] {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .millisecondsSince1970
        return items.compactMap { item in
            item.data(using: .utf8).flatMap { try? decoder.decode(PhoneMessage.self, from: $0) }
        }
    }

    public static func pruned(_ messages: [PhoneMessage], now: Date) -> [PhoneMessage] {
        let fresh = messages.filter { now.timeIntervalSince($0.createdAt) < lifetime }
        let ordered = fresh.sorted { $0.createdAt < $1.createdAt }
        return Array(ordered.suffix(capacity))
    }

    public static func appending(_ message: PhoneMessage, to messages: [PhoneMessage], now: Date) -> [PhoneMessage] {
        pruned(messages.filter { $0.id != message.id } + [message], now: now)
    }

    public static func removing(_ ids: Set<String>, from messages: [PhoneMessage], now: Date) -> [PhoneMessage] {
        pruned(messages.filter { !ids.contains($0.id) }, now: now)
    }
}

public protocol MessageStore: Sendable {
    func pending() async throws -> [PhoneMessage]
    func send(_ message: PhoneMessage) async throws
    func remove(_ ids: Set<String>) async throws
}

public actor MemoryMessageStore: MessageStore {
    private var items: [PhoneMessage]
    private var failure: Error?
    private let clock: @Sendable () -> Date
    public private(set) var removeCount = 0

    public init(_ items: [PhoneMessage] = [], clock: @escaping @Sendable () -> Date = { Date() }) {
        self.items = items
        self.clock = clock
    }

    public func fail(with error: Error?) {
        failure = error
    }

    public func all() -> [PhoneMessage] {
        items
    }

    public func set(_ messages: [PhoneMessage]) {
        items = messages
    }

    public func pending() async throws -> [PhoneMessage] {
        if let failure { throw failure }
        return items
    }

    public func send(_ message: PhoneMessage) async throws {
        if let failure { throw failure }
        items = Inbox.appending(message, to: items, now: clock())
    }

    public func remove(_ ids: Set<String>) async throws {
        if let failure { throw failure }
        removeCount += 1
        items = Inbox.removing(ids, from: items, now: clock())
    }
}

public struct CloudMessageStore: MessageStore {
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
            return try await database.record(for: GlowlineCloud.inboxRecordID)
        } catch let error as CKError where error.code == .unknownItem {
            return nil
        }
    }

    public static func messages(in record: CKRecord?) -> [PhoneMessage] {
        Inbox.decode(record?[itemsField] as? [String] ?? [])
    }

    public static func write(_ messages: [PhoneMessage], to record: CKRecord, now: Date) {
        let items = Inbox.encode(messages)
        record[itemsField] = items.isEmpty ? nil : items as NSArray
        record[updatedField] = now as NSDate
    }

    public func pending() async throws -> [PhoneMessage] {
        Self.messages(in: try await current())
    }

    private func change(_ edit: @Sendable ([PhoneMessage], Date) -> [PhoneMessage]?) async throws {
        var last: Error?
        for _ in 0..<4 {
            let now = Date()
            let existing = try await current()
            let before = Self.messages(in: existing)
            guard let after = edit(before, now) else { return }
            let record = existing ?? CKRecord(recordType: GlowlineCloud.inboxRecordType, recordID: GlowlineCloud.inboxRecordID)
            Self.write(after, to: record, now: now)
            do {
                let result = try await database.modifyRecords(saving: [record], deleting: [], savePolicy: .ifServerRecordUnchanged, atomically: true)
                if case .failure(let error)? = result.saveResults[record.recordID] { throw error }
                return
            } catch let error as CKError where error.code == .serverRecordChanged || error.code == .partialFailure {
                last = error
                continue
            }
        }
        if let last { throw last }
    }

    public func send(_ message: PhoneMessage) async throws {
        try await change { before, now in
            Inbox.appending(message, to: before, now: now)
        }
    }

    public func remove(_ ids: Set<String>) async throws {
        guard !ids.isEmpty else { return }
        try await change { before, now in
            let after = Inbox.removing(ids, from: before, now: now)
            return after == before ? nil : after
        }
    }
}
