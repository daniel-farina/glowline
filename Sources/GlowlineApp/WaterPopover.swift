import AppKit
import GlowlineCore
import GlowlineHealthKit
import SwiftUI

final class WaterPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    override func cancelOperation(_ sender: Any?) {
        WaterWindow.shared.close()
    }
}

final class WaterState: ObservableObject {
    @Published var total: Double
    @Published var goal: Double
    @Published var presets: [WaterPreset]
    @Published var glass: Double
    @Published var undoAmount: Double?
    @Published var canChart: Bool
    @Published var reduced: Bool
    @Published var customInput = ""
    @Published var confirmation: String? {
        didSet { onSizeChange?() }
    }
    @Published var errorMessage: String? {
        didSet { onSizeChange?() }
    }

    var onLog: (Double) -> String?
    var onUndo: () -> (ok: Bool, message: String)
    var onChart: () -> Void
    var onUnit: (() -> [WaterPreset])?
    @Published var unit = WaterUnit.current
    var onSizeChange: (() -> Void)?

    private var clearNotice: DispatchWorkItem?

    init(total: Double, goal: Double, presets: [WaterPreset], glass: Double, undoAmount: Double?, canChart: Bool, reduced: Bool,
         onLog: @escaping (Double) -> String?, onUndo: @escaping () -> (ok: Bool, message: String), onChart: @escaping () -> Void) {
        self.total = total
        self.goal = goal
        self.presets = presets
        self.glass = glass
        self.undoAmount = undoAmount
        self.canChart = canChart
        self.reduced = reduced
        self.onLog = onLog
        self.onUndo = onUndo
        self.onChart = onChart
    }

    var progress: Double {
        guard goal > 0 else { return 0 }
        return max(0, total / goal)
    }

    var percent: Int {
        Int((progress * 100).rounded())
    }

    var goalMet: Bool {
        goal > 0 && total >= goal
    }

    func totalLabel(locale: Locale = WaterUnit.locale()) -> String {
        if locale.measurementSystem == .us {
            let cur = Int((total / WaterAmount.ounce).rounded())
            let target = Int((goal / WaterAmount.ounce).rounded())
            return "\(cur) / \(target) fl oz"
        }
        return String(format: "%.1f L / %.1f L", total / 1000, goal / 1000)
    }

    func switchUnit() {
        WaterUnit.current = WaterUnit.current.flipped
        unit = WaterUnit.current
        if let fresh = onUnit?() { presets = fresh }
        onSizeChange?()
    }

    func logAmount(_ milliliters: Double) {
        if let problem = onLog(milliliters) {
            showError(problem)
            return
        }
        total += milliliters
        undoAmount = milliliters
        showConfirmation("Logged +\(WaterAmount.short(milliliters))")
    }

    func submitCustom() {
        let trimmed = customInput.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return }
        guard let ml = WaterAmount.parse(trimmed, glass: glass) else {
            showError("Enter an amount like 750ml, 1.5l, 12oz, or sip")
            return
        }
        if let problem = onLog(ml) {
            showError(problem)
            return
        }
        customInput = ""
        total += ml
        undoAmount = ml
        showConfirmation("Logged +\(WaterAmount.short(ml))")
    }

    func undoLast() {
        let result = onUndo()
        if result.ok {
            if let amount = undoAmount {
                total = max(0, total - amount)
            }
            undoAmount = nil
            showConfirmation(result.message)
        } else {
            showError(result.message)
        }
    }

    private func showConfirmation(_ text: String) {
        clearNotice?.cancel()
        errorMessage = nil
        confirmation = text
        let work = DispatchWorkItem { [weak self] in
            self?.confirmation = nil
        }
        clearNotice = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.2, execute: work)
    }

    private func showError(_ text: String) {
        clearNotice?.cancel()
        confirmation = nil
        errorMessage = text
        let work = DispatchWorkItem { [weak self] in
            self?.errorMessage = nil
        }
        clearNotice = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 3.5, execute: work)
    }
}

private enum WaterSymbol {
    static func resolve(_ name: String) -> String {
        NSImage(systemSymbolName: name, accessibilityDescription: nil) != nil ? name : "drop.fill"
    }
}

private struct WaterPresetButton: View {
    let preset: WaterPreset
    let action: () -> Void
    @State private var hovered = false

    private var shortAmount: String {
        WaterAmount.short(preset.milliliters)
    }

    private var showsSubtitle: Bool {
        preset.label.caseInsensitiveCompare(shortAmount) != .orderedSame
    }

