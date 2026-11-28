import Foundation
import GlowlineHealthKit

public struct FileHistoryStore: HistoryStore {
    public let folder: URL

    public init(folder: URL) {
        self.folder = folder
    }

    private func read(_ metric: String) -> MetricHistory? {
        for ext in ["bin", "json"] {
            let url = folder.appendingPathComponent(metric + "." + ext)
            if let data = try? Data(contentsOf: url), let h = try? HistoryCoding.decode(data) { return h }
        }
        return nil
    }

    public func load(_ metrics: [String]) async throws -> [MetricHistory] {
        metrics.compactMap(read)
    }

    public func save(_ history: MetricHistory) async throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try HistoryCoding.encode(history).write(to: folder.appendingPathComponent(history.metric + ".bin"), options: [.atomic])
    }

    public func delete(_ metrics: [String]) async throws {
        for m in metrics {
            for ext in ["bin", "json"] { try? FileManager.default.removeItem(at: folder.appendingPathComponent(m + "." + ext)) }
        }
    }
}

public struct HistoryFeedStatus: Equatable, Sendable {
    public var metrics: Int
    public var bytes: Int
    public var fetchedAt: Date?
    public var failed: Bool
}

public actor HistoryFeed {
    public static let freshFor: TimeInterval = 30 * 60

    private let store: HistoryStore
    private let cache: FileHistoryStore
    private let metrics: [String]
    private var items: [String: MetricHistory] = [:]
    private var loaded = false
    private var fetchedAt: Date?
    private var failed = false
    private var running: Task<Bool, Never>?

    public init(store: HistoryStore, folder: URL, metrics: [String] = HistoryCloud.metrics) {
        self.store = store
        cache = FileHistoryStore(folder: folder)
        self.metrics = metrics
    }

    private func warm() async {
        guard !loaded else { return }
        loaded = true
        for h in (try? await cache.load(metrics)) ?? [] { items[h.metric] = h }
    }

    public func history(_ metric: String) async -> MetricHistory? {
        await warm()
        return items[metric]
    }

    public func available() async -> [String] {
        await warm()
        return metrics.filter { items[$0]?.hasData == true }
    }

    public static func due(last: Date?, now: Date, force: Bool) -> Bool {
        guard let last, !force else { return true }
        return now.timeIntervalSince(last) >= freshFor
    }

    @discardableResult
    public func refresh(now: Date = Date(), force: Bool = false) async -> Bool {
        await warm()
        if let running { return await running.value }
        guard HistoryFeed.due(last: fetchedAt, now: now, force: force) else { return false }
        let task = Task { await fetch(now: now) }
        running = task
        let changed = await task.value
        running = nil
        return changed
    }

    private func fetch(now: Date) async -> Bool {
        do {
            let found = try await store.load(metrics)
            fetchedAt = now
            failed = false
            var changed = false
            let seen = Set(found.map(\.metric))
            for h in found where items[h.metric] != h {
                items[h.metric] = h
                try? await cache.save(h)
                changed = true
            }
            let gone = items.keys.filter { !seen.contains($0) }
            if !gone.isEmpty {
                for m in gone { items[m] = nil }
                try? await cache.delete(gone)
                changed = true
            }
            return changed
        } catch {
            failed = true
            return false
        }
    }

    public func clear() async {
        items = [:]
        fetchedAt = nil
        loaded = true
        try? await cache.delete(metrics)
    }

    public func status() async -> HistoryFeedStatus {
        await warm()
        var bytes = 0
        for m in items.keys {
            let url = cache.folder.appendingPathComponent(m + ".bin")
            bytes += ((try? FileManager.default.attributesOfItem(atPath: url.path))?[.size] as? NSNumber)?.intValue ?? 0
        }
        return HistoryFeedStatus(metrics: items.count, bytes: bytes, fetchedAt: fetchedAt, failed: failed)
    }
}
