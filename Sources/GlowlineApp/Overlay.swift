import AppKit
import GlowlineCore
import QuartzCore

func rgb(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: r / 255, green: g / 255, blue: b / 255, alpha: a)
}

func fade(_ c: CGColor, _ a: CGFloat) -> CGColor { c.copy(alpha: a) ?? c }

let cyan = rgb(0, 240, 255)
let magenta = rgb(255, 40, 200)
let yellow = rgb(255, 230, 40)
let green = rgb(60, 255, 150)
let red = rgb(255, 40, 70)
let violet = rgb(140, 90, 255)
let amber = rgb(255, 180, 40)
let orange = rgb(255, 120, 40)
let white = rgb(255, 255, 255)
let clear = rgb(0, 0, 0, 0)
let ink = rgb(8, 8, 14, 0.92)

func tint(_ kind: Kind) -> CGColor {
    switch kind {
    case .critical, .blocked: return red
    case .needs: return amber
    case .working: return cyan
    case .done: return green
    case .magenta: return magenta
    case .violet: return violet
    case .info: return rgb(170, 170, 180)
    }
}

func loop(_ key: String, _ from: Any, _ to: Any, _ dur: CFTimeInterval, reverse: Bool = false, ease: CAMediaTimingFunctionName = .linear) -> CABasicAnimation {
    let a = CABasicAnimation(keyPath: key)
    a.fromValue = from
    a.toValue = to
    a.duration = dur
    a.autoreverses = reverse
    a.repeatCount = .infinity
    a.timingFunction = CAMediaTimingFunction(name: ease)
    return a
}

final class Bar {
    static let live = NSHashTable<Bar>.weakObjects()

    static func refreshAll() {
        for b in live.allObjects { b.refresh() }
    }

    static func previewAll(_ look: StripLook, seconds: Double) {
        for b in live.allObjects { b.preview(look, seconds: seconds) }
    }

    static func previewAll(_ kind: Kind, seconds: Double) {
        for b in live.allObjects { b.preview(kind, seconds: seconds) }
    }

    let window: NSPanel
    let root: CALayer
    let stripHost = CALayer()
    let pillHost = CALayer()
    let W: CGFloat
    let H: CGFloat
    let bar: CGFloat
    let scale: CGFloat
    var shown: [String: (sig: String, layer: CALayer)] = [:]
    private var lastStrip: (effect: Effect, reduced: Bool, extra: CGFloat)?
    private var lastPills: (pills: [Pill], reduced: Bool)?
    private var segmentSig = ""
    private var token = 0
    private var sample: CALayer?

