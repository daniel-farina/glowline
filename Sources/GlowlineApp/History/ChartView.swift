import AppKit
import Charts
import GlowlineCore
import GlowlineHealthKit
import SwiftUI

struct ChartInput {
    var title: String
    var icon: IconSpec?
    var isHealth: Bool = false
    var missingPhoneHistory: Bool = false
    var series: ChartSeries?
    var goal: Double?
    var note: String
    var hint: String?
    var reduced: Bool
    var now: Date
    var onRefresh: (() -> Void)? = nil
}

final class ChartState: ObservableObject {
    @Published var input: ChartInput
    @Published var range: HistoryRange {
        didSet { onSizeChange?() }
    }
    var onSizeChange: (() -> Void)?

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

struct StateHover: Equatable {
    var title: String
    var detail: String
    var tone: StateTone?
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

    static func stateLabel(_ raw: String) -> String {
        let up = raw.uppercased()
        if up == "WI-FI" { return "Wi-Fi" }
        if up == "VPN" { return "VPN" }
        return raw.lowercased().capitalized
    }

    static func toneColor(_ tone: StateTone, index: Int) -> Color {
        switch tone {
        case .off: return Color.secondary.opacity(0.28)
        case .on: return .accentColor
        case .good: return .green
        case .warn: return .orange
        case .high: return .orange
        case .bad: return .red
        case .other:
            let palette: [Color] = [.accentColor, .teal, .indigo, .mint, .purple, .cyan]
            return palette[abs(index) % palette.count]
        }
    }

    static func stateColor(_ state: Int, names: [String]) -> Color {
        guard state >= 0 else { return Color.primary.opacity(0.08) }
        let name = state < names.count ? names[state] : (state == 0 ? "OFF" : "ON")
        return toneColor(StateTone.of(name, index: state, count: names.count), index: state)
    }

    static func stateName(_ state: Int, names: [String]) -> String {
        if state >= 0 && state < names.count { return stateLabel(names[state]) }
        if state == 0 { return "Off" }
        if state == 1 { return "On" }
        return "Unknown"
    }

    static func primaryState(names: [String]) -> Int {
        if let i = names.firstIndex(where: { StateTone.of($0, index: 0, count: names.count) == .on }) { return i }
        if let i = names.firstIndex(where: { StateTone.of($0, index: 0, count: names.count) != .off }) { return i }
        return names.count > 1 ? 1 : 0
    }
}

struct ChartView: View {
    @ObservedObject var state: ChartState
    @State private var hover: Int?
    @State private var stateHover: StateHover?
    @State private var refreshed = false

    static let width: CGFloat = 432

    private var input: ChartInput { state.input }
    private var series: ChartSeries? { input.series }
    private var nature: Nature { series?.nature ?? .quantity }
    private var display: HistoryDisplay { series?.display ?? HistoryDisplay(scale: 1, unit: "", decimals: 0) }
    private var history: MetricHistory? { series?.history }
    private var stateData: StateChartData? { series?.state }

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
        if display.unit.isEmpty { return text(scaled) }
        if display.unit == "%" || display.unit.hasPrefix("°") { return text(scaled) + display.unit }
        return text(scaled) + " " + display.unit
    }

    private var showsGoal: Bool {
        guard nature == .quantity, let h = history, h.style == .sum, input.goal != nil else { return false }
        return state.range != .day
    }

    private var shortRecordingNote: String? {
        guard let s = series, !s.fromPhone, let since = s.since else { return nil }
        guard input.now.timeIntervalSince(since) < 86400 else { return nil }
        let cal = stateData?.calendar ?? history?.calendar ?? .current
        let f = ChartText.formatter("HH:mm", cal)
        return "Recording since " + f.string(from: since)
    }

