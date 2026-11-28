import Charts
import GlowlineHealthKit
import SwiftUI

struct ChartInput {
    var title: String
    var icon: String
    var accent: Color
    var series: ChartSeries?
    var goal: Double?
    var note: String
    var hint: String?
    var reduced: Bool
    var now: Date
}

final class ChartState: ObservableObject {
    @Published var input: ChartInput
    @Published var range: HistoryRange

    init(input: ChartInput, range: HistoryRange = .week) {
        self.input = input
        self.range = range
    }
}

struct ChartBar: Identifiable {
    let id: Int
    let bucket: HistoryBucket
    let value: Double?
    let low: Double?
    let high: Double?
}

enum ChartText {
    static func formatter(_ format: String, _ calendar: Calendar) -> DateFormatter {
        let f = DateFormatter()
        f.calendar = calendar
        f.timeZone = calendar.timeZone
        f.locale = Locale.current
        f.setLocalizedDateFormatFromTemplate(format)
        return f
    }

    static func axis(_ b: HistoryBucket, range: HistoryRange, calendar: Calendar) -> String {
        switch b.span {
        case .hour: return String(format: "%02d", calendar.component(.hour, from: b.start))
        case .day: return range == .week ? formatter("EEE", calendar).string(from: b.start) : String(calendar.component(.day, from: b.start))
        case .month: return formatter("MMM", calendar).string(from: b.start)
        case .year: return String(calendar.component(.year, from: b.start))
        }
    }

    static func detail(_ b: HistoryBucket, calendar: Calendar) -> String {
        switch b.span {
        case .hour:
            let f = formatter("HH:mm", calendar)
            return f.string(from: b.start) + " to " + f.string(from: b.end)
        case .day: return formatter("EEE d MMM yyyy", calendar).string(from: b.start)
        case .month: return formatter("MMMM yyyy", calendar).string(from: b.start)
        case .year: return String(calendar.component(.year, from: b.start))
        }
    }

    static func ticks(count n: Int, range: HistoryRange) -> [Int] {
        guard n > 0 else { return [] }
        if range == .day { return stride(from: 0, to: n, by: 6).map { $0 } }
        if range == .week { return Array(0..<n) }
        let step = max(1, Int((Double(n) / 6).rounded(.up)))
        return (0..<n).filter { (n - 1 - $0) % step == 0 }
    }

    static func span(_ range: HistoryRange) -> String {
        switch range {
        case .day: return "Today"
        case .week: return "Last 7 days"
        case .month: return "Last 30 days"
        case .year: return "Last 12 months"
        case .all: return "All time"
        }
    }

    static func before(_ range: HistoryRange) -> String {
        switch range {
        case .day: return "vs yesterday"
        case .week: return "vs the 7 days before"
        case .month: return "vs the 30 days before"
        case .year: return "vs the year before"
        case .all: return ""
        }
    }
}

struct ChartView: View {
    @ObservedObject var state: ChartState
    @State private var hover: Int?

    static let size = CGSize(width: 468, height: 412)

    private var input: ChartInput { state.input }
    private var accent: Color { input.accent }
    private var display: HistoryDisplay { input.series?.display ?? HistoryDisplay(scale: 1, unit: "", decimals: 0) }
    private var history: MetricHistory? { input.series?.history }

    private var bars: [ChartBar] {
        guard let h = history else { return [] }
        let s = display.scale
        return HistoryMath.buckets(h, range: state.range, now: input.now).map {
            ChartBar(id: $0.id, bucket: $0, value: $0.value.map { $0 * s }, low: $0.low.map { $0 * s }, high: $0.high.map { $0 * s })
        }
    }

    private var stats: HistoryStats? {
        guard let h = history else { return nil }
        return HistoryMath.stats(h, range: state.range, now: input.now, goal: input.goal.map { $0 / max(display.scale, 1e-9) })
    }

    private func text(_ scaled: Double) -> String {
        HistoryDisplay(scale: 1, unit: display.unit, decimals: display.decimals).text(scaled)
    }

    private func valueText(_ scaled: Double) -> String {
        display.unit.isEmpty ? text(scaled) : text(scaled) + " " + display.unit
    }

    private var showsGoal: Bool {
        guard let h = history, h.style == .sum, input.goal != nil else { return false }
        return state.range != .day
    }

