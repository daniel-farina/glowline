import AppKit
import GlowlineCore
import GlowlineHealthKit
import SwiftUI

enum ChartPreview {
    static func noise(_ i: Int, _ salt: Int) -> Double {
        var x = UInt64(truncatingIfNeeded: i &* 2654435761 &+ salt &* 40503)
        x ^= x >> 13
        x = x &* 0x9E3779B97F4A7C15
        x ^= x >> 29
        return Double(x % 10_000) / 10_000
    }

    static func calendar() -> Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC") ?? .current
        return c
    }

    static func sum(metric: String, unit: String, days: Int, base: Double, swing: Double, now: Date, hourly: Bool = true) -> MetricHistory {
        let c = calendar()
        let today = c.startOfDay(for: now)
        let first = c.date(byAdding: .day, value: -(days - 1), to: today) ?? today
        let daily: [Double?] = (0..<days).map { i in
            if noise(i, 7) < 0.03 { return nil }
            let season = sin(Double(i) / 58) * swing * 0.35
            let weekend = (i % 7 == 5 || i % 7 == 6) ? -swing * 0.3 : 0
            return max(0, base + season + weekend + (noise(i, 3) - 0.5) * swing)
        }
        var h = MetricHistory(metric: metric, style: .sum, unit: unit, timeZone: "UTC", firstDay: MetricHistory.dayName(first, calendar: c), daily: daily, updatedAt: now)
        if hourly {
            let start = HistoryBuild.hourStart(days: 14, now: now, calendar: c)
            let slots = Int(now.timeIntervalSince(start) / 3600) + 1
            h.hourlyStart = start
            h.hourly = (0..<slots).map { i in
                let hour = i % 24
                if hour < 7 || hour > 22 { return noise(i, 11) < 0.8 ? nil : base / 400 }
                let peak = (hour == 8 || hour == 13 || hour == 18) ? 2.4 : 1
                return base / 16 * peak * (0.4 + noise(i, 5))
            }
        }
        return h
    }

    static func band(metric: String, unit: String, days: Int, base: Double, now: Date) -> MetricHistory {
        let c = calendar()
        let today = c.startOfDay(for: now)
        let first = c.date(byAdding: .day, value: -(days - 1), to: today) ?? today
        var mid: [Double?] = []
        var low: [Double?] = []
        var high: [Double?] = []
        for i in 0..<days {
            let m = base + sin(Double(i) / 40) * 4 + (noise(i, 2) - 0.5) * 6
            mid.append(m)
            low.append(m - 9 - noise(i, 4) * 6)
            high.append(m + 28 + noise(i, 6) * 40)
        }
        var h = MetricHistory(metric: metric, style: .range, unit: unit, timeZone: "UTC", firstDay: MetricHistory.dayName(first, calendar: c), daily: mid,
                              dailyLow: low, dailyHigh: high, updatedAt: now)
        let start = HistoryBuild.hourStart(days: 14, now: now, calendar: c)
        let slots = Int(now.timeIntervalSince(start) / 3600) + 1
        h.hourlyStart = start
        h.hourly = (0..<slots).map { base + sin(Double($0 % 24) / 3.8) * 14 + noise($0, 9) * 8 }
        h.hourlyLow = h.hourly?.map { $0.map { $0 - 8 } }
        h.hourlyHigh = h.hourly?.map { $0.map { $0 + 22 } }
        return h
    }

    static func vpnTransitions(days: Int, now: Date, calendar c: Calendar) -> [SeriesPoint] {
        let today = c.startOfDay(for: now)
        let first = c.date(byAdding: .day, value: -(days - 1), to: today) ?? today
        var out: [SeriesPoint] = []
        var state = 1
        out.append(SeriesPoint(t: Int(first.timeIntervalSince1970), v: Double(state)))
        var cursor = first
        var step = 0
        while cursor < now {
            let hours = state == 1 ? (4 + Int(noise(step, 13) * 14)) : (1 + Int(noise(step, 17) * 5))
            cursor = cursor.addingTimeInterval(Double(hours) * 3600 + noise(step, 19) * 1800)
            if cursor >= now { break }
            state = state == 1 ? 0 : 1
            out.append(SeriesPoint(t: Int(cursor.timeIntervalSince1970), v: Double(state)))
            step += 1
        }
        if let last = out.last, last.v != 1 {
            out.append(SeriesPoint(t: Int(now.addingTimeInterval(-3600 * 3.5).timeIntervalSince1970), v: 1))
        }
        return out
    }

    static func networkTransitions(days: Int, now: Date, calendar c: Calendar) -> [SeriesPoint] {
        let today = c.startOfDay(for: now)
        let first = c.date(byAdding: .day, value: -(days - 1), to: today) ?? today
        var out: [SeriesPoint] = [SeriesPoint(t: Int(first.timeIntervalSince1970), v: 1)]
        var cursor = first
        var step = 0
        let choices = [1, 2, 1, 0, 1, 3]
        while cursor < now {
            cursor = cursor.addingTimeInterval(Double(2 + Int(noise(step, 23) * 6)) * 3600)
            if cursor >= now { break }
            let next = choices[step % choices.count]
            if out.last?.v != Double(next) {
                out.append(SeriesPoint(t: Int(cursor.timeIntervalSince1970), v: Double(next)))
            }
            step += 1
        }
        return out
    }

    @MainActor
    static func render(to folder: String) -> Int {
        let c = calendar()
        let now = c.date(from: DateComponents(year: 2031, month: 6, day: 18, hour: 16, minute: 20)) ?? Date()
        let out = URL(fileURLWithPath: folder, isDirectory: true)
        try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)

        var gauge = LocalSeries(source: "system", id: "cpu", kind: .gauge, unit: "%", label: "CPU")
        for m in stride(from: 0, to: 6 * 24 * 60, by: 10) {
            let at = now.addingTimeInterval(-Double(6 * 24 * 60 - m) * 60)
            gauge.record(18 + noise(m, 1) * 55 * (0.4 + noise(m / 180, 8)), at: at, calendar: c)
        }
        let cpuHistory = gauge.chart(now: now, calendar: c).map { g in
            MetricHistory(metric: "cpu", style: .range, unit: "%", timeZone: "UTC", firstDay: MetricHistory.dayName(g.firstDay, calendar: c), daily: g.daily,
                          dailyLow: g.dailyLow, dailyHigh: g.dailyHigh, hourlyStart: g.hourlyStart, hourly: g.hourly, hourlyLow: g.hourlyLow, hourlyHigh: g.hourlyHigh, updatedAt: now)
        }

        var sparse = LocalSeries(source: "health", id: "steps", kind: .total, unit: "steps", label: "STEPS")
        let sparseSince = now.addingTimeInterval(-2400)
        sparse.record(1240, at: sparseSince, calendar: c)
        sparse.record(1890, at: now, calendar: c)
        let sparseHistory = sparse.chart(now: now, calendar: c).map { g in
            MetricHistory(metric: "steps", style: .sum, unit: "steps", timeZone: "UTC", firstDay: MetricHistory.dayName(g.firstDay, calendar: c), daily: g.daily,
                          hourlyStart: g.hourlyStart, hourly: g.hourly, updatedAt: now)
        }

        let vpnList = vpnTransitions(days: 120, now: now, calendar: c)
        let vpnState = StateChartData(transitions: vpnList, states: ["OFF", "ON"], seenAt: now, since: Date(timeIntervalSince1970: TimeInterval(vpnList.first?.t ?? 0)), calendar: c)

        let netList = networkTransitions(days: 10, now: now, calendar: c)
        let netState = StateChartData(transitions: netList, states: NetworkReading.linkNames, seenAt: now, since: Date(timeIntervalSince1970: TimeInterval(netList.first?.t ?? 0)), calendar: c)

        let cases: [(String, [HistoryRange], ChartInput)] = [
            ("vpn", [.day, .week, .month, .year], ChartInput(
                title: "VPN", icon: .symbol(names: ["lock.shield.fill"], variable: nil),
                series: ChartSeries(nature: .state, history: nil, state: vpnState, display: HistoryDisplay(scale: 1, unit: "", decimals: 0), fromPhone: false, since: vpnState.since, currentValue: 1),
                goal: nil, note: "Recorded on this Mac while the pill is on the bar.", hint: nil, reduced: true, now: now)),
            ("network", [.day, .week], ChartInput(
                title: "Network", icon: .symbol(names: ["wifi"], variable: nil),
                series: ChartSeries(nature: .state, history: nil, state: netState, display: HistoryDisplay(scale: 1, unit: "", decimals: 0), fromPhone: false, since: netState.since, currentValue: 1),
                goal: nil, note: "Recorded on this Mac while the pill is on the bar.", hint: nil, reduced: true, now: now)),
            ("steps", [.day, .week, .month, .year], ChartInput(
                title: "Steps", icon: .symbol(names: ["figure.walk"], variable: nil), isHealth: true, missingPhoneHistory: false,
                series: ChartSeries(nature: .quantity, history: sum(metric: "steps", unit: "steps", days: 1500, base: 7800, swing: 5200, now: now),
                                    state: nil, display: HistoryDisplay(scale: 1, unit: "steps", decimals: 0), fromPhone: true, since: nil, currentValue: 8420),
                goal: 8000, note: "From your iPhone, last sent Jun 18, 2031 at 4:20 PM. Stays in your iCloud and on this Mac.", hint: nil, reduced: true, now: now)),
            ("cpu", [.day, .week], ChartInput(
                title: "CPU", icon: .symbol(names: ["cpu.fill", "cpu"], variable: nil),
                series: cpuHistory.map { ChartSeries(nature: .gauge, history: $0, state: nil, display: HistoryDisplay(scale: 1, unit: "%", decimals: 0), fromPhone: false, since: gauge.since, currentValue: 37) },
                goal: nil, note: "Recorded on this Mac while the pill is on the bar.", hint: nil, reduced: true, now: now)),
            ("sparse-cta", [.day], ChartInput(
                title: "Steps", icon: .symbol(names: ["figure.walk"], variable: nil), isHealth: true, missingPhoneHistory: true,
                series: sparseHistory.map { ChartSeries(nature: .quantity, history: $0, state: nil, display: HistoryDisplay(scale: 1, unit: "steps", decimals: 0), fromPhone: false, since: sparseSince, currentValue: 1890) },
                goal: 8000, note: "Showing what this Mac recorded so far.", hint: nil, reduced: true, now: now)),
            ("empty-cta", [.week], ChartInput(
                title: "Sleep last night", icon: .symbol(names: ["bed.double.fill"], variable: nil), isHealth: true, missingPhoneHistory: true,
                series: nil, goal: nil, note: "Recorded on this Mac while the pill is on the bar.", hint: nil, reduced: true, now: now)),
        ]

        _ = NSApplication.shared
        var written = 0
        for (schemeName, scheme, apName) in [("light", ColorScheme.light, NSAppearance.Name.aqua), ("dark", ColorScheme.dark, NSAppearance.Name.darkAqua)] {
            let appearance = NSAppearance(named: apName)
            for (name, ranges, input) in cases {
                for range in ranges {
                    let state = ChartState(input: input, range: range)
                    let surface = ChartView(state: state)
                        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(scheme == .dark ? Color(nsColor: NSColor(calibratedWhite: 0.14, alpha: 1)) : Color(nsColor: NSColor(calibratedWhite: 0.96, alpha: 1))))
                        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.primary.opacity(0.12), lineWidth: 0.5))
                        .padding(12)
                        .background(scheme == .dark ? Color(white: 0.08) : Color(white: 0.88))
                        .environment(\.colorScheme, scheme)
                    let host = NSHostingView(rootView: surface)
                    host.appearance = appearance
                    host.frame = NSRect(origin: .zero, size: CGSize(width: ChartView.width + 24, height: 10))
                    host.layoutSubtreeIfNeeded()
                    let fit = host.fittingSize
                    let size = CGSize(width: ceil(fit.width), height: ceil(fit.height))
                    host.frame = NSRect(origin: .zero, size: size)
                    host.layoutSubtreeIfNeeded()
                    let scale: CGFloat = 2
                    let pw = Int(size.width * scale)
                    let ph = Int(size.height * scale)
                    guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pw, pixelsHigh: ph, bitsPerSample: 8, samplesPerPixel: 4,
                                                     hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { continue }
                    rep.size = size
                    appearance?.performAsCurrentDrawingAppearance {
                        host.cacheDisplay(in: host.bounds, to: rep)
                    }
                    guard let png = rep.representation(using: .png, properties: [:]) else { continue }
                    try? png.write(to: out.appendingPathComponent("\(name)-\(range.rawValue)-\(schemeName).png"))
                    written += 1
                }
            }
        }
        return written
    }
}
