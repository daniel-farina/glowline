import AppKit
import Combine
import GlowlineCore
import GlowlineHealthKit
import GlowlineHealthReceiver

struct StateChartData: Equatable {
    var transitions: [SeriesPoint]
    var states: [String]
    var seenAt: Date?
    var since: Date?
    var calendar: Calendar
}

struct ChartSeries {
    var nature: Nature
    var history: MetricHistory?
    var state: StateChartData?
    var display: HistoryDisplay
    var fromPhone: Bool
    var since: Date?
    var currentValue: Double?
}

final class HistoryKeeper: ObservableObject {
    static let shared = HistoryKeeper()
    static let sampleEvery: TimeInterval = 60
    static let flushEvery: TimeInterval = 300
    static let phoneEvery: TimeInterval = 1800

    @Published private(set) var prefs = HistoryPrefs()
    @Published private(set) var phoneCount = 0
    @Published private(set) var localCount = 0

    private var book = LocalHistoryBook()
    private var feed: HistoryFeed?
    private var phone: [String: MetricHistory] = [:]
    private var phoneFetched: Date?
    private var phoneFailed = false
    private var lastSample = Date.distantPast
    private var lastFlush = Date()
    private var lastPhone = Date.distantPast
    private var started = false
    var onPhoneChange: (() -> Void)?

    private var home: URL { URL(fileURLWithPath: Paths.home, isDirectory: true) }
    private var prefsFile: URL { home.appendingPathComponent("history.json") }
    private var folder: URL { home.appendingPathComponent("history", isDirectory: true) }
    private var localFolder: URL { folder.appendingPathComponent("local", isDirectory: true) }
    private var phoneFolder: URL { folder.appendingPathComponent("phone", isDirectory: true) }

    static var testFolder: String? {
        guard let p = ProcessInfo.processInfo.environment["GLOWLINE_HISTORY_DIR"], !p.isEmpty else { return nil }
        return p
    }

    func start() {
        guard !started else { return }
        started = true
        if let data = try? Data(contentsOf: prefsFile), let p = HistoryPrefs.decode(data) { prefs = p }
        let files = (try? FileManager.default.contentsOfDirectory(at: localFolder, includingPropertiesForKeys: nil)) ?? []
        for url in files where url.pathExtension == "json" {
            if let data = try? Data(contentsOf: url), let s = try? JSONDecoder().decode(LocalSeries.self, from: data) { book.load(s) }
        }
        localCount = book.totals.series
        let store: HistoryStore?
        if let path = HistoryKeeper.testFolder {
            store = FileHistoryStore(folder: URL(fileURLWithPath: path, isDirectory: true))
        } else if let id = HealthBridge.container {
            store = CloudHistoryStore(containerID: id)
        } else {
            store = nil
        }
        if let store {
            let f = HistoryFeed(store: store, folder: phoneFolder)
            feed = f
            Task { [weak self] in
                var found: [String: MetricHistory] = [:]
                for m in await f.available() {
                    if let h = await f.history(m) { found[m] = h }
                }
                let ready = found
                DispatchQueue.main.async { self?.adopt(ready, fetched: nil, failed: false) }
            }
        }
    }

    private func adopt(_ found: [String: MetricHistory], fetched: Date?, failed: Bool) {
        let changed = found != phone
        phone = found
        phoneCount = found.count
        if let fetched { phoneFetched = fetched }
        phoneFailed = failed
        if changed { onPhoneChange?() }
    }

    func refreshPhone(force: Bool = false) {
        guard let f = feed, prefs.keep else { return }
        lastPhone = Date()
        Task { [weak self] in
            await f.refresh(force: force)
            var found: [String: MetricHistory] = [:]
            for m in await f.available() {
                if let h = await f.history(m) { found[m] = h }
            }
            let status = await f.status()
            let ready = found
            DispatchQueue.main.async { self?.adopt(ready, fetched: status.fetchedAt, failed: status.failed) }
        }
    }

