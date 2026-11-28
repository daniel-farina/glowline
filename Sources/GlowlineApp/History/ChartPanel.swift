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
    private var host: NSHostingView<ChartView>?
    private var anchor: NSRect = .zero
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
        self.anchor = anchor
        let s = ChartState(input: input, range: ChartWindow.firstRange(input))
        s.onSizeChange = { [weak self] in self?.fit() }
        let hosting = NSHostingView(rootView: ChartView(state: s))
        let size = ChartWindow.panelSize(for: hosting)
        let frame = ChartWindow.frame(size: size, anchor: anchor)
        let effect = NSVisualEffectView(frame: NSRect(origin: .zero, size: size))
        effect.material = .popover
        effect.blendingMode = .behindWindow
        effect.state = .active
        effect.wantsLayer = true
        effect.layer?.cornerRadius = 12
        effect.layer?.masksToBounds = true
        effect.layer?.borderWidth = 0.5
        effect.layer?.borderColor = NSColor.separatorColor.cgColor
        effect.autoresizingMask = [.width, .height]
        hosting.frame = effect.bounds
        hosting.autoresizingMask = [.width, .height]
        effect.addSubview(hosting)
        let p = ChartPanel(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = true
        p.isMovable = false
        p.hidesOnDeactivate = false
        p.isReleasedWhenClosed = false
        p.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.mainMenuWindow)) + 5)
        p.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        p.contentView = effect
        panel = p
        state = s
        host = hosting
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

    private func fit() {
        DispatchQueue.main.async { [weak self] in
            guard let self, let p = self.panel, let h = self.host else { return }
            h.layoutSubtreeIfNeeded()
            let size = ChartWindow.panelSize(for: h)
            let next = ChartWindow.frame(size: size, anchor: self.anchor)
            if abs(p.frame.height - next.height) > 1 || abs(p.frame.width - next.width) > 1 {
                p.setFrame(next, display: true)
            }
        }
    }

    private static func panelSize(for hosting: NSHostingView<ChartView>) -> CGSize {
        hosting.frame = NSRect(origin: .zero, size: CGSize(width: ChartView.width, height: 10))
        hosting.layoutSubtreeIfNeeded()
        let fit = hosting.fittingSize
        return CGSize(width: ChartView.width, height: min(580, max(240, ceil(fit.height))))
    }

    private static func frame(size: CGSize, anchor: NSRect) -> NSRect {
        var x = anchor.midX - size.width / 2
        var y = anchor.minY - size.height - 8
        if let screen = NSScreen.screens.first(where: { $0.frame.intersects(anchor) }) ?? NSScreen.main {
            x = min(max(screen.frame.minX + 8, x), screen.frame.maxX - size.width - 8)
            y = max(screen.visibleFrame.minY + 8, y)
        }
        return NSRect(x: x, y: y, width: size.width, height: size.height)
    }

    static func firstRange(_ input: ChartInput) -> HistoryRange {
        if let st = input.series?.state {
            guard let first = st.since else { return .day }
            return input.now.timeIntervalSince(first) >= 86400 ? .week : .day
        }
        guard let h = input.series?.history else { return .week }
        if h.dayCount >= 2 { return .week }
        return (h.hourly ?? []).contains { $0 != nil } ? .day : .week
    }

    func update(key: String, input: ChartInput) {
        guard self.key == key, let state else { return }
        state.input = input
        fit()
    }

    func close() {
        guard let p = panel else { return }
        monitors.forEach { NSEvent.removeMonitor($0) }
        monitors = []
        closedKey = key
        closedAt = Date()
        panel = nil
        state = nil
        host = nil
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

    func chartTitle(for p: Pill) -> String {
        let metric = p.metric ?? p.id
        if p.source == HealthStatus.source, let m = HealthMetric(rawValue: metric) { return m.title }
        switch p.source + "/" + p.id {
        case "network/vpn": return "VPN"
        case "network/online": return "Network"
        case "system/cpu": return "CPU"
        case "system/memory": return "Memory"
        case "system/pressure": return "Memory Pressure"
        case "system/disk": return "Disk Free"
        case "system/thermal": return "Thermal State"
        case "battery/battery": return "Battery"
        case "sitting/move", "sitting/sitting": return "Sitting"
        case "weather/temperature": return "Temperature"
        case "weather/condition": return "Sky"
        default:
            let raw = (p.label ?? "").isEmpty ? metric : (p.label ?? metric)
            return raw.count <= 4 && raw == raw.uppercased() ? raw : raw.lowercased().capitalized
        }
    }

    func chartInput(_ p: Pill) -> ChartInput {
        let keeper = HistoryKeeper.shared
        let now = Date()
        let series = keeper.series(for: p, now: now)
        let health = p.source == HealthStatus.source
        let title = chartTitle(for: p)
        let missingPhone = health && !(series?.fromPhone ?? false)
        var note = "Recorded on this Mac while the pill is on the bar."
        var hint: String? = "This Mac starts recording a value once its pill is on the bar. Check back in a minute."
        if let s = series {
            if s.fromPhone, let h = s.history {
                let f = DateFormatter()
                f.dateStyle = .medium
                f.timeStyle = .short
                note = "From your iPhone, last sent " + f.string(from: h.updatedAt) + ". Stays in your iCloud and on this Mac."
                hint = nil
            } else if health {
                note = "Showing what this Mac recorded so far."
                hint = nil
            } else {
                hint = nil
            }
        }
        if missingPhone {
            hint = nil
        }
        let icon = Icons.resolve(p, set: IconPrefs.set)
        return ChartInput(title: title, icon: icon, isHealth: health, missingPhoneHistory: missingPhone, series: series,
                          goal: p.goal, note: note, hint: hint, reduced: reduced, now: now) { [weak self] in
            HistoryKeeper.shared.refreshPhone(force: true)
            self?.health?.refresh()
        }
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
                .fixedSize(horizontal: false, vertical: true)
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