    init(screen: NSScreen) {
        let f = screen.frame
        bar = max(f.maxY - screen.visibleFrame.maxY, 24)
        W = f.width
        H = bar + 40
        scale = screen.backingScaleFactor
        window = NSPanel(contentRect: NSRect(x: f.minX, y: f.maxY - H, width: W, height: H), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.ignoresMouseEvents = true
        window.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.mainMenuWindow)) + 2)
        window.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        window.isReleasedWhenClosed = false
        let view = NSView(frame: NSRect(x: 0, y: 0, width: W, height: H))
        view.wantsLayer = true
        window.contentView = view
        root = view.layer ?? CALayer()
        stripHost.frame = root.bounds
        pillHost.frame = root.bounds
        root.addSublayer(stripHost)
        root.addSublayer(pillHost)
        window.orderFrontRegardless()
        Bar.live.add(self)
    }

    func setHidden(_ hidden: Bool) {
        if hidden { window.orderOut(nil) } else { window.orderFrontRegardless() }
    }

    private var painter: StripPainter { StripPainter(host: stripHost, width: W, height: H) }

    private func segmentColors() -> [CGColor] {
        (lastPills?.pills ?? []).filter { $0.zone == .center }.map { tint($0.kind) }
    }

    func strip(_ effect: Effect, reduced: Bool, extra e: CGFloat) {
        token += 1
        lastStrip = (effect, reduced, e)
        painter.draw(LooksStore.shared.strip(effect), reduced: reduced, extra: e, segments: segmentColors())
    }

    func refresh() {
        if let s = lastStrip { strip(s.effect, reduced: s.reduced, extra: s.extra) }
        if let p = lastPills { pills(p.pills, reduced: p.reduced) }
    }

    func preview(_ look: StripLook, seconds: Double) {
        token += 1
        let mine = token
        painter.draw(look, reduced: lastStrip?.reduced ?? false, extra: lastStrip?.extra ?? 0, segments: segmentColors())
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { [weak self] in
            guard let self, self.token == mine else { return }
            if let s = self.lastStrip {
                self.strip(s.effect, reduced: s.reduced, extra: s.extra)
            } else {
                self.stripHost.sublayers?.forEach { $0.removeFromSuperlayer() }
            }
        }
    }

    func preview(_ kind: Kind, seconds: Double) {
        sample?.removeFromSuperlayer()
        let h = min(bar - 6, 22)
        let reduced = lastStrip?.reduced ?? false
        let layer = pill(Pill.sample(kind), h, reduced: reduced)
        let at = CGPoint(x: (W - layer.bounds.width) / 2, y: H - bar - h - 8)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer.position = at
        CATransaction.commit()
        pillHost.addSublayer(layer)
        PillPainter.enter(layer, LooksStore.shared.pill(kind).entrance, at: at, begin: CACurrentMediaTime(), reduced: reduced)
        sample = layer
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { [weak self, weak layer] in
            layer?.removeFromSuperlayer()
            if self?.sample === layer { self?.sample = nil }
        }
    }

    func pill(_ p: Pill, _ h: CGFloat, reduced: Bool) -> CALayer {
        let c = tint(p.kind)
        let side = p.zone != .center
        let font = NSFont.monospacedSystemFont(ofSize: 11, weight: .semibold)
        let str = NSAttributedString(string: p.text.uppercased(), attributes: [.font: font, .foregroundColor: NSColor(white: 0.96, alpha: 1), .kern: 0.6])
        return PillPainter(scale: scale).make(text: str, color: c, side: side, height: h, look: LooksStore.shared.pill(p.kind), reduced: reduced, seed: p.text.count)
    }

    func pills(_ all: [Pill], reduced: Bool) {
        lastPills = (all, reduced)
        let rev = LooksStore.shared.revision
        let segs = all.filter { $0.zone == .center }.map(\.kind.rawValue).joined(separator: ",")
        if segs != segmentSig {
            segmentSig = segs
            if let s = lastStrip, LooksStore.shared.strip(s.effect).style == "segments" {
                painter.draw(LooksStore.shared.strip(s.effect), reduced: s.reduced, extra: s.extra, segments: segmentColors())
            }
        }
        let h = min(bar - 6, 22)
        let y = H - bar + (bar - h) / 2
        let gap: CGFloat = 10
        var keep: Set<String> = []
        var fresh = 0
        for zone in Zone.allCases {
            let cap = W * (zone == .center ? 0.40 : 0.22)
            var row: [(Kind, CALayer, Bool)] = []
            var total: CGFloat = 0
            for p in all where p.zone == zone {
                let sig = "\(rev)|\(p.kind.rawValue)|\(p.zone.rawValue)|\(reduced)|\(p.text)"
                let old = shown[p.key]
                let layer = old?.sig == sig ? old!.layer : pill(p, h, reduced: reduced)
                let need = layer.bounds.width + (row.isEmpty ? 0 : gap)
                if total + need > cap { continue }
                total += need
                row.append((p.kind, layer, old?.sig != sig))
                if old != nil && old?.sig != sig { old?.layer.removeFromSuperlayer() }
                shown[p.key] = (sig, layer)
                keep.insert(p.key)
            }
            var x: CGFloat
            switch zone {
            case .center: x = (W - total) / 2
            case .left: x = W * 0.29 - total
            case .right: x = W * 0.71
            }
            for (kind, layer, isNew) in row {
                let at = CGPoint(x: x, y: y)
                x += layer.bounds.width + gap
                if !isNew {
                    layer.position = at
                    continue
                }
                CATransaction.begin()
                CATransaction.setDisableActions(true)
                layer.position = at
                CATransaction.commit()
                pillHost.addSublayer(layer)
                let begin = CACurrentMediaTime() + Double(fresh) * 0.07
                fresh += 1
                PillPainter.enter(layer, LooksStore.shared.pill(kind).entrance, at: at, begin: begin, reduced: reduced)
            }
        }
        for (key, entry) in shown where !keep.contains(key) {
            shown[key] = nil
            let layer = entry.layer
            CATransaction.begin()
            CATransaction.setCompletionBlock { layer.removeFromSuperlayer() }
            let a = CABasicAnimation(keyPath: "opacity")
            a.fromValue = layer.opacity
            a.toValue = 0
            a.duration = 0.25
            a.fillMode = .forwards
            a.isRemovedOnCompletion = false
            layer.add(a, forKey: "out")
            CATransaction.commit()
        }
    }
}
