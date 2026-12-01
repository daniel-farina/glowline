import AppKit
import GlowlineCore
import QuartzCore

final class Bar {
    static let live = NSHashTable<Bar>.weakObjects()

    static func refreshAll() {
        for b in live.allObjects { b.refresh() }
    }

    static func previewAll(_ look: StripLook, seconds: Double) {
        for b in live.allObjects { b.preview(look, seconds: seconds) }
    }

    static var clickable: () -> Bool = { false }
    static var onClick: ((Pill) -> Void)?
    static var onMenu: ((Pill, NSEvent, NSView) -> Void)?
    static var tipText: ((Pill) -> String?)?

    static func previewAll(_ kind: Kind, seconds: Double) {
        for b in live.allObjects { b.preview(kind, seconds: seconds) }
    }

    static func hover(key: String, on: Bool, from view: NSView? = nil) {
        for b in live.allObjects {
            if on, let view, b.hits[key]?.hit !== view { continue }
            b.setHover(key: key, on: on)
        }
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
    var hits: [String: HitPanel] = [:]
    var hovered: Set<String> = []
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

    static var iconSet: () -> IconSet = { IconPrefs.set }

    func pill(_ p: Pill, _ h: CGFloat, reduced: Bool, form: PillForm = .full) -> CALayer {
        PillPainter(scale: scale).make(p, form: form, icons: Bar.iconSet(), height: h, look: LooksStore.shared.pill(p.kind), reduced: reduced)
    }

    func setHover(key: String, on: Bool) {
        if on {
            hovered.insert(key)
        } else {
            hovered.remove(key)
        }
        guard let entry = shown[key] else { return }
        let reduced = lastPills?.reduced ?? lastStrip?.reduced ?? false
        PillPainter.applyHover(entry.layer, on: on, reduced: reduced)
    }

    func pills(_ all: [Pill], reduced: Bool) {
        lastPills = (all, reduced)
        let segs = all.filter { $0.zone == .center }.map(\.kind.rawValue).joined(separator: ",")
        if segs != segmentSig {
            segmentSig = segs
            if let s = lastStrip, LooksStore.shared.strip(s.effect).style == "segments" {
                painter.draw(LooksStore.shared.strip(s.effect), reduced: s.reduced, extra: s.extra, segments: segmentColors())
            }
        }
        place(all, reduced: reduced)
    }
}
