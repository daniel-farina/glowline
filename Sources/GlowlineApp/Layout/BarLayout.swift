import AppKit
import GlowlineCore
import QuartzCore

final class BarLayout: ObservableObject {
    static let shared = BarLayout()

    let probe = MenuBarProbe()
    @Published private(set) var settings = LayoutSettings()
    private var stamp: Date?
    private var checked = Date.distantPast
    private var started = false
    var onChange: (() -> Void)?

    static var path: String { (Paths.home as NSString).appendingPathComponent("layout.json") }

    func start(onChange: @escaping () -> Void) {
        self.onChange = onChange
        guard !started else { return }
        started = true
        load(force: true)
        probe.onChange = { [weak self] in self?.onChange?() }
        probe.useAccessibility = settings.useAccessibility
        probe.start()
    }

    func load(force: Bool = false) {
        let now = Date()
        if !force && now.timeIntervalSince(checked) < 1 { return }
        checked = now
        let attrs = try? FileManager.default.attributesOfItem(atPath: BarLayout.path)
        let modified = attrs?[.modificationDate] as? Date
        if !force && modified == stamp { return }
        stamp = modified
        guard let data = FileManager.default.contents(atPath: BarLayout.path),
              let loaded = try? JSONDecoder().decode(LayoutSettings.self, from: data) else {
            if modified == nil && settings != LayoutSettings() { apply(LayoutSettings()) }
            return
        }
        if loaded != settings { apply(loaded) }
    }

    private func apply(_ next: LayoutSettings) {
        settings = next
        probe.useAccessibility = next.useAccessibility
        if started { probe.refresh() }
    }

    func save(_ next: LayoutSettings) {
        guard next != settings else { return }
        apply(next)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? encoder.encode(next) else { return }
        try? FileManager.default.createDirectory(atPath: Paths.home, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        try? data.write(to: URL(fileURLWithPath: BarLayout.path), options: .atomic)
        stamp = (try? FileManager.default.attributesOfItem(atPath: BarLayout.path))?[.modificationDate] as? Date
        onChange?()
    }

    func requestAccessibility() {
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        _ = AXIsProcessTrustedWithOptions([key: true] as CFDictionary)
    }

    func plan(screen: NSScreen, pills: [Pill], width: (Pill, PillForm) -> CGFloat) -> LayoutResult {
        load()
        let state = probe.probe(for: screen)
        let items = pills.map { p in
            LayoutPill(key: p.key, zone: p.zone, urgent: p.kind.urgent, priority: p.kind.layoutPriority,
                       full: Double(width(p, .full)), compact: Double(width(p, .compact)), icon: Double(width(p, .icon)), pinned: p.pinned)
        }
        let input = LayoutInput(width: Double(screen.frame.width), occupied: state.occupied, notch: state.notch, barHidden: state.barHidden, pills: items)
        return LayoutEngine.layout(input, settings)
    }
}

extension Bar {
    func place(_ all: [Pill], reduced: Bool) {
        guard let screen = window.screen ?? NSScreen.screens.first else { return }
        let h = min(bar - 6, 22)
        var cache: [String: CALayer] = [:]
        func layer(_ p: Pill, _ form: PillForm) -> CALayer {
            let k = p.key + "\u{1f}" + form.rawValue
            if let l = cache[k] { return l }
            let l = pill(p, h, reduced: reduced, form: form)
            cache[k] = l
            return l
        }
        let plan = BarLayout.shared.plan(screen: screen, pills: all) { p, form in layer(p, form).bounds.width }
        var drawn: [(pill: Pill, form: PillForm, x: CGFloat, row: Int)] = []
        for p in all {
            guard let at = plan.placement(p.key) else { continue }
            drawn.append((p, at.form, CGFloat(at.x), at.row))
        }
        for m in plan.more {
            let zone: Zone = m.slot == .leading ? .left : (m.slot == .middle ? .center : .right)
            drawn.append((Pill.more(m.count, zone: zone, urgent: m.urgent), .full, CGFloat(m.x), m.row))
        }
        let top = H - bar + (bar - h) / 2
        let rev = LooksStore.shared.revision
        let icons = Bar.iconSet()
        var keep: Set<String> = []
        var areas: [(pill: Pill, frame: NSRect)] = []
        var fresh = 0
        for item in drawn {
            let p = item.pill
            let y = item.row == 0 ? top : H - bar - h - 4
            let prog = PillProgress.fraction(value: p.value, goal: p.goal).map { String(Int(($0 * 1000).rounded())) } ?? ""
            let sig = "\(rev)|\(p.kind.rawValue)|\(p.zone.rawValue)|\(reduced)|\(item.form.rawValue)|\(icons.rawValue)|\(p.display(as: item.form, icons: icons).signature)|\(prog)"
            let old = shown[p.key]
            let l = old?.sig == sig ? old!.layer : layer(p, item.form)
            let oldPos = old.map { $0.layer.presentation()?.position ?? $0.layer.position }
            if old != nil && old?.sig != sig { old?.layer.removeFromSuperlayer() }
            shown[p.key] = (sig, l)
            keep.insert(p.key)
            let at = CGPoint(x: (item.x * scale).rounded() / scale, y: (y * scale).rounded() / scale)
            areas.append((p, NSRect(x: at.x, y: at.y, width: l.bounds.width, height: h)))
            if old?.sig == sig {
                if l.position != at {
                    let from = l.presentation()?.position ?? l.position
                    CATransaction.begin()
                    CATransaction.setDisableActions(true)
                    l.position = at
                    CATransaction.commit()
                    if !reduced {
                        let move = CABasicAnimation(keyPath: "position")
                        move.fromValue = NSValue(point: from)
                        move.toValue = NSValue(point: at)
                        move.duration = 0.22
                        move.timingFunction = CAMediaTimingFunction(name: .easeOut)
                        l.add(move, forKey: "glide")
                    }
                }
                continue
            }
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            l.position = at
            CATransaction.commit()
            pillHost.addSublayer(l)
            if old != nil {
                let isHovered = hovered.contains(p.key)
                if isHovered { PillPainter.applyHover(l, on: true, reduced: reduced, animated: false) }
                if !reduced, let from = oldPos, from != at {
                    let move = CABasicAnimation(keyPath: "position")
                    move.fromValue = NSValue(point: from)
                    move.toValue = NSValue(point: at)
                    move.duration = 0.22
                    move.timingFunction = CAMediaTimingFunction(name: .easeOut)
                    l.add(move, forKey: "glide")
                }
                PillPainter.pop(l, hovered: isHovered, reduced: reduced)
                continue
            }
            let begin = CACurrentMediaTime() + Double(fresh) * 0.07
            fresh += 1
            PillPainter.enter(l, LooksStore.shared.pill(p.kind).entrance, at: at, begin: begin, reduced: reduced)
        }
        for (key, entry) in shown where !keep.contains(key) {
            shown[key] = nil
            hovered.remove(key)
            let gone = entry.layer
            CATransaction.begin()
            CATransaction.setCompletionBlock { gone.removeFromSuperlayer() }
            let a = CABasicAnimation(keyPath: "opacity")
            a.fromValue = gone.opacity
            a.toValue = 0
            a.duration = 0.25
            a.fillMode = .forwards
            a.isRemovedOnCompletion = false
            gone.add(a, forKey: "out")
            CATransaction.commit()
        }
        syncHits(areas)
    }
}
