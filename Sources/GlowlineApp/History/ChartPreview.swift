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

    @MainActor
    static func render(to folder: String) -> Int {
        let c = calendar()
        let now = c.date(from: DateComponents(year: 2031, month: 6, day: 18, hour: 16, minute: 20)) ?? Date()
        let out = URL(fileURLWithPath: folder, isDirectory: true)
        try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        let cyan = Color(nsColor: NSColor(cgColor: tint(.working)) ?? .cyan)
        let green = Color(nsColor: NSColor(cgColor: tint(.done)) ?? .green)
        let pink = Color(nsColor: NSColor(cgColor: tint(.magenta)) ?? .magenta)
        let violet = Color(nsColor: NSColor(cgColor: tint(.violet)) ?? .purple)
        var gauge = LocalSeries(source: "system", id: "cpu", kind: .gauge, unit: "%", label: "CPU")
        for m in stride(from: 0, to: 6 * 24 * 60, by: 10) {
            let at = now.addingTimeInterval(-Double(6 * 24 * 60 - m) * 60)
            gauge.record(18 + noise(m, 1) * 55 * (0.4 + noise(m / 180, 8)), at: at, calendar: c)
        }
        let local = gauge.chart(now: now, calendar: c).map { g in
            MetricHistory(metric: "cpu", style: .range, unit: "%", timeZone: "UTC", firstDay: MetricHistory.dayName(g.firstDay, calendar: c), daily: g.daily,
                          dailyLow: g.dailyLow, dailyHigh: g.dailyHigh, hourlyStart: g.hourlyStart, hourly: g.hourly, hourlyLow: g.hourlyLow, hourlyHigh: g.hourlyHigh, updatedAt: now)
        }
        let cases: [(String, ChartInput)] = [
            ("steps", ChartInput(title: "STEPS", icon: "👟", accent: green,
                                 series: ChartSeries(history: sum(metric: "steps", unit: "steps", days: 1500, base: 7800, swing: 5200, now: now), display: HistoryDisplay(scale: 1, unit: "steps", decimals: 0), fromPhone: true),
                                 goal: 8000, note: "Sample data for a preview.", hint: nil, reduced: true, now: now)),
            ("distance", ChartInput(title: "DISTANCE", icon: "📍", accent: cyan,
                                    series: ChartSeries(history: sum(metric: "distance", unit: "m", days: 200, base: 5400, swing: 3000, now: now), display: HistoryDisplay.of(metric: "distance", unit: "m", locale: Locale(identifier: "en_GB")), fromPhone: true),
                                    goal: nil, note: "Sample data for a preview.", hint: nil, reduced: true, now: now)),
            ("heart", ChartInput(title: "HEART RATE", icon: "❤️", accent: pink,
                                 series: ChartSeries(history: band(metric: "heart", unit: "bpm", days: 420, base: 68, now: now), display: HistoryDisplay(scale: 1, unit: "bpm", decimals: 0), fromPhone: true),
                                 goal: nil, note: "Sample data for a preview.", hint: nil, reduced: true, now: now)),
            ("cpu", ChartInput(title: "CPU", icon: "", accent: violet,
                               series: local.map { ChartSeries(history: $0, display: HistoryDisplay(scale: 1, unit: "%", decimals: 0), fromPhone: false) },
                               goal: nil, note: "Recorded on this Mac while the pill is on the bar.", hint: nil, reduced: true, now: now)),
            ("empty", ChartInput(title: "SLEEP", icon: "😴", accent: violet, series: nil, goal: nil, note: "Recorded on this Mac while the pill is on the bar.",
                                 hint: "Turn on Share history in Glowline on your iPhone, under What to share, to see the full past here.", reduced: true, now: now)),
        ]
        var written = 0
        for (name, input) in cases {
            for range in HistoryRange.allCases {
                if name == "empty" && range != .week { continue }
                let state = ChartState(input: input, range: range)
                let renderer = ImageRenderer(content: ChartView(state: state))
                renderer.scale = 2
                guard let image = renderer.nsImage, let tiff = image.tiffRepresentation, let rep = NSBitmapImageRep(data: tiff),
                      let png = rep.representation(using: .png, properties: [:]) else { continue }
                try? png.write(to: out.appendingPathComponent("\(name)-\(range.rawValue).png"))
                written += 1
            }
        }
        return written
    }
}
