import Foundation
import GlowlineHealthKit
import Observation
import UIKit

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
    static let quietGap: TimeInterval = 60

    private let reader = HealthReader()
    private let defaults = UserDefaults.standard
    private let containerID = GlowlineCloud.containerID()
    private var started = false
    private var running: Task<Void, Never>?
    private var lastAttempt: Date?

    var onboarded: Bool
    var health: HealthState = .notAsked
    var cloud: CloudAccountState = .unknown
    var snapshot: HealthSnapshot?
    var lastSync: Date?
    var syncing = false
    var problem: String?
    var share: ShareSettings

    private init() {
        onboarded = defaults.bool(forKey: "onboarded")
        lastSync = defaults.object(forKey: "lastSync") as? Date
        share = ShareSettings(stored: defaults.stringArray(forKey: "shared"))
        if !HealthReader.available { health = .unavailable }
    }

    var configured: Bool {
        containerID != nil
    }

    func begin() {
        guard onboarded, !started, HealthReader.available else { return }
        started = true
        watch()
        Task { await sync() }
    }

    private func watch() {
        reader.observe(share) { [weak self] in
            await self?.sync(quiet: true)
        }
    }

    func grant() async {
        guard HealthReader.available else {
            health = .unavailable
            return
        }
        do {
            try await reader.requestAccess(for: share)
        } catch {
            problem = "Health access could not be requested. \(error.localizedDescription)"
        }
        onboarded = true
        defaults.set(true, forKey: "onboarded")
        begin()
    }

    func setShared(_ metric: HealthMetric, _ on: Bool) async {
        guard share.has(metric) != on else { return }
        share.set(metric, on)
        defaults.set(share.stored, forKey: "shared")
        if on, metric.fromHealth, HealthReader.available {
            var one = ShareSettings(enabled: [])
            one.set(metric, true)
            do {
                try await reader.requestAccess(for: one)
            } catch {
                problem = "Health access could not be requested. \(error.localizedDescription)"
            }
        }
        if started { watch() }
        await sync()
    }

    func sync(quiet: Bool = false) async {
        if let running {
            await running.value
            return
        }
        if quiet, let lastAttempt, Date().timeIntervalSince(lastAttempt) < Self.quietGap { return }
        lastAttempt = Date()
        let task = Task { await runSync() }
        running = task
        await task.value
        running = nil
    }

    private func phone(into s: inout HealthSnapshot) {
        guard share.has(.battery) else { return }
        let device = UIDevice.current
        device.isBatteryMonitoringEnabled = true
        let level = device.batteryLevel
        if level >= 0 {
            s.batteryPercent = Int((level * 100).rounded())
            s.charging = device.batteryState == .charging || device.batteryState == .full
        }
        s.lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
    }

    private func runSync() async {
        guard HealthReader.available else {
            health = .unavailable
            return
        }
        syncing = true
        defer { syncing = false }
        var current: HealthSnapshot
        do {
            current = try await reader.today(share: share)
        } catch {
            health = .noData
            problem = "Health data could not be read. \(error.localizedDescription)"
            return
        }
        phone(into: &current)
        let stored = share.stored
        current.shared = stored.isEmpty ? ["none"] : stored
        snapshot = current
        let activity = share.has(.steps) || share.has(.energy) || share.has(.distance)
        let empty = current.steps == 0 && current.activeEnergyKcal == 0 && current.distanceMeters == 0 && current.lastMovementAt == nil
        health = activity && empty ? .noData : .ready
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
            await HistoryModel.shared.sync(share: share)
        } catch {
            problem = "Saving to iCloud failed. \(error.localizedDescription)"
        }
    }
}
