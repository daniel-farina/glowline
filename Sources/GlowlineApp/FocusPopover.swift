import AppKit
import GlowlineCore
import SwiftUI

final class FocusPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    override func cancelOperation(_ sender: Any?) {
        FocusWindow.shared.close()
    }
}

final class FocusState: ObservableObject {
    @Published var phase: FocusTimer.Phase
    @Published var paused: Bool
    @Published var remaining: TimeInterval
    @Published var length: TimeInterval
    @Published var completed: Int
    let reduced: Bool
    var onAction: (FocusAction) -> Void
    var onSizeChange: (() -> Void)?

    init(timer: FocusTimer, now: Date = Date(), reduced: Bool, onAction: @escaping (FocusAction) -> Void) {
        self.phase = timer.phase
        self.paused = timer.paused
        self.remaining = timer.remaining(now: now)
        self.length = timer.length
        self.completed = timer.completed
        self.reduced = reduced
        self.onAction = onAction
    }

    var running: Bool {
        phase != .idle
    }

    var phaseTitle: String {
        if !running { return "Ready" }
        if paused { return "Paused" }
        return phase == .focus ? "Focus" : "Break"
    }

    var phaseSymbol: String {
        if !running { return "timer" }
        if paused { return "pause.circle.fill" }
        return phase == .focus ? "scope" : "cup.and.saucer.fill"
    }

    var phaseColor: Color {
        if !running { return .secondary }
        if paused { return .orange }
        return phase == .focus ? .accentColor : .green
    }

    var countdownText: String {
        running ? ReadingFormat.countdown(remaining) : "00:00"
    }

    var progress: Double {
        guard running, length > 0 else { return 0 }
        return min(1, max(0, 1 - (remaining / length)))
    }

    func sync(with timer: FocusTimer, now: Date = Date()) {
        let wasRunning = running
        phase = timer.phase
        paused = timer.paused
        remaining = timer.remaining(now: now)
        length = timer.length
        completed = timer.completed
        if running != wasRunning { onSizeChange?() }
    }
}

private struct FocusPresetChip: View {
    let title: String
    let tint: Color
    let action: () -> Void
    @State private var hovered = false

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(hovered ? tint : .primary)
                .frame(maxWidth: .infinity)
                .frame(height: 28)
                .background(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(hovered ? tint.opacity(0.14) : Color.primary.opacity(0.05))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .strokeBorder(hovered ? tint.opacity(0.4) : Color.primary.opacity(0.1), lineWidth: 0.75)
                )
                .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { hovered = $0 }
    }
}

struct FocusPopoverView: View {
    static let width: CGFloat = 280
    @ObservedObject var state: FocusState

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            header
            countdownSection
            if state.running {
                activeControls
            }
            Divider()
            quickStartSection
        }
        .padding(14)
        .frame(width: FocusPopoverView.width)
    }

    private var header: some View {
        HStack(spacing: 7) {
            Image(systemName: state.phaseSymbol)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(state.phaseColor)
            Text(state.phaseTitle)
                .font(.headline)
                .foregroundStyle(state.running ? .primary : .secondary)
            Spacer()
            if state.completed > 0 {
                Text("\(state.completed) done")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(Color.primary.opacity(0.06)))
            }
        }
    }

    private var countdownSection: some View {
        VStack(spacing: 8) {
            Text(state.countdownText)
                .font(.system(size: 38, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(state.running ? .primary : .secondary)
                .frame(maxWidth: .infinity, alignment: .center)
            if state.running {
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(Color.primary.opacity(0.08))
                        Capsule()
                            .fill(state.phaseColor)
                            .frame(width: state.progress > 0 ? max(4, geo.size.width * state.progress) : 0)
                            .animation(state.reduced ? nil : .linear(duration: 0.3), value: state.progress)
                    }
                }
                .frame(height: 5)
            }
        }
    }

    private var activeControls: some View {
        HStack(spacing: 8) {
            Button {
                state.onAction(state.paused ? .resume : .pause)
            } label: {
                Label(state.paused ? "Resume" : "Pause", systemImage: state.paused ? "play.fill" : "pause.fill")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.regular)

            Button {
                state.onAction(.cancel)
            } label: {
                Label("Stop", systemImage: "stop.fill")
            }
            .buttonStyle(.bordered)
            .controlSize(.regular)
        }
    }

    private var quickStartSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            VStack(alignment: .leading, spacing: 5) {
                Text("Focus")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.secondary)
                HStack(spacing: 6) {
                    FocusPresetChip(title: "15m", tint: .accentColor) { state.onAction(.start(minutes: 15)) }
                    FocusPresetChip(title: "25m", tint: .accentColor) { state.onAction(.start(minutes: 25)) }
                    FocusPresetChip(title: "50m", tint: .accentColor) { state.onAction(.start(minutes: 50)) }
                }
            }
            VStack(alignment: .leading, spacing: 5) {
                Text("Break")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.secondary)
                HStack(spacing: 6) {
                    FocusPresetChip(title: "5m", tint: .green) { state.onAction(.rest(minutes: 5)) }
                    FocusPresetChip(title: "15m", tint: .green) { state.onAction(.rest(minutes: 15)) }
                }
            }
        }
    }
}

