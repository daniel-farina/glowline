import Foundation
import GlowlineHealthKit
import Observation

enum HealthState: Equatable {
    case unavailable
    case notAsked
    case ready
    case noData
}

@MainActor
@Observable
final class AppModel {
    static let shared = AppModel()

    private let reader = HealthReader()
    private let defaults = UserDefaults.standard
    private let containerID = GlowlineCloud.containerID()
    private var started = false
    private var running: Task<Void, Never>?

    var onboarded: Bool
    var health: HealthState = .notAsked
    var cloud: CloudAccountState = .unknown
    var snapshot: HealthSnapshot?
    var lastSync: Date?
    var syncing = false
    var problem: String?

    private init() {
        onboarded = defaults.bool(forKey: "onboarded")
        lastSync = defaults.object(forKey: "lastSync") as? Date
        if !HealthReader.available { health = .unavailable }
    }

    var configured: Bool {
        containerID != nil
    }

    func begin() {
        guard onboarded, !started, HealthReader.available else { return }
        started = true
        reader.observe { [weak self] in
            await self?.sync()
        }
        Task { await sync() }
    }

    func grant() async {
        guard HealthReader.available else {
            health = .unavailable
            return
        }
        do {
            try await reader.requestAccess()
        } catch {
            problem = "Health access could not be requested. \(error.localizedDescription)"
        }
        onboarded = true
        defaults.set(true, forKey: "onboarded")
        begin()
    }

    func sync() async {
        if let running {
            await running.value
            return
        }
        let task = Task { await runSync() }
        running = task
        await task.value
        running = nil
    }

    private func runSync() async {
        guard HealthReader.available else {
            health = .unavailable
            return
        }
        syncing = true
        defer { syncing = false }
        let current: HealthSnapshot
        do {
            current = try await reader.today()
        } catch {
            health = .noData
            problem = "Health data could not be read. \(error.localizedDescription)"
            return
        }
        snapshot = current
        let empty = current.steps == 0 && current.activeEnergyKcal == 0 && current.distanceMeters == 0 && current.lastMovementAt == nil
        health = empty ? .noData : .ready
        guard let containerID else {
            problem = "This build has no iCloud container. Fill in Local.xcconfig and build again."
            return
        }
        let store = CloudSnapshotStore(containerID: containerID)
        cloud = await store.accountState()
        guard cloud == .available else {
            problem = nil
            return
        }
        do {
            try await store.save(current)
            lastSync = current.updatedAt
            defaults.set(current.updatedAt, forKey: "lastSync")
            problem = nil
        } catch {
            problem = "Saving to iCloud failed. \(error.localizedDescription)"
        }
    }
}