    private func savePrefs() {
        try? FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
        try? prefs.data.write(to: prefsFile, options: [.atomic])
    }

    func setKeep(_ on: Bool) {
        guard prefs.keep != on else { return }
        prefs.keep = on
        savePrefs()
        if on { refreshPhone(force: true) }
    }

    func setChart(source: String, id: String, on: Bool) {
        prefs.setChart(source, id, on)
        savePrefs()
    }

    func chartOn(_ p: Pill) -> Bool {
        prefs.keep && prefs.chartOn(p.source, p.id)
    }

    func note(_ d: DataPill, now: Date = Date()) {
        guard started, prefs.keep, d.ttl == nil, !Engine.exempt(d.source), let v = d.value else { return }
        guard Nature.of(source: d.source, id: d.id, metric: d.metric, goal: d.goal, declared: d.nature) == .state else { return }
        book.record(source: d.source, id: d.id, metric: d.metric, value: v, unit: d.unit, label: d.label, goal: d.goal,
                    nature: d.nature, states: d.states, at: now, calendar: Calendar.current)
        let n = book.totals.series
        if n != localCount { localCount = n }
    }

    func tick(_ pills: () -> [Pill], healthOn: Bool, now: Date = Date()) {
        guard started, prefs.keep else { return }
        if now.timeIntervalSince(lastSample) >= HistoryKeeper.sampleEvery {
            lastSample = now
            let calendar = Calendar.current
            for p in pills() where p.expires == nil && !Engine.exempt(p.source) {
                guard let v = p.value else { continue }
                book.record(source: p.source, id: p.id, metric: p.metric, value: v, unit: p.unit, label: p.label, goal: p.goal,
                            nature: p.nature, states: p.states, at: now, calendar: calendar)
            }
            let n = book.totals.series
            if n != localCount { localCount = n }
        }
        if now.timeIntervalSince(lastFlush) >= HistoryKeeper.flushEvery { flush() }
        if healthOn, now.timeIntervalSince(lastPhone) >= HistoryKeeper.phoneEvery { refreshPhone() }
    }

    func flush() {
        lastFlush = Date()
        let dirty = book.takeDirty()
        guard !dirty.isEmpty else { return }
        try? FileManager.default.createDirectory(at: localFolder, withIntermediateDirectories: true)
        let e = JSONEncoder()
        for s in dirty {
            guard let data = try? e.encode(s) else { continue }
            try? data.write(to: localFolder.appendingPathComponent(LocalHistoryBook.fileName(LocalHistoryBook.key(s.source, s.id))), options: [.atomic])
        }
    }

    func clear() {
        book.clear()
        try? FileManager.default.removeItem(at: folder)
        phone = [:]
        phoneCount = 0
        localCount = 0
        phoneFetched = nil
        lastSample = .distantPast
        if let f = feed { Task { await f.clear() } }
        onPhoneChange?()
    }

    func has(_ p: Pill) -> Bool {
        if p.source == HealthStatus.source, phone[p.metric ?? p.id]?.hasData == true { return true }
        return book.has(p.source, p.id)
    }

