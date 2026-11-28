import AppKit
import GlowlineCore
import GlowlineHealthKit
import SwiftUI

final class ChartPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    override func cancelOperation(_ sender: Any?) {
        ChartWindow.shared.close()
    }
}

final class ChartWindow {
    static let shared = ChartWindow()

    private var panel: ChartPanel?
    private var state: ChartState?
    private var monitors: [Any] = []
    private var closedKey: String?
    private var closedAt = Date.distantPast
    private(set) var key: String?

    var isOpen: Bool { panel != nil }

    func toggle(key: String, input: ChartInput, anchor: NSRect) {
        if self.key == key {
            close()
            return
        }
        if closedKey == key, Date().timeIntervalSince(closedAt) < 0.4 { return }
        close()
        let s = ChartState(input: input, range: ChartWindow.firstRange(input))
        let host = NSHostingView(rootView: ChartView(state: s))
        let size = ChartView.size
        host.frame = NSRect(origin: .zero, size: size)
        var x = anchor.midX - size.width / 2
        var y = anchor.minY - size.height - 8
        if let screen = NSScreen.screens.first(where: { $0.frame.intersects(anchor) }) ?? NSScreen.main {
            x = min(max(screen.frame.minX + 8, x), screen.frame.maxX - size.width - 8)
            y = max(screen.visibleFrame.minY + 8, y)
        }
        let p = ChartPanel(contentRect: NSRect(x: x, y: y, width: size.width, height: size.height), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = true
        p.isMovable = false
        p.hidesOnDeactivate = false
        p.isReleasedWhenClosed = false
        p.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.mainMenuWindow)) + 5)
        p.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        p.contentView = host
        panel = p
        state = s
        self.key = key
        p.alphaValue = input.reduced ? 1 : 0
        p.makeKeyAndOrderFront(nil)
        if !input.reduced {
            NSAnimationContext.runAnimationGroup { c in
                c.duration = 0.14
                p.animator().alphaValue = 1
            }
        }
        if let m = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown], handler: { [weak self] _ in self?.close() }) {
            monitors.append(m)
        }
        if let m = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .keyDown], handler: { [weak self] event in
            guard let self, let open = self.panel else { return event }
            if event.type == .keyDown {
                if event.keyCode == 53 {
                    self.close()
                    return nil
                }
                return event
            }
            if event.window !== open { self.close() }
            return event
        }) {
            monitors.append(m)
        }
    }

    static func firstRange(_ input: ChartInput) -> HistoryRange {
        guard let h = input.series?.history else { return .week }
        if h.dayCount >= 2 { return .week }
        return (h.hourly ?? []).contains { $0 != nil } ? .day : .week
    }

    func update(key: String, input: ChartInput) {
        guard self.key == key, let state else { return }
        state.input = input
    }

    func close() {
        guard let p = panel else { return }
        monitors.forEach { NSEvent.removeMonitor($0) }
        monitors = []
        closedKey = key
        closedAt = Date()
        panel = nil
        state = nil
        key = nil
        p.orderOut(nil)
        p.close()
    }
}

extension Controller {
    func canChart(_ p: Pill) -> Bool {
        guard p.source != "glowline.layout", !Engine.exempt(p.source), HistoryKeeper.shared.prefs.keep else { return false }
        return p.value != nil || HistoryKeeper.shared.has(p)
    }

    func chartOnClick(_ p: Pill) -> Bool {
        if p.source == "focus" && p.id == "focus" { return false }
        if p.source == HealthStatus.source && p.id == WaterAmount.metric { return false }
        return canChart(p) && HistoryKeeper.shared.chartOn(p)
    }

    func chartInput(_ p: Pill) -> ChartInput {
        let keeper = HistoryKeeper.shared
        let now = Date()
        let series = keeper.series(for: p, now: now)
        let health = p.source == HealthStatus.source
        let metric = p.metric ?? p.id
        var title = (p.label ?? "").isEmpty ? metric.uppercased() : (p.label ?? "").uppercased()
        if health, let m = HealthMetric(rawValue: metric) { title = m.title.uppercased() }
        var note = "Recorded on this Mac while the pill is on the bar."
        var hint: String? = "This Mac starts recording a value once its pill is on the bar. Check back in a minute."
        if let s = series {
            if s.fromPhone {
                let f = DateFormatter()
                f.dateStyle = .medium
                f.timeStyle = .short
                note = "From your iPhone, last sent " + f.string(from: s.history.updatedAt) + ". Stays in your iCloud and on this Mac."
                hint = nil
            } else if health {
                note = "Recorded on this Mac. Turn on Share history in Glowline on your iPhone for the full past."
            }
        }
        if health && series == nil {
            hint = "Turn on Share history in Glowline on your iPhone, under What to share, to see the full past here."
        }
        let color = NSColor(cgColor: tint(p.kind == .info ? .working : p.kind)) ?? .cyan
        return ChartInput(title: title, icon: p.icon ?? "", accent: Color(nsColor: color), series: series, goal: p.goal, note: note, hint: hint, reduced: reduced, now: now)
    }

    func showChart(_ p: Pill) {
        let keeper = HistoryKeeper.shared
        var anchor = bars.compactMap { $0.hits[p.key]?.frame }.first
        if anchor == nil {
            let at = NSEvent.mouseLocation
            anchor = NSRect(x: at.x - 20, y: at.y - 4, width: 40, height: 8)
        }
        let key = p.key
        ChartWindow.shared.toggle(key: key, input: chartInput(p), anchor: anchor ?? .zero)
        guard ChartWindow.shared.key == key, p.source == HealthStatus.source else { return }
        keeper.onPhoneChange = { [weak self] in
            guard let self, ChartWindow.shared.key == key else { return }
            let live = self.store.snapshot().pills.first { $0.key == key } ?? p
            ChartWindow.shared.update(key: key, input: self.chartInput(live))
        }
        keeper.refreshPhone()
    }
}

struct ChartToggle: View {
    @ObservedObject var keeper = HistoryKeeper.shared
    let source: String
    let id: String

    var body: some View {
        Toggle("Chart on click", isOn: Binding(
            get: { keeper.prefs.chartOn(source, id) },
            set: { keeper.setChart(source: source, id: id, on: $0) }
        ))
        .toggleStyle(.checkbox)
        .controlSize(.small)
        .disabled(!keeper.prefs.keep)
        .help("Clicking this pill opens a chart of its history")
    }
}

struct HistoryControls: View {
    @ObservedObject var keeper = HistoryKeeper.shared
    @State private var asking = false

    var body: some View {
        HStack(spacing: 10) {
            Toggle("Keep history for charts", isOn: Binding(get: { keeper.prefs.keep }, set: { keeper.setKeep($0) }))
                .toggleStyle(.switch)
                .controlSize(.small)
            Text("\(keeper.localCount) recorded here, \(keeper.phoneCount) from your iPhone. iPhone history is switched on or off in the iPhone app.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(2)
            Spacer()
            Button("Delete history...") { asking = true }
                .confirmationDialog("Delete the history kept on this Mac?", isPresented: $asking) {
                    Button("Delete history", role: .destructive) { keeper.clear() }
                    Button("Cancel", role: .cancel) {}
                } message: {
                    Text("Charts start again from now. History shared by your iPhone stays in your iCloud and comes back at the next fetch unless you switch it off on the phone.")
                }
        }
    }
}