    var body: some View {
        let items = bars
        let st = stats
        VStack(alignment: .leading, spacing: 12) {
            if let sd = stateData {
                stateHeader(sd)
                picker
                stateBody(sd)
            } else {
                numericHeader(st, items)
                picker
                if items.contains(where: { $0.value != nil }) {
                    numericChart(items)
                    if nature == .gauge {
                        gaugeTiles(items)
                    } else {
                        quantityTiles(st)
                    }
                } else if !input.missingPhoneHistory {
                    emptyView
                }
            }
            if input.missingPhoneHistory {
                missingHistoryCard
            } else {
                Divider()
                Text(input.note)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(16)
        .frame(width: ChartView.width, alignment: .topLeading)
        .fixedSize(horizontal: false, vertical: true)
        .animation(input.reduced ? nil : .easeOut(duration: 0.18), value: state.range)
    }

    @ViewBuilder
    private var headerIcon: some View {
        switch input.icon {
        case let .symbol(names, variable):
            if let name = names.first(where: { IconPainter.exists($0) }) {
                if let variable {
                    Image(systemName: name, variableValue: variable)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Color.accentColor)
                } else {
                    Image(systemName: name)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Color.accentColor)
                }
            }
        case let .text(t):
            if !t.isEmpty {
                Text(t).font(.system(size: 14))
            }
        case nil:
            EmptyView()
        }
    }