    var body: some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Image(systemName: WaterSymbol.resolve(preset.symbol))
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(Color.accentColor)
                    .frame(height: 18)
                Text(preset.label)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.82)
                if showsSubtitle {
                    Text(shortAmount)
                        .font(.system(size: 10.5))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: 62)
            .padding(.horizontal, 6)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(hovered ? Color.accentColor.opacity(0.12) : Color.primary.opacity(0.045))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(hovered ? Color.accentColor.opacity(0.35) : Color.primary.opacity(0.09), lineWidth: 0.75)
            )
            .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { hovered = $0 }
    }
}

struct WaterPopoverView: View {
    static let width: CGFloat = 340
    @ObservedObject var state: WaterState

    private let columns = [
        GridItem(.flexible(), spacing: 8),
        GridItem(.flexible(), spacing: 8),
        GridItem(.flexible(), spacing: 8),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            header
            progressBar
            presetGrid
            customRow
            if let confirmation = state.confirmation {
                feedbackRow(text: confirmation, symbol: "checkmark.circle.fill", tint: .green)
            } else if let error = state.errorMessage {
                feedbackRow(text: error, symbol: "exclamationmark.triangle.fill", tint: .orange)
            }
            Divider()
            footer
        }
        .padding(14)
        .frame(width: WaterPopoverView.width)
    }

    private var header: some View {
        HStack(spacing: 8) {
            Image(systemName: "drop.fill")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(state.goalMet ? Color.green : Color.accentColor)
            Text("Water")
                .font(.headline)
            Spacer()
            Text(state.totalLabel())
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.secondary)
                .monospacedDigit()
            Button(state.unit.short) { state.switchUnit() }
                .buttonStyle(.bordered)
                .controlSize(.mini)
                .help(state.unit.resolved() == .us ? "Showing fluid ounces. Click for liters." : "Showing liters. Click for fluid ounces.")
            Text("\(state.percent)%")
                .font(.system(size: 11, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(state.goalMet ? Color.green : Color.accentColor)
                .padding(.horizontal, 7)
                .padding(.vertical, 2)
                .background(
                    Capsule()
                        .fill((state.goalMet ? Color.green : Color.accentColor).opacity(0.15))
                )
        }
    }

    private var progressBar: some View {
        GeometryReader { geo in
            let fraction = min(1, max(0, state.progress))
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Color.primary.opacity(0.08))
                Capsule()
                    .fill(
                        state.goalMet
                            ? LinearGradient(colors: [.green, .mint], startPoint: .leading, endPoint: .trailing)
                            : LinearGradient(colors: [.cyan, .blue], startPoint: .leading, endPoint: .trailing)
                    )
                    .frame(width: fraction > 0 ? max(6, geo.size.width * fraction) : 0)
                    .animation(state.reduced ? nil : .easeOut(duration: 0.25), value: fraction)
            }
        }
        .frame(height: 6)
    }

    private var presetGrid: some View {
        LazyVGrid(columns: columns, spacing: 8) {
            ForEach(state.presets) { preset in
                WaterPresetButton(preset: preset) {
                    state.logAmount(preset.milliliters)
                }
            }
        }
    }

    private var customRow: some View {
        HStack(spacing: 8) {
            TextField("Custom (e.g. 750ml, 1.5l, 12oz)", text: $state.customInput)
                .textFieldStyle(.roundedBorder)
                .font(.system(size: 12))
                .onSubmit { state.submitCustom() }
            Button("Log") { state.submitCustom() }
                .buttonStyle(.borderedProminent)
                .controlSize(.regular)
                .disabled(state.customInput.trimmingCharacters(in: .whitespaces).isEmpty)
        }
    }

    private func feedbackRow(text: String, symbol: String, tint: Color) -> some View {
        HStack(spacing: 6) {
            Image(systemName: symbol)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(tint)
            Text(text)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(tint)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .transition(.opacity)
    }

    private var footer: some View {
        HStack(spacing: 8) {
            Button {
                state.undoLast()
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "arrow.uturn.backward")
                        .font(.system(size: 11, weight: .medium))
                    if let undo = state.undoAmount {
                        Text("Undo \(WaterAmount.short(undo))")
                    } else {
                        Text("Undo Last")
                    }
                }
                .font(.system(size: 11.5, weight: .medium))
            }
            .buttonStyle(.borderless)
            .foregroundStyle(state.undoAmount == nil ? Color.secondary.opacity(0.5) : Color.primary)
            .disabled(state.undoAmount == nil)

            Spacer()

            Button {
                WaterWindow.shared.close()
                state.onChart()
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "chart.xyaxis.line")
                        .font(.system(size: 11, weight: .medium))
                    Text("History Chart")
                }
                .font(.system(size: 11.5, weight: .medium))
            }
            .buttonStyle(.borderless)
            .foregroundStyle(state.canChart ? Color.accentColor : Color.secondary.opacity(0.5))
            .disabled(!state.canChart)
        }
    }
}

final class WaterWindow {
    static let shared = WaterWindow()

