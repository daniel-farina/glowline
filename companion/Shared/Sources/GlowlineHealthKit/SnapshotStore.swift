import CloudKit
import Foundation

public protocol SnapshotStore: Sendable {
    func load() async throws -> HealthSnapshot?
    func save(_ snapshot: HealthSnapshot) async throws
}

public actor MemorySnapshotStore: SnapshotStore {
    private var value: HealthSnapshot?
    private var failure: Error?
    public private(set) var saveCount = 0
    public private(set) var loadCount = 0

    public init(_ value: HealthSnapshot? = nil) {
        self.value = value
    }

    public func set(_ snapshot: HealthSnapshot?) {
        value = snapshot
    }

    public func fail(with error: Error?) {
        failure = error
    }

    public func load() async throws -> HealthSnapshot? {
        loadCount += 1
        if let failure { throw failure }
        return value
    }

    public func save(_ snapshot: HealthSnapshot) async throws {
        if let failure { throw failure }
        saveCount += 1
        value = snapshot
    }
}

public enum CloudAccountState: Equatable, Sendable {
    case available
    case signedOut
    case restricted
    case unknown

    public init(_ status: CKAccountStatus) {
        switch status {
        case .available: self = .available
        case .noAccount: self = .signedOut
        case .restricted: self = .restricted
        default: self = .unknown
        }
    }
}

public struct CloudSnapshotStore: SnapshotStore {
    private let containerID: String

    public init(containerID: String) {
        self.containerID = containerID
    }

    private var container: CKContainer {
        CKContainer(identifier: containerID)
    }

    private var database: CKDatabase {
        container.privateCloudDatabase
    }

    public func accountState() async -> CloudAccountState {
        do {
            return CloudAccountState(try await container.accountStatus())
        } catch {
            return .unknown
        }
    }

    public func load() async throws -> HealthSnapshot? {
        do {
            let record = try await database.record(for: GlowlineCloud.recordID)
            return HealthSnapshot(record: record)
        } catch let error as CKError where error.code == .unknownItem {
            return nil
        }
    }

    public func save(_ snapshot: HealthSnapshot) async throws {
        _ = try await database.modifyRecords(
            saving: [snapshot.makeRecord()],
            deleting: [],
            savePolicy: .allKeys,
            atomically: true
        )
    }

    public func ensureSubscription() async throws {
        let subscription = CKDatabaseSubscription(subscriptionID: GlowlineCloud.subscriptionID)
        let info = CKSubscription.NotificationInfo()
        info.shouldSendContentAvailable = true
        subscription.notificationInfo = info
        _ = try await database.modifySubscriptions(saving: [subscription], deleting: [])
        await watch(GlowlineCloud.recordType, id: GlowlineCloud.snapshotQuerySubscriptionID)
        await watch(GlowlineCloud.inboxRecordType, id: GlowlineCloud.inboxSubscriptionID)
    }

    private func watch(_ recordType: String, id: String) async {
        let subscription = CKQuerySubscription(
            recordType: recordType,
            predicate: NSPredicate(value: true),
            subscriptionID: id,
            options: [.firesOnRecordCreation, .firesOnRecordUpdate]
        )
        let info = CKSubscription.NotificationInfo()
        info.shouldSendContentAvailable = true
        subscription.notificationInfo = info
        _ = try? await database.modifySubscriptions(saving: [subscription], deleting: [])
    }
}