    private func numericHeader(_ st: HistoryStats?, _ items: [ChartBar]) -> some View {
        let picked = hover.flatMap { i in items.first { $0.id == i } }
        let isGauge = nature == .gauge
        let shown: Double? = picked?.value ?? (isGauge ? (series?.currentValue ?? st?.headline.map { $0 * display.scale }) : st?.headline.map { $0 * display.scale })
        return VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                headerIcon
                Text(input.title)
                    .font(.headline)
                    .foregroundStyle(.primary)
                Spacer()
                if hover == nil {
                    if let rec = shortRecordingNote {
                        Text(rec)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else if !isGauge, let st, let change = st.change {
                        let up = change >= 0
                        Text((up ? "▲ " : "▼ ") + String(format: "%.0f%%", abs(change) * 100))
                            .font(.caption.weight(.medium))
                            .monospacedDigit()
                            .foregroundStyle(up ? Color.green : Color.secondary)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(Capsule().fill((up ? Color.green : Color.secondary).opacity(0.14)))
                            .help(ChartText.before(state.range))
                    }
                }
            }
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                Text(shown.map(text) ?? "No data")
                    .font(.system(size: 26, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(.primary)
                if shown != nil, !display.unit.isEmpty {
                    Text(display.unit)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                if let p = picked, let lo = p.low, let hi = p.high {
                    Text("\(text(lo)) to \(text(hi))")
                        .font(.caption)
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
            }
            Group {
                if let p = picked, let h = history {
                    let suffix = (p.bucket.span == .month || p.bucket.span == .year) ? (h.style == .sum ? " · Daily average" : " · Average") : ""
                    Text(ChartText.detail(p.bucket, calendar: h.calendar) + suffix)
                } else if isGauge {
                    Text((series?.currentValue != nil ? "Current" : "Average") + " · " + ChartText.span(state.range))
                } else if let st {
                    Text(st.kind.title + " · " + ChartText.span(state.range))
                } else {
                    Text(ChartText.span(state.range))
                }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func stateHeader(_ sd: StateChartData) -> some View {
        let cur = StateTimeline.current(sd.transitions)
        let f = ChartText.formatter("HH:mm", sd.calendar)
        let headlineText: String
        let dotColor: Color
        let subtitle: String
        if let h = stateHover {
            headlineText = h.title
            dotColor = h.tone.map { ChartText.toneColor($0, index: 0) } ?? .accentColor
            subtitle = h.detail
        } else if let cur {
            let name = ChartText.stateName(cur.state, names: sd.states)
            headlineText = (name == "On" || name == "Off") ? "\(input.title) \(name)" : name
            dotColor = ChartText.stateColor(cur.state, names: sd.states)
            let dur = StateTimeline.length(max(0, input.now.timeIntervalSince(cur.since)))
            let sameDay = sd.calendar.isDate(cur.since, inSameDayAs: input.now)
            let when = sameDay ? f.string(from: cur.since) : ChartText.formatter("EEE HH:mm", sd.calendar).string(from: cur.since)
            subtitle = "Since \(when) · \(dur)"
        } else {
            headlineText = "No data"
            dotColor = .secondary
            subtitle = ChartText.span(state.range)
        }
        return VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                headerIcon
                Text(input.title)
                    .font(.headline)
                    .foregroundStyle(.primary)
                Spacer()
                if stateHover == nil, let rec = shortRecordingNote {
                    Text(rec)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            HStack(spacing: 8) {
                Circle()
                    .fill(dotColor)
                    .frame(width: 9, height: 9)
                Text(headlineText)
                    .font(.system(size: 24, weight: .semibold))
                    .foregroundStyle(.primary)
            }
            Text(subtitle)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var picker: some View {
        Picker("Range", selection: Binding(get: { state.range }, set: {
            state.range = $0
            hover = nil
            stateHover = nil
        })) {
            ForEach(HistoryRange.allCases, id: \.self) { r in
                Text(r.title).tag(r)
            }
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .frame(maxWidth: .infinity)
    }

    private func numericChart(_ items: [ChartBar]) -> some View {
        let n = items.count
        let ranged = nature == .gauge || history?.style == .range
        let barWidth = max(3, min(24, (ChartView.width - 76) / CGFloat(max(n, 1)) * 0.64))
        let ticks = Set(ChartText.ticks(count: n, range: state.range))
        let calendar = history?.calendar ?? .current
        let top = items.compactMap { $0.high ?? $0.value }.max() ?? 1
        let bottom = items.compactMap { $0.low ?? $0.value }.min() ?? 0
        let goal = showsGoal ? input.goal : nil
        let upper = max(top, goal ?? 0) * 1.15
        let lower = ranged ? max(0, bottom - (top - bottom) * 0.2 - 1) : 0
        let populated = items.filter { $0.value != nil }.count
        let showPlaceholders = !ranged && (state.range == .day || state.range == .week) && populated < max(2, n / 2)
        let stub = max(upper * 0.035, 0.25)
        return VStack(alignment: .trailing, spacing: 4) {
            if let goal {
                HStack(spacing: 5) {
                    Spacer()
                    Path { p in
                        p.move(to: CGPoint(x: 0, y: 4))
                        p.addLine(to: CGPoint(x: 16, y: 4))
                    }
                    .stroke(Color.secondary.opacity(0.65), style: StrokeStyle(lineWidth: 1.2, dash: [3, 2]))
                    .frame(width: 16, height: 8)
                    Text("Goal " + valueText(goal))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
            Chart {
                ForEach(items) { b in
                    if let v = b.value {
                        if ranged {
                            if let lo = b.low, let hi = b.high {
                                BarMark(x: .value("slot", Double(b.id)), yStart: .value("low", lo), yEnd: .value("high", max(hi, lo + 0.01)), width: .fixed(min(barWidth, 8)))
                                    .foregroundStyle(Color.accentColor.opacity(hover == b.id ? 0.45 : 0.22))
                                    .cornerRadius(3)
                            }
                            LineMark(x: .value("slot", Double(b.id)), y: .value("value", v))
                                .foregroundStyle(Color.accentColor)
                                .interpolationMethod(.monotone)
                                .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round))
                            if n <= 31 || populated <= 3 {
                                PointMark(x: .value("slot", Double(b.id)), y: .value("value", v))
                                    .symbolSize(hover == b.id ? 54 : 20)
                                    .foregroundStyle(Color.accentColor)
                            }
                        } else {
                            let met = goal.map { v >= $0 } ?? false
                            BarMark(x: .value("slot", Double(b.id)), y: .value("value", v), width: .fixed(barWidth))
                                .foregroundStyle(met ? Color.green : Color.accentColor)
                                .opacity(hover == nil || hover == b.id ? 1 : 0.35)
                                .cornerRadius(min(4, barWidth / 2))
                        }
                    } else if showPlaceholders {
                        BarMark(x: .value("slot", Double(b.id)), y: .value("value", stub), width: .fixed(barWidth))
                            .foregroundStyle(Color.primary.opacity(0.06))
                            .cornerRadius(min(2, barWidth / 2))
                    } else if ranged && (state.range == .day || state.range == .week) && populated <= 3 {
                        PointMark(x: .value("slot", Double(b.id)), y: .value("value", lower))
                            .symbolSize(10)
                            .foregroundStyle(Color.primary.opacity(0.12))
                    }
                }
                if let goal {
                    RuleMark(y: .value("goal", goal))
                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 3]))
                        .foregroundStyle(Color.secondary.opacity(0.55))
                }
                if let hover {
                    RuleMark(x: .value("slot", Double(hover)))
                        .lineStyle(StrokeStyle(lineWidth: 1))
                        .foregroundStyle(Color.secondary.opacity(0.3))
                }
            }
            .chartXScale(domain: -0.7...(Double(max(n, 1)) - 0.3))
            .chartYScale(domain: lower...max(upper, lower + 1))
            .chartXAxis {
                AxisMarks(values: items.filter { ticks.contains($0.id) }.map { Double($0.id) }) { value in
                    AxisValueLabel(anchor: .top) {
                        if let d = value.as(Double.self), let b = items.first(where: { Double($0.id) == d }) {
                            Text(ChartText.axis(b.bucket, range: state.range, calendar: calendar))
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .chartYAxis {
                AxisMarks(position: .trailing, values: .automatic(desiredCount: 4)) { value in
                    AxisGridLine().foregroundStyle(Color.primary.opacity(0.08))
                    AxisValueLabel {
                        if let d = value.as(Double.self) {
                            Text(text(d))
                                .font(.caption2)
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                        }
                    }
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
            .frame(height: 156)
        }
    }

    private func tile(_ label: String, _ value: String, _ sub: String? = nil) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.caption2)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.subheadline.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(.primary)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
            if let sub, !sub.isEmpty {
                Text(sub)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.primary.opacity(0.045)))
        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.5))
    }

    private func gaugeTiles(_ items: [ChartBar]) -> some View {
        let lows = items.compactMap { $0.low ?? $0.value }
        let mids = items.compactMap(\.value)
        let highs = items.compactMap { $0.high ?? $0.value }
        let lo = lows.min()
        let avg = mids.isEmpty ? nil : mids.reduce(0, +) / Double(mids.count)
        let hi = highs.max()
        return HStack(spacing: 8) {
            tile("Min", lo.map(valueText) ?? "-")
            tile("Average", avg.map(valueText) ?? "-")
            tile("Max", hi.map(valueText) ?? "-")
        }
    }

    private func quantityTiles(_ st: HistoryStats?) -> some View {
        let calendar = history?.calendar ?? .current
        return HStack(spacing: 8) {
            if let st, let best = st.bestValue, let at = st.bestStart {
                let when = st.bestSpan == .hour ? ChartText.formatter("HH:mm", calendar).string(from: at) : ChartText.formatter("EEE d MMM", calendar).string(from: at)
                tile("Best " + (st.bestSpan == .hour ? "hour" : "day"), valueText(best * display.scale), when)
            }
            if let st, let previous = st.previous, state.range != .all {
                tile("Previous", valueText(previous * display.scale), ChartText.before(state.range).replacingOccurrences(of: "vs ", with: ""))
            }
            if let st, let streak = st.streak, let goal = input.goal {
                tile("Goal streak", streak == 1 ? "1 day" : "\(streak) days", "Goal " + valueText(goal))
            } else if let st, state.range != .day {
                tile("Days with data", "\(st.daysWithData)", ChartText.span(state.range))
            }
        }
    }

    @ViewBuilder
    private func stateBody(_ sd: StateChartData) -> some View {
        let cal = sd.calendar
        let today = cal.startOfDay(for: input.now)
        let rangeStart: Date = {
            switch state.range {
            case .day: return today
            case .week: return cal.date(byAdding: .day, value: -6, to: today) ?? today
            case .month: return cal.date(byAdding: .day, value: -29, to: today) ?? today
            case .year: return cal.date(byAdding: .day, value: -364, to: today) ?? today
            case .all: return StateTimeline.firstDay(sd.transitions, calendar: cal) ?? today
            }
        }()
        let allSpans = StateTimeline.spans(sd.transitions, from: rangeStart, to: input.now, seen: sd.seenAt)
        let shares = StateTimeline.shares(allSpans)
        let changes = StateTimeline.changes(allSpans)
        VStack(alignment: .leading, spacing: 10) {
            switch state.range {
            case .day:
                dayTimeline(sd, dayStart: today, spans: allSpans)
            case .week:
                stackedDays(sd, count: 7, compact: false)
            case .month:
                stackedDays(sd, count: 30, compact: true)
            case .year:
                heatStrip(sd, days: 365)
            case .all:
                let first = StateTimeline.firstDay(sd.transitions, calendar: cal) ?? today
                let count = max(14, min(365, (cal.dateComponents([.day], from: first, to: today).day ?? 0) + 1))
                heatStrip(sd, days: count)
            }
            stateSummary(sd, shares: shares, changes: changes)
            if !changes.isEmpty {
                transitionsList(sd, changes: changes)
            }
        }
    }

    private func dayTimeline(_ sd: StateChartData, dayStart: Date, spans: [StateSpan]) -> some View {
        let dayEnd = dayStart.addingTimeInterval(86400)
        let f = ChartText.formatter("HH:mm", sd.calendar)
        return VStack(alignment: .leading, spacing: 4) {
            GeometryReader { geo in
                let w = geo.size.width
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(Color.primary.opacity(0.07))
                    ForEach(Array(spans.enumerated()), id: \.offset) { _, span in
                        if span.known {
                            let a = max(0, min(1, span.start.timeIntervalSince(dayStart) / 86400))
                            let b = max(a, min(1, span.end.timeIntervalSince(dayStart) / 86400))
                            let segW = max(2, (b - a) * w)
                            Rectangle()
                                .fill(ChartText.stateColor(span.state, names: sd.states))
                                .frame(width: segW, height: geo.size.height)
                                .offset(x: a * w)
                        }
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.5))
                .contentShape(Rectangle())
                .onContinuousHover { phase in
                    switch phase {
                    case .active(let at):
                        let frac = max(0, min(1, at.x / max(1, w)))
                        let t = dayStart.addingTimeInterval(frac * dayEnd.timeIntervalSince(dayStart))
                        if let hit = spans.first(where: { $0.known && t >= $0.start && t <= $0.end }) {
                            let name = ChartText.stateName(hit.state, names: sd.states)
                            let tone = StateTone.of(hit.state < sd.states.count ? sd.states[hit.state] : "", index: hit.state, count: sd.states.count)
                            stateHover = StateHover(title: "\(input.title) \(name)", detail: "\(f.string(from: hit.start)) to \(f.string(from: hit.end)) · \(StateTimeline.length(hit.seconds))", tone: tone)
                        } else {
                            stateHover = nil
                        }
                    case .ended:
                        stateHover = nil
                    }
                }
            }
            .frame(height: 24)
            HStack {
                ForEach(["00", "06", "12", "18", "24"], id: \.self) { label in
                    Text(label)
                        .font(.caption2)
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                    if label != "24" { Spacer() }
                }
            }
        }
    }

    private func stackedDays(_ sd: StateChartData, count: Int, compact: Bool) -> some View {
        let days = StateTimeline.days(sd.transitions, count: count, now: input.now, seen: sd.seenAt, calendar: sd.calendar)
        let primary = ChartText.primaryState(names: sd.states)
        let dayFmt = ChartText.formatter(compact ? "d MMM" : "EEE", sd.calendar)
        let detailFmt = ChartText.formatter("EEE d MMM", sd.calendar)
        return VStack(alignment: .leading, spacing: compact ? 2 : 5) {
            ForEach(days) { day in
                HStack(spacing: 8) {
                    if !compact || day.id == 0 || day.id == count - 1 || day.id % 7 == 0 {
                        Text(dayFmt.string(from: day.start))
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .frame(width: compact ? 40 : 30, alignment: .leading)
                    } else {
                        Color.clear.frame(width: 40, height: 1)
                    }
                    GeometryReader { geo in
                        let w = geo.size.width
                        let total = max(1, day.end.timeIntervalSince(day.start))
                        ZStack(alignment: .leading) {
                            RoundedRectangle(cornerRadius: compact ? 2 : 4, style: .continuous)
                                .fill(Color.primary.opacity(0.06))
                            ForEach(Array(day.spans.enumerated()), id: \.offset) { _, span in
                                if span.known {
                                    let a = max(0, min(1, span.start.timeIntervalSince(day.start) / total))
                                    let b = max(a, min(1, span.end.timeIntervalSince(day.start) / total))
                                    Rectangle()
                                        .fill(ChartText.stateColor(span.state, names: sd.states))
                                        .frame(width: max(1.5, (b - a) * w), height: geo.size.height)
                                        .offset(x: a * w)
                                }
                            }
                        }
                        .clipShape(RoundedRectangle(cornerRadius: compact ? 2 : 4, style: .continuous))
                    }
                    .frame(height: compact ? 5 : 13)
                    if !compact {
                        let pct = day.share(of: primary).map(StateTimeline.percent) ?? "-"
                        Text(pct)
                            .font(.caption2)
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                            .frame(width: 34, alignment: .trailing)
                    }
                }
                .contentShape(Rectangle())
                .onHover { over in
                    if over, day.known > 0 {
                        let summary = day.shares.prefix(2).map { "\(ChartText.stateName($0.state, names: sd.states)) \(StateTimeline.percent($0.share))" }.joined(separator: " · ")
                        let topState = day.top?.state ?? primary
                        let tone = StateTone.of(topState < sd.states.count ? sd.states[topState] : "", index: topState, count: sd.states.count)
                        stateHover = StateHover(title: summary, detail: detailFmt.string(from: day.start), tone: tone)
                    } else if !over {
                        stateHover = nil
                    }
                }
            }
            if !compact {
                HStack {
                    Color.clear.frame(width: 30, height: 1)
                    HStack {
                        ForEach(["00", "06", "12", "18", "24"], id: \.self) { label in
                            Text(label).font(.caption2).monospacedDigit().foregroundStyle(.tertiary)
                            if label != "24" { Spacer() }
                        }
                    }
                    Color.clear.frame(width: 34, height: 1)
                }
            }
        }
    }

    private func heatStrip(_ sd: StateChartData, days count: Int) -> some View {
        let days = StateTimeline.days(sd.transitions, count: count, now: input.now, seen: sd.seenAt, calendar: sd.calendar)
        let primary = ChartText.primaryState(names: sd.states)
        let primaryColor = ChartText.stateColor(primary, names: sd.states)
        let detailFmt = ChartText.formatter("EEE d MMM yyyy", sd.calendar)
        let rows = 7
        let cols = max(1, Int((Double(days.count) / Double(rows)).rounded(.up)))
        let startLabel = days.first.map { ChartText.formatter("MMM yyyy", sd.calendar).string(from: $0.start) } ?? ""
        let endLabel = days.last.map { ChartText.formatter("MMM yyyy", sd.calendar).string(from: $0.start) } ?? ""
        return VStack(alignment: .leading, spacing: 6) {
            GeometryReader { geo in
                let gap: CGFloat = 2
                let cell = max(3, min(11, (geo.size.width - gap * CGFloat(cols - 1)) / CGFloat(cols)))
                HStack(alignment: .top, spacing: gap) {
                    ForEach(0..<cols, id: \.self) { col in
                        VStack(spacing: gap) {
                            ForEach(0..<rows, id: \.self) { row in
                                let i = col * rows + row
                                if i < days.count {
                                    let d = days[i]
                                    let s = d.share(of: primary)
                                    let fill: Color = {
                                        guard let s else { return Color.primary.opacity(0.05) }
                                        if s <= 0 { return Color.secondary.opacity(0.18) }
                                        return primaryColor.opacity(0.22 + 0.78 * s)
                                    }()
                                    RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                                        .fill(fill)
                                        .frame(width: cell, height: cell)
                                        .onHover { over in
                                            if over, let s {
                                                let title = "\(ChartText.stateName(primary, names: sd.states)) \(StateTimeline.percent(s))"
                                                stateHover = StateHover(title: title, detail: detailFmt.string(from: d.start), tone: .on)
                                            } else if !over {
                                                stateHover = nil
                                            }
                                        }
                                } else {
                                    Color.clear.frame(width: cell, height: cell)
                                }
                            }
                        }
                    }
                }
            }
            .frame(height: 68)
            HStack {
                Text(startLabel).font(.caption2).foregroundStyle(.secondary)
                Spacer()
                HStack(spacing: 3) {
                    Text("0%").font(.caption2).foregroundStyle(.secondary)
                    ForEach([0.0, 0.25, 0.5, 0.75, 1.0], id: \.self) { v in
                        RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                            .fill(v == 0 ? Color.secondary.opacity(0.18) : primaryColor.opacity(0.22 + 0.78 * v))
                            .frame(width: 8, height: 8)
                    }
                    Text("100%").font(.caption2).foregroundStyle(.secondary)
                }
                Spacer()
                Text(endLabel).font(.caption2).foregroundStyle(.secondary)
            }
        }
    }

    private func stateSummary(_ sd: StateChartData, shares: [StateShare], changes: [StateChange]) -> some View {
        let primary = ChartText.primaryState(names: sd.states)
        let primaryName = ChartText.stateName(primary, names: sd.states)
        let shareValue: String
        let shareSub: String
        if let hit = shares.first(where: { $0.state == primary }) {
            shareValue = "\(primaryName) \(StateTimeline.percent(hit.share))"
            shareSub = ChartText.span(state.range)
        } else if let top = shares.first {
            shareValue = "\(ChartText.stateName(top.state, names: sd.states)) \(StateTimeline.percent(top.share))"
            shareSub = ChartText.span(state.range)
        } else {
            shareValue = "No data"
            shareSub = ChartText.span(state.range)
        }
        let changeCount = changes.count == 0 ? "None" : (changes.count == 1 ? "1 change" : "\(changes.count) changes")
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                tile("Share", shareValue, shareSub)
                tile("Changes", changeCount, ChartText.span(state.range))
            }
            if shares.count > 1 {
                HStack(spacing: 10) {
                    ForEach(shares.prefix(4), id: \.state) { item in
                        HStack(spacing: 4) {
                            Circle()
                                .fill(ChartText.stateColor(item.state, names: sd.states))
                                .frame(width: 6, height: 6)
                            Text("\(ChartText.stateName(item.state, names: sd.states)) \(StateTimeline.percent(item.share))")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
    }

    private func transitionsList(_ sd: StateChartData, changes: [StateChange]) -> some View {
        let recent = Array(changes.suffix(4).reversed())
        let fmt = ChartText.formatter(state.range == .day ? "HH:mm" : "EEE HH:mm", sd.calendar)
        return VStack(alignment: .leading, spacing: 5) {
            Text("Recent changes")
                .font(.caption.weight(.medium))
                .foregroundStyle(.secondary)
            VStack(spacing: 0) {
                ForEach(Array(recent.enumerated()), id: \.offset) { idx, c in
                    if idx > 0 { Divider().padding(.horizontal, 8) }
                    HStack(spacing: 6) {
                        Circle()
                            .fill(ChartText.stateColor(c.to, names: sd.states))
                            .frame(width: 6, height: 6)
                        Text("\(ChartText.stateName(c.from, names: sd.states)) \u{2192} \(ChartText.stateName(c.to, names: sd.states))")
                            .font(.caption)
                            .foregroundStyle(.primary)
                        Spacer()
                        Text(fmt.string(from: c.at))
                            .font(.caption)
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                }
            }
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.primary.opacity(0.045)))
            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.5))
        }
    }

    private var emptyView: some View {
        VStack(spacing: 8) {
            Image(systemName: "chart.bar.xaxis")
                .font(.system(size: 24, weight: .light))
                .foregroundStyle(.secondary)
            Text(history == nil ? "No history yet" : "Nothing recorded for this range")
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.primary)
            if let hint = input.hint {
                Text(hint)
                    .font(.caption)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 28)
    }

    private var missingHistoryCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "iphone.and.arrow.forward")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(Color.accentColor)
                    .padding(.top, 1)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Full history comes from your iPhone")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                    Text("Turn on history sharing on your iPhone to see past weeks, months and years here:")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("1. Open Glowline on your iPhone")
                        Text("2. Tap What to share")
                        Text("3. Turn on Share history")
                    }
                    .font(.caption)
                    .foregroundStyle(.primary)
                    .padding(.top, 2)
                }
            }
            HStack {
                Spacer()
                Button(refreshed ? "Checking..." : "Check again") {
                    refreshed = true
                    input.onRefresh?()
                    DispatchQueue.main.asyncAfter(deadline: .now() + 2) { refreshed = false }
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .disabled(refreshed)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.primary.opacity(0.045)))
        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Color.primary.opacity(0.1), lineWidth: 0.5))
    }
}