    var body: some View {
        let items = bars
        let st = stats
        VStack(alignment: .leading, spacing: 10) {
            header(st, items)
            picker
            if items.contains(where: { $0.value != nil }) {
                chart(items)
                    .frame(height: 168)
                tiles(st)
            } else {
                empty
            }
            Spacer(minLength: 0)
            Text(input.note)
                .font(.system(size: 10, weight: .medium, design: .monospaced))
                .foregroundStyle(.white.opacity(0.38))
                .lineLimit(2)
        }
        .padding(16)
        .frame(width: ChartView.size.width, height: ChartView.size.height, alignment: .topLeading)
        .background(
            ZStack {
                LinearGradient(colors: [Color(red: 0.035, green: 0.04, blue: 0.065), Color(red: 0.07, green: 0.075, blue: 0.115)], startPoint: .top, endPoint: .bottom)
                RadialGradient(colors: [accent.opacity(0.16), .clear], center: .topLeading, startRadius: 0, endRadius: 320)
            }
        )
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(accent.opacity(0.45), lineWidth: 1))
        .overlay(alignment: .top) {
            LinearGradient(colors: [.clear, accent, .clear], startPoint: .leading, endPoint: .trailing)
                .frame(height: 1)
                .padding(.horizontal, 28)
        }
        .animation(input.reduced ? nil : .easeOut(duration: 0.22), value: state.range)
        .environment(\.colorScheme, .dark)
    }

    private func header(_ st: HistoryStats?, _ items: [ChartBar]) -> some View {
        let picked = hover.flatMap { i in items.first { $0.id == i } }
        return VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 7) {
                if !input.icon.isEmpty { Text(input.icon).font(.system(size: 13)) }
                Text(input.title)
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                    .tracking(1.6)
                    .foregroundStyle(accent)
                Spacer()
                if let st, let change = st.change, hover == nil {
                    let up = change >= 0
                    Text((up ? "▲ " : "▼ ") + String(format: "%.0f%%", abs(change) * 100))
                        .font(.system(size: 11, weight: .semibold, design: .monospaced))
                        .foregroundStyle(up ? Color(red: 0.35, green: 0.95, blue: 0.6) : Color(red: 1, green: 0.55, blue: 0.4))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(.white.opacity(0.07)))
                        .help(ChartText.before(state.range))
                }
            }
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                let shown = picked?.value ?? st?.headline.map { $0 * display.scale }
                Text(shown.map(text) ?? "No data")
                    .font(.system(size: 30, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(.white)
                if shown != nil, !display.unit.isEmpty {
                    Text(display.unit)
                        .font(.system(size: 13, weight: .medium, design: .rounded))
                        .foregroundStyle(.white.opacity(0.55))
                }
                if let p = picked, let lo = p.low, let hi = p.high {
                    Text("\(text(lo)) to \(text(hi))")
                        .font(.system(size: 11, weight: .medium, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.5))
                }
            }
            Group {
                if let p = picked, let h = history {
                    Text(ChartText.detail(p.bucket, calendar: h.calendar) + (p.bucket.span == .month || p.bucket.span == .year ? (h.style == .sum ? "  ·  daily average" : "  ·  average") : ""))
                } else if let st {
                    Text(st.kind.title + "  ·  " + ChartText.span(state.range))
                } else {
                    Text(ChartText.span(state.range))
                }
            }
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(.white.opacity(0.5))
        }
    }

    private var picker: some View {
        HStack(spacing: 4) {
            ForEach(HistoryRange.allCases, id: \.self) { r in
                Button {
                    state.range = r
                    hover = nil
                } label: {
                    Text(r.title.uppercased())
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .tracking(1)
                        .foregroundStyle(state.range == r ? Color.black.opacity(0.85) : .white.opacity(0.6))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 5)
                        .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(state.range == r ? accent : Color.white.opacity(0.06)))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func chart(_ items: [ChartBar]) -> some View {
        let n = items.count
        let ranged = history?.style == .range
        let width = max(2, min(26, (ChartView.size.width - 80) / CGFloat(max(n, 1)) * 0.66))
        let ticks = Set(ChartText.ticks(count: n, range: state.range))
        let calendar = history?.calendar ?? .current
        let top = (items.compactMap { $0.high ?? $0.value }.max() ?? 1)
        let bottom = (items.compactMap { $0.low ?? $0.value }.min() ?? 0)
        let goal = showsGoal ? input.goal : nil
        let upper = max(top, goal ?? 0) * 1.12
        let lower = ranged ? max(0, bottom - (top - bottom) * 0.25 - 1) : 0
        return Chart {
            ForEach(items) { b in
                if let v = b.value {
                    if ranged {
                        if let lo = b.low, let hi = b.high {
                            BarMark(x: .value("slot", Double(b.id)), yStart: .value("low", lo), yEnd: .value("high", max(hi, lo + 0.01)), width: .fixed(min(width, 9)))
                                .foregroundStyle(accent.opacity(hover == b.id ? 0.5 : 0.24))
                                .cornerRadius(4)
                        }
                        LineMark(x: .value("slot", Double(b.id)), y: .value("value", v))
                            .foregroundStyle(accent)
                            .interpolationMethod(.monotone)
                            .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round))
                        if n <= 31 {
                            PointMark(x: .value("slot", Double(b.id)), y: .value("value", v))
                                .symbolSize(hover == b.id ? 60 : 18)
                                .foregroundStyle(hover == b.id ? Color.white : accent)
                        }
                    } else {
                        BarMark(x: .value("slot", Double(b.id)), y: .value("value", v), width: .fixed(width))
                            .foregroundStyle(LinearGradient(colors: [accent, accent.opacity(0.35)], startPoint: .top, endPoint: .bottom))
                            .opacity(hover == nil || hover == b.id ? 1 : 0.4)
                            .cornerRadius(min(4, width / 2))
                    }
                }
            }
            if let goal {
                RuleMark(y: .value("goal", goal))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
                    .foregroundStyle(.white.opacity(0.5))
                    .annotation(position: .top, alignment: .trailing, spacing: 2) {
                        Text("GOAL " + text(goal))
                            .font(.system(size: 9, weight: .bold, design: .monospaced))
                            .foregroundStyle(.white.opacity(0.55))
                    }
            }
            if let hover {
                RuleMark(x: .value("slot", Double(hover)))
                    .lineStyle(StrokeStyle(lineWidth: 1))
                    .foregroundStyle(.white.opacity(0.16))
            }
        }
        .chartXScale(domain: -0.7...(Double(max(n, 1)) - 0.3))
        .chartYScale(domain: lower...max(upper, lower + 1))
        .chartXAxis {
            AxisMarks(values: items.filter { ticks.contains($0.id) }.map { Double($0.id) }) { value in
                AxisValueLabel(anchor: .top) {
                    if let d = value.as(Double.self), let b = items.first(where: { Double($0.id) == d }) {
                        Text(ChartText.axis(b.bucket, range: state.range, calendar: calendar))
                            .font(.system(size: 9, weight: .medium, design: .monospaced))
                            .foregroundStyle(.white.opacity(0.45))
                    }
                }
            }
        }
        .chartYAxis {
            AxisMarks(position: .trailing, values: .automatic(desiredCount: 4)) { _ in
                AxisGridLine().foregroundStyle(.white.opacity(0.07))
                AxisValueLabel()
                    .font(.system(size: 9, weight: .medium, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.42))
            }
        }
        .chartOverlay { proxy in
            GeometryReader { geo in
                Rectangle()
                    .fill(.clear)
                    .contentShape(Rectangle())
                    .onContinuousHover { phase in
                        switch phase {
                        case .active(let at):
                            guard let plot = proxy.plotFrame else { return }
                            let x = at.x - geo[plot].origin.x
                            guard let slot: Double = proxy.value(atX: x) else { return }
                            let i = Int(slot.rounded())
                            hover = items.first(where: { $0.id == i && $0.value != nil })?.id
                        case .ended:
                            hover = nil
                        }
                    }
            }
        }
    }

    private func tile(_ label: String, _ value: String, _ sub: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label.uppercased())
                .font(.system(size: 9, weight: .bold, design: .monospaced))
                .tracking(1)
                .foregroundStyle(.white.opacity(0.42))
            Text(value)
                .font(.system(size: 15, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(.white.opacity(0.95))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(sub)
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(.white.opacity(0.45))
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(.white.opacity(0.05)))
        .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(.white.opacity(0.07), lineWidth: 1))
    }

    private func tiles(_ st: HistoryStats?) -> some View {
        let calendar = history?.calendar ?? .current
        return HStack(spacing: 8) {
            if let st, let best = st.bestValue, let at = st.bestStart {
                let when = st.bestSpan == .hour ? ChartText.formatter("HH:mm", calendar).string(from: at) : ChartText.formatter("EEE d MMM", calendar).string(from: at)
                let ranged = history?.style == .range
                tile((ranged ? "Highest " : "Best ") + (st.bestSpan == .hour ? "hour" : "day"), valueText(best * display.scale), when)
            }
            if let st, let previous = st.previous, state.range != .all {
                tile("Before", valueText(previous * display.scale), ChartText.before(state.range).replacingOccurrences(of: "vs ", with: ""))
            }
            if let st, let streak = st.streak, let goal = input.goal {
                tile("Goal streak", streak == 1 ? "1 day" : "\(streak) days", "goal " + valueText(goal))
            } else if let st, state.range != .day {
                tile("Days with data", "\(st.daysWithData)", ChartText.span(state.range).lowercased())
            }
        }
    }

    private var empty: some View {
        VStack(spacing: 8) {
            Image(systemName: "chart.bar.xaxis")
                .font(.system(size: 26, weight: .light))
                .foregroundStyle(accent.opacity(0.7))
            Text(history == nil ? "No history yet" : "Nothing recorded for this range")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.white.opacity(0.85))
            if let hint = input.hint {
                Text(hint)
                    .font(.system(size: 11))
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.white.opacity(0.5))
                    .frame(maxWidth: 320)
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: 168 + 62)
    }
}