    private var panel: WaterPanel?
    private var state: WaterState?
    private var host: NSHostingView<WaterPopoverView>?
    private var anchor: NSRect = .zero
    private var monitors: [Any] = []
    private var closedAt = Date.distantPast

    var isOpen: Bool { panel != nil }

    func toggle(state: WaterState, anchor: NSRect) {
        if isOpen {
            close()
            return
        }
        if Date().timeIntervalSince(closedAt) < 0.4 { return }
        ChartWindow.shared.close()
        FocusWindow.shared.close()
        close()
        self.anchor = anchor
        state.onSizeChange = { [weak self] in self?.fit() }
        let hosting = NSHostingView(rootView: WaterPopoverView(state: state))
        let size = WaterWindow.panelSize(for: hosting)
        let frame = WaterWindow.frame(size: size, anchor: anchor)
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
        let p = WaterPanel(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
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

    func update(total: Double, goal: Double, presets: [WaterPreset], glass: Double, undoAmount: Double?, canChart: Bool) {
        guard let state else { return }
        state.total = total
        state.goal = goal
        state.presets = presets
        state.glass = glass
        state.undoAmount = undoAmount
        state.canChart = canChart
        fit()
    }

    private func fit() {
        DispatchQueue.main.async { [weak self] in
            guard let self, let p = self.panel, let h = self.host else { return }
            h.layoutSubtreeIfNeeded()
            let size = WaterWindow.panelSize(for: h)
            let next = WaterWindow.frame(size: size, anchor: self.anchor)
            if abs(p.frame.height - next.height) > 1 || abs(p.frame.width - next.width) > 1 {
                p.setFrame(next, display: true)
            }
        }
    }

    private static func panelSize(for hosting: NSHostingView<WaterPopoverView>) -> CGSize {
        hosting.frame = NSRect(origin: .zero, size: CGSize(width: WaterPopoverView.width, height: 10))
        hosting.layoutSubtreeIfNeeded()
        let fit = hosting.fittingSize
        return CGSize(width: WaterPopoverView.width, height: min(560, max(200, ceil(fit.height))))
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
    func showWaterPopover(_ p: Pill) {
        let anchor = popoverAnchor(for: p)
        let undoAmount = health.flatMap { IntakeQueue.lastUndoable($0.entries)?.milliliters }
        let state = WaterState(
            total: waterCurrentMilliliters,
            goal: waterGoal,
            presets: waterPresets,
            glass: waterGlass,
            undoAmount: undoAmount,
            canChart: canChart(p),
            reduced: reduced,
            onLog: { [weak self] ml in
                self?.logWaterFromPopover(ml)
            },
            onUndo: { [weak self] in
                guard let self else { return (false, "Unavailable") }
                let reply = self.undoWater()
                if reply["ok"] as? Bool == true {
                    let amount = reply["undoing"] as? Double ?? 0
                    return (true, "Undid \(WaterAmount.short(amount))")
                }
                let err = reply["error"] as? String ?? "No water entry to undo."
                return (false, err)
            },
            onChart: { [weak self] in
                guard let self else { return }
                let live = self.store.snapshot().pills.first { $0.key == p.key } ?? p
                self.showChart(live)
            }
        )
        state.onUnit = { [weak self] in
            guard let self else { return [] }
            self.settings.d.set(WaterUnit.current.rawValue, forKey: WaterUnit.key)
            self.health?.refreshUnits()
            return self.waterPresets
        }
        WaterWindow.shared.toggle(state: state, anchor: anchor)
    }

    func refreshWaterPopover() {
        guard WaterWindow.shared.isOpen else { return }
        let undoAmount = health.flatMap { IntakeQueue.lastUndoable($0.entries)?.milliliters }
        let pill = store.snapshot().pills.first { $0.source == HealthStatus.source && $0.id == WaterAmount.metric }
        WaterWindow.shared.update(
            total: waterCurrentMilliliters,
            goal: waterGoal,
            presets: waterPresets,
            glass: waterGlass,
            undoAmount: undoAmount,
            canChart: pill.map { canChart($0) } ?? false
        )
    }

    func logWaterFromPopover(_ milliliters: Double) -> String? {
        guard let health else { return "Health from iPhone is not available." }
        let before = waterCurrentMilliliters
        if let problem = health.logWater(milliliters) {
            return problem.contains("signed") ? "Logging water needs the signed build." : "Turn on Health from iPhone first."
        }
        celebrateWaterGoal(before: before, added: milliliters)
        return nil
    }

    func popoverAnchor(for p: Pill) -> NSRect {
        if let frame = bars.compactMap({ $0.hits[p.key]?.frame }).first { return frame }
        let at = NSEvent.mouseLocation
        return NSRect(x: at.x - 20, y: at.y - 4, width: 40, height: 8)
    }
}
