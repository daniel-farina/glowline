import Foundation
import GlowlineHealthKit
import Observation
import SwiftUI

@MainActor
@Observable
final class HistoryModel {
    static let shared = HistoryModel()
    static let quietGap: TimeInterval = 15 * 60

    private let exporter = HistoryExporter()
    private let defaults = UserDefaults.standard
    private var running: Task<Void, Never>?
    private var lastRun: Date?

    var enabled: Bool
    var exporting = false
    var progress: String?
    var lastExport: Date?
    var problem: String?
    var bytes: Int

    private init() {
        enabled = defaults.bool(forKey: "historyShared")
        lastExport = defaults.object(forKey: "historyExported") as? Date
        bytes = defaults.integer(forKey: "historyBytes")
    }

    private var folder: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("History", isDirectory: true)
        try? FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        return base
    }

    private func file(_ metric: String) -> URL {
        folder.appendingPathComponent(metric + ".bin")
    }

    private func cached(_ metric: String) -> MetricHistory? {
        guard let data = try? Data(contentsOf: file(metric)) else { return nil }
        return try? HistoryCoding.decode(data)
    }

    private func wanted(_ share: ShareSettings) -> [HealthMetric] {
        HealthMetric.allCases.filter { $0.fromHealth && share.has($0) }
    }

    func set(_ on: Bool, share: ShareSettings) async {
        guard on != enabled else { return }
        enabled = on
        defaults.set(on, forKey: "historyShared")
        if on {
            await sync(share: share, force: true)
        } else {
            await running?.value
            await remove(HistoryCloud.metrics)
            lastExport = nil
            bytes = 0
            progress = nil
            defaults.removeObject(forKey: "historyExported")
            defaults.set(0, forKey: "historyBytes")
        }
    }

    private func remove(_ metrics: [String]) async {
        for m in metrics { try? FileManager.default.removeItem(at: file(m)) }
        guard let id = GlowlineCloud.containerID() else { return }
        do {
            try await CloudHistoryStore(containerID: id).delete(metrics)
            problem = nil
        } catch {
            problem = "History could not be removed from iCloud. \(error.localizedDescription)"
        }
    }

    func sync(share: ShareSettings, force: Bool = false) async {
        guard enabled else { return }
        if let running {
            await running.value
            return
        }
        if !force, let lastRun, Date().timeIntervalSince(lastRun) < Self.quietGap { return }
        lastRun = Date()
        let task = Task { await run(share: share) }
        running = task
        await task.value
        running = nil
    }

    private func run(share: ShareSettings) async {
        guard let id = GlowlineCloud.containerID() else {
            problem = "This build has no iCloud container."
            return
        }
        let store = CloudHistoryStore(containerID: id)
        let metrics = wanted(share)
        exporting = true
        defer {
            exporting = false
            progress = nil
        }
        let dropped = HistoryCloud.metrics.filter { m in !metrics.contains { $0.rawValue == m } && FileManager.default.fileExists(atPath: file(m).path) }
        if !dropped.isEmpty { await remove(dropped) }
        var total = 0
        var failed: String?
        for (n, metric) in metrics.enumerated() {
            progress = "\(metric.title) (\(n + 1) of \(metrics.count))"
            let old = cached(metric.rawValue)
            do {
                guard let fresh = try await exporter.export(metric, cached: old) else { continue }
                var same = fresh
                if let old { same.updatedAt = old.updatedAt }
                let data = try HistoryCoding.encode(fresh)
                total += data.count
                if same == old { continue }
                try await store.save(fresh)
                try data.write(to: file(metric.rawValue), options: [.atomic])
            } catch {
                failed = "\(metric.title): \(error.localizedDescription)"
            }
        }
        bytes = total
        defaults.set(total, forKey: "historyBytes")
        if let failed {
            problem = "Some history could not be sent. \(failed)"
        } else {
            problem = nil
            lastExport = Date()
            defaults.set(lastExport, forKey: "historyExported")
        }
    }
}

struct HistorySection: View {
    @Environment(AppModel.self) private var model
    @State private var history = HistoryModel.shared

    var body: some View {
        Section {
            Toggle(isOn: Binding(
                get: { history.enabled },
                set: { on in Task { await history.set(on, share: model.share) } }
            )) {
                Label {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Share history")
                        Text("Daily totals for up to ten years and hourly values for two weeks, so your Mac can draw charts")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                } icon: {
                    Image(systemName: "chart.bar.xaxis")
                }
            }
            if history.enabled {
                if history.exporting {
                    HStack {
                        ProgressView()
                        Text(history.progress.map { "Preparing " + $0 } ?? "Preparing")
                            .foregroundStyle(.secondary)
                    }
                } else {
                    LabeledContent("Last sent", value: history.lastExport.map { $0.formatted(date: .abbreviated, time: .shortened) } ?? "Not yet")
                    if history.bytes > 0 {
                        LabeledContent("Size in iCloud", value: ByteCountFormatter.string(fromByteCount: Int64(history.bytes), countStyle: .file))
                    }
                }
                if let problem = history.problem {
                    Text(problem)
                        .font(.footnote)
                        .foregroundStyle(.orange)
                }
            }
        } header: {
            Text("History")
        } footer: {
            Text("Only the values switched on above are included. History goes to your own private iCloud and nowhere else. Turning this off deletes it from iCloud.")
        }
    }
}