    func series(for p: Pill, now: Date = Date()) -> ChartSeries? {
        let metric = p.metric ?? p.id
        let nature = Nature.of(source: p.source, id: p.id, metric: metric, goal: p.goal, declared: p.nature)
        let calendar = Calendar.current
        if nature == .state {
            let names = Nature.states(source: p.source, id: p.id, declared: p.states) ?? book.get(p.source, p.id)?.states ?? ["OFF", "ON"]
            if var s = book.get(p.source, p.id) {
                if s.kind != .state { s.migrateToState() }
                let resolved = s.states ?? names
                let list = s.transitions ?? []
                if !list.isEmpty {
                    let data = StateChartData(transitions: list, states: resolved, seenAt: s.seenAt ?? now, since: s.since, calendar: calendar)
                    return ChartSeries(nature: .state, history: nil, state: data, display: HistoryDisplay(scale: 1, unit: "", decimals: 0),
                                       fromPhone: false, since: s.since, currentValue: p.value)
                }
            }
            if let v = p.value, v.isFinite {
                let point = SeriesPoint(t: Int(now.timeIntervalSince1970), v: Double(Int(v.rounded())))
                let data = StateChartData(transitions: [point], states: names, seenAt: now, since: now, calendar: calendar)
                return ChartSeries(nature: .state, history: nil, state: data, display: HistoryDisplay(scale: 1, unit: "", decimals: 0),
                                   fromPhone: false, since: now, currentValue: v)
            }
            return nil
        }
        if p.source == HealthStatus.source, var h = phone[metric], h.hasData {
            let display = HistoryDisplay.of(metric: metric, unit: h.unit, locale: metric == WaterAmount.metric ? WaterUnit.locale() : .current)
            if h.style == .sum, metric != HealthMetric.workouts.rawValue, let v = p.value, display.scale > 0 {
                let i = h.index(of: now)
                if i >= 0 && i < MetricHistory.dayLimit {
                    if i >= h.daily.count { h.daily += Array(repeating: nil, count: i - h.daily.count + 1) }
                    h.daily[i] = max(h.daily[i] ?? 0, v / display.scale)
                }
            }
            return ChartSeries(nature: h.style == .sum ? .quantity : .gauge, history: h, state: nil, display: display,
                               fromPhone: true, since: nil, currentValue: p.value)
        }
        guard let s = book.get(p.source, p.id), let c = s.chart(now: now, calendar: calendar) else { return nil }
        let unit = s.unit.isEmpty ? (p.unit ?? "") : s.unit
        let h = MetricHistory(metric: metric, style: c.kind == .total ? .sum : .range, unit: unit, timeZone: calendar.timeZone.identifier,
                              firstDay: MetricHistory.dayName(c.firstDay, calendar: calendar), daily: c.daily, dailyLow: c.dailyLow, dailyHigh: c.dailyHigh,
                              hourlyStart: c.hourlyStart, hourly: c.hourly, hourlyLow: c.hourlyLow, hourlyHigh: c.hourlyHigh, updatedAt: now)
        let top = c.daily.compactMap { $0 }.map(abs).max() ?? 0
        return ChartSeries(nature: c.kind == .total ? .quantity : .gauge, history: h, state: nil,
                           display: HistoryDisplay(scale: 1, unit: unit, decimals: top < 20 ? 1 : 0),
                           fromPhone: false, since: s.since, currentValue: p.value)
    }

    func status() -> [String: Any] {
        let totals = book.totals
        var bytes = 0
        if let all = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: [.fileSizeKey]) {
            for case let url as URL in all {
                bytes += (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
            }
        }
        var o: [String: Any] = [
            "ok": true, "keep": prefs.keep, "localSeries": totals.series, "localPoints": totals.points, "phoneSeries": phone.count,
            "bytes": bytes, "chartsOff": prefs.noChart, "folder": folder.path,
            "phone": feed == nil ? "not available in this build" : (phoneFailed ? "last fetch failed" : (phone.isEmpty ? "nothing shared yet" : "ready")),
        ]
        if let at = phoneFetched { o["phoneFetchedSecondsAgo"] = Int(Date().timeIntervalSince(at)) }
        return o
    }

    func handle(_ line: String) -> String? {
        guard line.contains("\"history\""), let data = line.data(using: .utf8),
              let o = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any], o["op"] as? String == "history" else { return nil }
        switch o["action"] as? String ?? "status" {
        case "status":
            return encode(status())
        case "clear":
            clear()
            return encode(status())
        case "keep":
            guard let on = o["on"] as? Bool else { return encode(["ok": false, "error": "keep needs on: true or false"]) }
            setKeep(on)
            return encode(status())
        case "refresh":
            refreshPhone(force: true)
            return encode(status())
        default:
            return encode(["ok": false, "error": "unknown history action, expected one of: status, clear, keep, refresh"])
        }
    }
}