final class FocusWindow {
    static let shared = FocusWindow()

    private var panel: FocusPanel?
    private var state: FocusState?
    private var host: NSHostingView<FocusPopoverView>?
    private var anchor: NSRect = .zero
    private var monitors: [Any] = []
    private var ticker: Timer?
    private var closedAt = Date.distantPast

    var isOpen: Bool { panel != nil }

    func toggle(state: FocusState, anchor: NSRect, readTimer: @escaping () -> FocusTimer?) {
        if isOpen {
            close()
            return
        }
        if Date().timeIntervalSince(closedAt) < 0.4 { return }
        ChartWindow.shared.close()
        WaterWindow.shared.close()
        close()
        self.anchor = anchor
        state.onSizeChange = { [weak self] in self?.fit() }
        let hosting = NSHostingView(rootView: FocusPopoverView(state: state))
        let size = FocusWindow.panelSize(for: hosting)
        let frame = FocusWindow.frame(size: size, anchor: anchor)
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
        let p = FocusPanel(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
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
        self.state = state
        host = hosting
        p.alphaValue = state.reduced ? 1 : 0
        p.makeKeyAndOrderFront(nil)
        if !state.reduced {
            NSAnimationContext.runAnimationGroup { c in
                c.duration = 0.14
                p.animator().alphaValue = 1
            }
        }
        ticker = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            guard let self, let timer = readTimer() else { return }
            self.state?.sync(with: timer)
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

    func sync(with timer: FocusTimer) {
        state?.sync(with: timer)
    }

    private func fit() {
        DispatchQueue.main.async { [weak self] in
            guard let self, let p = self.panel, let h = self.host else { return }
            h.layoutSubtreeIfNeeded()
            let size = FocusWindow.panelSize(for: h)
            let next = FocusWindow.frame(size: size, anchor: self.anchor)
            if abs(p.frame.height - next.height) > 1 || abs(p.frame.width - next.width) > 1 {
                p.setFrame(next, display: true)
            }
        }
    }

    private static func panelSize(for hosting: NSHostingView<FocusPopoverView>) -> CGSize {
        hosting.frame = NSRect(origin: .zero, size: CGSize(width: FocusPopoverView.width, height: 10))
        hosting.layoutSubtreeIfNeeded()
        let fit = hosting.fittingSize
        return CGSize(width: FocusPopoverView.width, height: min(440, max(160, ceil(fit.height))))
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

    func close() {
        guard let p = panel else { return }
        ticker?.invalidate()
        ticker = nil
        monitors.forEach { NSEvent.removeMonitor($0) }
        monitors = []
        closedAt = Date()
        panel = nil
        state = nil
        host = nil
        p.orderOut(nil)
        p.close()
    }
}

extension Controller {
    func showFocusPopover(_ p: Pill) {
        guard let focus else { return }
        let anchor = popoverAnchor(for: p)
        let state = FocusState(timer: focus.timer, reduced: reduced) { [weak self] action in
            guard let self else { return }
            _ = self.control(.focus(action))
            if let live = self.focus?.timer {
                FocusWindow.shared.sync(with: live)
            }
        }
        FocusWindow.shared.toggle(state: state, anchor: anchor) { [weak self] in
            self?.focus?.timer
        }
    }
}
