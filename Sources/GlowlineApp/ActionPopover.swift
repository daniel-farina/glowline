import AppKit
import GlowlineCore
import SwiftUI

final class ActionPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    override func cancelOperation(_ sender: Any?) {
        ActionWindow.shared.close()
    }
}

private struct ActionPopoverView: View {
    static let width: CGFloat = 286

    let pill: Pill
    let detail: String?
    let actions: [PillAction]
    let age: String?
    let onRun: (PillAction) -> Void
    let onOpen: (() -> Void)?

    private var titleText: String {
        if let l = pill.label, !l.isEmpty { return l }
        return pill.text
    }

    private var statusBadge: (String, Color) {
        switch pill.kind {
        case .needs: return ("Needs input", .orange)
        case .blocked, .critical: return ("Failed", .red)
        case .working: return ("Working", .cyan)
        case .done: return ("Finished", .green)
        default: return (pill.source.capitalized, .secondary)
        }
    }

    private func symbolFor(_ title: String, hasPost: Bool) -> String {
        let low = title.lowercased()
        if low.contains("approve") || low.contains("yes") { return "checkmark.circle.fill" }
        if low.contains("deny") || low.contains("no") { return "xmark.circle.fill" }
        if low.contains("interrupt") || low.contains("stop") { return "stop.circle.fill" }
        return hasPost ? "bolt.circle.fill" : "arrow.up.right.square"
    }

    private func tintFor(_ title: String, primary: Bool) -> Color {
        let low = title.lowercased()
        if low.contains("approve") { return .green }
        if low.contains("deny") { return .red }
        if low.contains("interrupt") || low.contains("stop") { return .orange }
        return primary ? .accentColor : .primary
    }

    var body: some View {
        let badge = statusBadge
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center, spacing: 8) {
                Circle()
                    .fill(badge.1)
                    .frame(width: 8, height: 8)
                VStack(alignment: .leading, spacing: 1) {
                    Text(titleText)
                        .font(.system(size: 13.5, weight: .semibold))
                        .lineLimit(1)
                    HStack(spacing: 4) {
                        Text(badge.0)
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(badge.1)
                        Text("·")
                            .foregroundStyle(.tertiary)
                        Text(pill.source)
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                        if let age {
                            Text("· \(age)")
                                .font(.system(size: 11))
                                .foregroundStyle(.tertiary)
                        }
                    }
                }
                Spacer(minLength: 0)
            }

            if let detail, !detail.isEmpty {
                Text(detail)
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .lineLimit(4)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(8)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(Color.primary.opacity(0.05))
                    )
            }

            if !actions.isEmpty {
                VStack(spacing: 6) {
                    ForEach(Array(actions.enumerated()), id: \.offset) { idx, a in
                        let tint = tintFor(a.title, primary: idx == 0)
                        Button {
                            onRun(a)
                        } label: {
                            HStack(spacing: 7) {
                                Image(systemName: symbolFor(a.title, hasPost: a.post != nil))
                                    .font(.system(size: 12.5, weight: .semibold))
                                    .foregroundStyle(tint)
                                Text(a.title)
                                    .font(.system(size: 12.5, weight: .medium))
                                    .foregroundStyle(.primary)
                                Spacer()
                            }
                            .padding(.horizontal, 10)
                            .frame(height: 30)
                            .background(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(tint.opacity(idx == 0 ? 0.14 : 0.06))
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .strokeBorder(tint.opacity(idx == 0 ? 0.35 : 0.14), lineWidth: 1)
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
            } else if let onOpen {
                Button(action: onOpen) {
                    HStack(spacing: 7) {
                        Image(systemName: "arrow.up.right.square")
                            .font(.system(size: 12.5, weight: .semibold))
                        Text("Open")
                            .font(.system(size: 12.5, weight: .medium))
                        Spacer()
                    }
                    .padding(.horizontal, 10)
                    .frame(height: 30)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(Color.accentColor.opacity(0.14))
                    )
                }
                .buttonStyle(.plain)
            }
        }
        .padding(13)
        .frame(width: Self.width)
    }
}

