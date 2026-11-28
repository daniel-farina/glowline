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
    let window: NSPanel
    let root: CALayer
    let stripHost = CALayer()
    let pillHost = CALayer()
    let W: CGFloat
    let H: CGFloat
    let bar: CGFloat
    let scale: CGFloat
    var shown: [String: (sig: String, layer: CALayer)] = [:]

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
    }

    func setHidden(_ hidden: Bool) {
        if hidden { window.orderOut(nil) } else { window.orderFrontRegardless() }
    }

    func line(_ t: CGFloat, _ color: CGColor) -> CALayer {
        let l = CALayer()
        l.frame = CGRect(x: 0, y: H - t, width: W, height: t)
        l.backgroundColor = color
        stripHost.addSublayer(l)
        return l
    }

    func glow(_ color: CGColor, _ depth: CGFloat, _ alpha: CGFloat) -> CAGradientLayer {
        let g = CAGradientLayer()
        g.frame = CGRect(x: 0, y: H - depth, width: W, height: depth)
        g.colors = [fade(color, 0), fade(color, alpha * 0.25), fade(color, alpha)]
        g.locations = [0, 0.6, 1]
        g.startPoint = CGPoint(x: 0.5, y: 0)
        g.endPoint = CGPoint(x: 0.5, y: 1)
        stripHost.addSublayer(g)
        return g
    }

    func scroller(_ period: [CGColor], _ t: CGFloat, _ dur: CFTimeInterval, tile: CGFloat = 1, reverse: Bool = false, moving: Bool = true) {
        let tw = W * tile
        let reps = Int(ceil(2 / tile)) + 1
        var cols: [CGColor] = []
        for _ in 0..<reps { cols += period }
        cols.append(period[0])
        let g = CAGradientLayer()
        g.frame = CGRect(x: -tw, y: H - t, width: tw * CGFloat(reps), height: t)
        g.colors = cols
        g.startPoint = CGPoint(x: 0, y: 0.5)
        g.endPoint = CGPoint(x: 1, y: 0.5)
        stripHost.addSublayer(g)
        if moving {
            g.add(loop("transform.translation.x", reverse ? tw : 0, reverse ? 0 : tw, dur), forKey: "scroll")
        }
    }

    func comet(_ color: CGColor, _ dur: CFTimeInterval, leftToRight: Bool, _ t: CGFloat) {
        let w = W * 0.16
        let head = CAGradientLayer()
        head.frame = CGRect(x: 0, y: H - t, width: w, height: t)
        head.colors = leftToRight ? [fade(color, 0), color, white] : [white, color, fade(color, 0)]
        head.locations = leftToRight ? [0, 0.8, 1] : [0, 0.2, 1]
        head.startPoint = CGPoint(x: 0, y: 0.5)
        head.endPoint = CGPoint(x: 1, y: 0.5)
        let halo = CAGradientLayer()
        halo.type = .radial
        halo.frame = CGRect(x: 0, y: H - 26, width: w, height: 52)
        halo.colors = [fade(color, 0.55), fade(color, 0.12), fade(color, 0)]
        halo.locations = [0, 0.45, 1]
        halo.startPoint = CGPoint(x: leftToRight ? 0.85 : 0.15, y: 0.5)
        halo.endPoint = CGPoint(x: leftToRight ? 1.5 : -0.5, y: 1)
        for l in [halo, head] {
            stripHost.addSublayer(l)
            l.add(loop("transform.translation.x", leftToRight ? -w : W, leftToRight ? W : -w, dur, ease: .easeInEaseOut), forKey: "run")
        }
    }

    func fadeOut(_ layer: CALayer, after: CFTimeInterval, over: CFTimeInterval) {
        let f = CABasicAnimation(keyPath: "opacity")
        f.fromValue = 1.0
        f.toValue = 0.0
        f.beginTime = CACurrentMediaTime() + after
        f.duration = over
        f.fillMode = .both
        f.isRemovedOnCompletion = false
        layer.add(f, forKey: "out")
    }

    func strip(_ effect: Effect, reduced: Bool, extra e: CGFloat) {
        stripHost.sublayers?.forEach { $0.removeFromSuperlayer() }
        switch effect {
        case .idle:
            break
        case .wave:
            if reduced {
                _ = line(1 + e, fade(orange, 0.6))
            } else {
                let g = glow(orange, 16, 0.25)
                g.add(loop("opacity", 0.3, 1.0, 3.0, reverse: true, ease: .easeInEaseOut), forKey: "b")
                scroller([fade(orange, 0.12), orange, fade(orange, 0.12)], 1 + e, 7.0, tile: 0.5)
            }
        case .working:
            _ = line(1 + e, fade(violet, 0.5))
            if reduced {
                let l = line(1 + e, fade(cyan, 0.8))
                l.add(loop("opacity", 0.1, 0.8, 2.5, reverse: true, ease: .easeInEaseOut), forKey: "b")
            } else {
                comet(cyan, 2.4, leftToRight: true, 1.5 + e)
                comet(magenta, 3.1, leftToRight: false, 1.5 + e)
            }
        case .rainbow:
            let g = glow(violet, 22, 0.35)
            g.add(loop("opacity", 0.4, 1.0, reduced ? 3.0 : 1.6, reverse: true, ease: .easeInEaseOut), forKey: "b")
            scroller([cyan, violet, magenta, orange, yellow, green], 2 + e, 3.0, moving: !reduced)
        case .needs:
            let g = glow(amber, 20, 0.4)
            g.add(loop("opacity", 0.2, 1.0, reduced ? 1.6 : 0.8, reverse: true, ease: .easeInEaseOut), forKey: "b")
            if reduced {
                let l = line(2 + e, amber)
                l.add(loop("opacity", 0.35, 1.0, 1.6, reverse: true, ease: .easeInEaseOut), forKey: "b")
            } else {
                scroller([amber, amber, clear, magenta, magenta, clear], 2 + e, 0.9, tile: 0.08)
            }
        case .blocked:
            _ = line(2 + e, red)
            let g = glow(red, 26, 0.5)
            g.add(loop("opacity", 0.25, 1.0, 1.3, reverse: true, ease: .easeInEaseOut), forKey: "b")
        case .critical:
            let l = line(3 + e, red)
            let g = glow(red, 40, 0.85)
            if reduced {
                g.add(loop("opacity", 0.3, 1.0, 1.4, reverse: true, ease: .easeInEaseOut), forKey: "b")
                break
            }
            let k = CAKeyframeAnimation(keyPath: "backgroundColor")
            k.values = [red, white, red, rgb(90, 0, 20), red]
            k.keyTimes = [0, 0.12, 0.3, 0.65, 1]
            k.duration = 0.5
            k.repeatCount = .infinity
            l.add(k, forKey: "strobe")
            let o = CAKeyframeAnimation(keyPath: "opacity")
            o.values = [1, 1, 0.15, 0.15, 1]
            o.keyTimes = [0, 0.3, 0.45, 0.85, 1]
            o.duration = 0.5
            o.repeatCount = .infinity
            g.add(o, forKey: "flash")
            scroller([clear, clear, white, clear, clear, clear], 3 + e, 0.7, tile: 0.25)
            scroller([clear, clear, yellow, clear, clear, clear], 3 + e, 0.7, tile: 0.25, reverse: true)
        case .done:
            let l = CAGradientLayer()
            l.frame = CGRect(x: 0, y: H - (2 + e), width: W, height: 2 + e)
            l.colors = [fade(green, 0), green, white, green, fade(green, 0)]
            l.startPoint = CGPoint(x: 0, y: 0.5)
            l.endPoint = CGPoint(x: 1, y: 0.5)
            stripHost.addSublayer(l)
            if !reduced {
                let s = CABasicAnimation(keyPath: "transform.scale.x")
                s.fromValue = 0.02
                s.toValue = 1.0
                s.duration = 0.7
                s.timingFunction = CAMediaTimingFunction(name: .easeOut)
                l.add(s, forKey: "burst")
            }
            let g = glow(green, 30, 0.6)
            fadeOut(l, after: 0.9, over: 2.2)
            fadeOut(g, after: 0.9, over: 2.2)
        }
    }

    func pill(_ p: Pill, _ h: CGFloat, reduced: Bool) -> CALayer {
        let c = tint(p.kind)
        let side = p.zone != .center
        let font = NSFont.monospacedSystemFont(ofSize: 11, weight: .semibold)
        let str = NSAttributedString(string: p.text.uppercased(), attributes: [.font: font, .foregroundColor: NSColor(white: 0.96, alpha: 1), .kern: 0.6])
        let tw = ceil(str.size().width) + 2
        let th = ceil(str.size().height)
        let w = 11 + 6 + 8 + tw + 12
        let l = CALayer()
        l.anchorPoint = .zero
        l.bounds = CGRect(x: 0, y: 0, width: w, height: h)
        l.backgroundColor = ink
        l.cornerRadius = h / 2
        l.borderWidth = 1
        l.borderColor = side ? fade(c, 0.7) : c
        l.shadowColor = c
        l.shadowRadius = side ? 3 : 7
        l.shadowOpacity = side ? 0.5 : 0.9
        l.shadowOffset = .zero
        l.opacity = side ? 0.8 : 1
        let clip = CALayer()
        clip.frame = l.bounds
        clip.cornerRadius = h / 2
        clip.masksToBounds = true
        l.addSublayer(clip)
        let dot = CALayer()
        dot.frame = CGRect(x: 11, y: (h - 6) / 2, width: 6, height: 6)
        dot.cornerRadius = 3
        dot.backgroundColor = c
        dot.shadowColor = c
        dot.shadowRadius = 4
        dot.shadowOpacity = 1
        dot.shadowOffset = .zero
        l.addSublayer(dot)
        let t = CATextLayer()
        t.string = str
        t.contentsScale = scale
        t.frame = CGRect(x: 11 + 6 + 8, y: (h - th) / 2, width: tw, height: th)
        l.addSublayer(t)
        switch p.kind {
        case .working, .magenta, .violet:
            if !reduced {
                let sh = CAGradientLayer()
                sh.frame = clip.bounds
                sh.colors = [fade(c, 0), fade(c, 0.45), fade(c, 0)]
                sh.startPoint = CGPoint(x: 0, y: 0.5)
                sh.endPoint = CGPoint(x: 1, y: 0.5)
                sh.locations = [-0.4, -0.2, 0]
                clip.addSublayer(sh)
                sh.add(loop("locations", [-0.4, -0.2, 0], [1.0, 1.2, 1.4], 1.6 + Double(p.text.count % 5) * 0.15), forKey: "scan")
            }
            dot.add(loop("opacity", 1.0, 0.25, reduced ? 1.4 : 0.6, reverse: true), forKey: "p")
        case .needs:
            l.add(loop("shadowOpacity", 1.0, 0.15, reduced ? 1.4 : 0.7, reverse: true, ease: .easeInEaseOut), forKey: "p")
            dot.add(loop("opacity", 1.0, 0.2, reduced ? 1.4 : 0.7, reverse: true), forKey: "p")
        case .critical:
            if reduced {
                l.backgroundColor = rgb(90, 10, 25, 0.95)
                l.add(loop("shadowOpacity", 1.0, 0.2, 1.4, reverse: true, ease: .easeInEaseOut), forKey: "p")
                break
            }
            let k = CAKeyframeAnimation(keyPath: "backgroundColor")
            k.values = [ink, rgb(200, 20, 50, 0.95), ink]
            k.keyTimes = [0, 0.3, 1]
            k.duration = 0.5
            k.repeatCount = .infinity
            l.add(k, forKey: "flash")
            let s = CAKeyframeAnimation(keyPath: "transform.translation.x")
            s.values = [0, -3, 3, -2, 2, 0, 0]
            s.keyTimes = [0, 0.05, 0.1, 0.15, 0.2, 0.25, 1]
            s.duration = 1.0
            s.repeatCount = .infinity
            l.add(s, forKey: "shake")
            l.add(loop("shadowRadius", 6, 16, 0.25, reverse: true), forKey: "g")
        case .blocked, .done, .info:
            break
        }
        return l
    }

    func pills(_ all: [Pill], reduced: Bool) {
        let h = min(bar - 6, 22)
        let y = H - bar + (bar - h) / 2
        let gap: CGFloat = 10
        var keep: Set<String> = []
        var fresh = 0
        for zone in Zone.allCases {
            let cap = W * (zone == .center ? 0.40 : 0.22)
            var row: [(String, CALayer, Bool)] = []
            var total: CGFloat = 0
            for p in all where p.zone == zone {
                let sig = "\(p.kind.rawValue)|\(p.zone.rawValue)|\(reduced)|\(p.text)"
                let old = shown[p.key]
                let layer = old?.sig == sig ? old!.layer : pill(p, h, reduced: reduced)
                let need = layer.bounds.width + (row.isEmpty ? 0 : gap)
                if total + need > cap { continue }
                total += need
                row.append((p.key, layer, old?.sig != sig))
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
            for (_, layer, isNew) in row {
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
                let a = CABasicAnimation(keyPath: "opacity")
                a.fromValue = 0
                a.toValue = layer.opacity
                a.duration = 0.3
                a.beginTime = begin
                a.fillMode = .backwards
                layer.add(a, forKey: "in")
                let m = CABasicAnimation(keyPath: "position.y")
                m.fromValue = y + 10
                m.toValue = y
                m.duration = 0.3
                m.beginTime = begin
                m.fillMode = .backwards
                m.timingFunction = CAMediaTimingFunction(name: .easeOut)
                layer.add(m, forKey: "drop")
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