final class ActionWindow {
    static let shared = ActionWindow()

    private var panel: ActionPanel?
    private var currentKey: String?
    private var monitors: [Any] = []
    private var closedAt: Date = .distantPast

    func toggle(pill: Pill, detail: String?, actions: [PillAction], age: String?, anchor: NSRect, reduced: Bool,
                onRun: @escaping (PillAction) -> Void, onOpen: (() -> Void)?) {
        if let p = panel, p.isVisible, currentKey == pill.key {
            close()
            return
        }
        if panel == nil, currentKey == pill.key, Date().timeIntervalSince(closedAt) < 0.25 {
            return
        }
        close()
        currentKey = pill.key

        let view = ActionPopoverView(
            pill: pill,
            detail: detail,
            actions: actions,
            age: age,
            onRun: { [weak self] a in
                self?.close()
                onRun(a)
            },
            onOpen: onOpen.map { fn in
                { [weak self] in
                    self?.close()
                    fn()
                }
            }
        )
        let hosting = NSHostingView(rootView: view)
        hosting.frame = NSRect(origin: .zero, size: CGSize(width: ActionPopoverView.width, height: 10))
        hosting.layoutSubtreeIfNeeded()
        let fit = hosting.fittingSize
        let size = CGSize(width: ActionPopoverView.width, height: min(360, max(96, ceil(fit.height))))
        hosting.frame = NSRect(origin: .zero, size: size)
        hosting.autoresizingMask = [.width, .height]

        let effect = NSVisualEffectView(frame: NSRect(origin: .zero, size: size))
        effect.material = .popover
        effect.state = .active
        effect.blendingMode = .behindWindow
        effect.wantsLayer = true
        effect.layer?.cornerRadius = 14
        effect.layer?.masksToBounds = true
        effect.addSubview(hosting)

        var x = anchor.midX - size.width / 2
        var y = anchor.minY - size.height - 8
        if let screen = NSScreen.screens.first(where: { $0.frame.intersects(anchor) }) ?? NSScreen.main {
            x = min(max(screen.frame.minX + 8, x), screen.frame.maxX - size.width - 8)
            y = max(screen.visibleFrame.minY + 8, y)
        }
        let rect = NSRect(x: x, y: y, width: size.width, height: size.height)

        let p = ActionPanel(contentRect: rect, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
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
        p.alphaValue = reduced ? 1 : 0
        p.makeKeyAndOrderFront(nil)
        if !reduced {
            NSAnimationContext.runAnimationGroup { c in
                c.duration = 0.12
                p.animator().alphaValue = 1
            }
        }
        if let m = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown], handler: { [weak self] _ in self?.close() }) {
            monitors.append(m)
        }
        if let m = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .keyDown], handler: { [weak self] event in
            guard let self, let open = self.panel else { return event }
            if event.type == .keyDown {
                if event.keyCode == 53 { self.close(); return nil }
                return event
            }
            if event.window !== open { self.close() }
            return event
        }) {
            monitors.append(m)
        }
    }

    func close() {
        guard let p = panel else { return }
        monitors.forEach { NSEvent.removeMonitor($0) }
        monitors = []
        closedAt = Date()
        panel = nil
        p.orderOut(nil)
        p.close()
    }
}

extension Controller {
    func showActionPopover(_ p: Pill) {
        let anchor = popoverAnchor(for: p)
        let actions = pillActions[p.key] ?? []
        let detail = pillDetail[p.key]
        let age = updated[p.key].map { Actions.age(Date().timeIntervalSince($0)) }
        let onOpen: (() -> Void)? = Actions.url(p.open) != nil ? { [weak self] in _ = self?.openLink(p.open) } : nil
        ActionWindow.shared.toggle(
            pill: p,
            detail: detail,
            actions: actions,
            age: age,
            anchor: anchor,
            reduced: reduced,
            onRun: { [weak self] a in self?.runAction(a) },
            onOpen: onOpen
        )
    }
}
