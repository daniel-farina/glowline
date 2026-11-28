import AppKit
import GlowlineCore
import QuartzCore

func cg(_ hex: String) -> CGColor {
    guard let h = HexColor(hex) else { return white }
    return CGColor(srgbRed: h.r, green: h.g, blue: h.b, alpha: h.a)
}

func darker(_ c: CGColor, _ k: CGFloat) -> CGColor {
    guard let s = c.converted(to: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(), intent: .defaultIntent, options: nil),
          let p = s.components, p.count >= 3 else { return c }
    return CGColor(srgbRed: p[0] * k, green: p[1] * k, blue: p[2] * k, alpha: c.alpha)
}

func spread(_ i: Int, _ n: Int) -> Double {
    var v = UInt64(truncatingIfNeeded: i &+ 1) &* 0x9E3779B97F4A7C15
    v ^= v >> 29
    v = v &* 0xBF58476D1CE4E5B9
    v ^= v >> 32
    return Double(v % 100_000) / 100_000 * Double(n)
}

final class StripPainter {
    let host: CALayer
    let W: CGFloat
    let H: CGFloat

    init(host: CALayer, width: CGFloat, height: CGFloat) {
        self.host = host
        W = width
        H = height
    }

    private var look = StripLook(style: "none")
    private var cols: [CGColor] = []
    private var x: CGFloat = 0

    private var sp: Double { look.speed }
    private var gl: CGFloat { CGFloat(look.glow) }

    private func c(_ i: Int) -> CGColor {
        cols.isEmpty ? white : cols[i % cols.count]
    }

    private func a(_ v: CGFloat) -> CGFloat { min(1, v * CGFloat(look.intensity)) }

    private func lit(_ i: Int, _ alpha: CGFloat = 1) -> CGColor { fade(c(i), a(alpha)) }

    private func d(_ base: Double) -> Double { StripTiming.duration(base, speed: sp) }

    @discardableResult
    func line(_ t: CGFloat, _ color: CGColor, x0: CGFloat = 0, width: CGFloat? = nil) -> CALayer {
        let l = CALayer()
        l.frame = CGRect(x: x0, y: H - t, width: width ?? W, height: t)
        l.backgroundColor = color
        host.addSublayer(l)
        return l
    }

    @discardableResult
    func glow(_ color: CGColor, _ depth: CGFloat, _ alpha: CGFloat, x0: CGFloat = 0, width: CGFloat? = nil) -> CAGradientLayer {
        let g = CAGradientLayer()
        let dp = max(depth * gl, 0.01)
        let al = gl <= 0 ? 0 : a(alpha) * min(gl, 1)
        g.frame = CGRect(x: x0, y: H - dp, width: width ?? W, height: dp)
        g.colors = [fade(color, 0), fade(color, al * 0.25), fade(color, al)]
        g.locations = [0, 0.6, 1]
        g.startPoint = CGPoint(x: 0.5, y: 0)
        g.endPoint = CGPoint(x: 0.5, y: 1)
        g.isHidden = gl <= 0
        host.addSublayer(g)
        return g
    }

    @discardableResult
    func scroller(_ period: [CGColor], _ t: CGFloat, _ dur: CFTimeInterval, tile: CGFloat = 1, reverse: Bool = false, moving: Bool = true, into parent: CALayer? = nil, y: CGFloat? = nil) -> CAGradientLayer {
        let tw = W * tile
        let reps = Int(ceil(2 / tile)) + 1
        var list: [CGColor] = []
        for _ in 0..<reps { list += period }
        list.append(period[0])
        let g = CAGradientLayer()
        g.frame = CGRect(x: -tw, y: y ?? (H - t), width: tw * CGFloat(reps), height: t)
        g.colors = list
        g.startPoint = CGPoint(x: 0, y: 0.5)
        g.endPoint = CGPoint(x: 1, y: 0.5)
        (parent ?? host).addSublayer(g)
        if moving {
            g.add(loop("transform.translation.x", reverse ? tw : 0, reverse ? 0 : tw, dur), forKey: "scroll")
        }
        return g
    }

    func comet(_ color: CGColor, _ dur: CFTimeInterval, leftToRight: Bool, _ t: CGFloat, size: CGFloat = 0.16, halo withHalo: Bool = true, soft: Bool = false, ease: CAMediaTimingFunctionName = .easeInEaseOut, offset: Double = 0) {
        let w = W * size
        let head = CAGradientLayer()
        head.frame = CGRect(x: 0, y: H - t, width: w, height: t)
        head.colors = leftToRight ? [fade(color, 0), color, white] : [white, color, fade(color, 0)]
        head.locations = leftToRight ? [0, 0.8, 1] : [0, 0.2, 1]
        head.startPoint = CGPoint(x: 0, y: 0.5)
        head.endPoint = CGPoint(x: 1, y: 0.5)
        var layers: [CALayer] = [head]
        if withHalo && gl > 0 {
            let halo = CAGradientLayer()
            halo.type = .radial
            halo.frame = CGRect(x: 0, y: H - 26 * gl, width: w, height: 52 * gl)
            halo.colors = [fade(color, a(0.55)), fade(color, a(0.12)), fade(color, 0)]
            halo.locations = [0, 0.45, 1]
            halo.startPoint = CGPoint(x: leftToRight ? 0.85 : 0.15, y: 0.5)
            halo.endPoint = CGPoint(x: leftToRight ? 1.5 : -0.5, y: 1)
            if soft {
                let r = min(w, 60)
                halo.frame = CGRect(x: (leftToRight ? w : 0) - r, y: H - 20 * gl, width: r * 2, height: 40 * gl)
                halo.startPoint = CGPoint(x: 0.5, y: 0.5)
                halo.endPoint = CGPoint(x: 1, y: 1)
            }
            layers.insert(halo, at: 0)
        }
        for l in layers {
            host.addSublayer(l)
            let run = loop("transform.translation.x", leftToRight ? -w : W, leftToRight ? W : -w, dur, ease: ease)
            run.timeOffset = offset
            l.add(run, forKey: "run")
        }
    }

    func fadeOut(_ layer: CALayer, after: CFTimeInterval, over: CFTimeInterval) {
        let f = CABasicAnimation(keyPath: "opacity")
        f.fromValue = 1.0
        f.toValue = 0.0
        f.beginTime = layer.convertTime(CACurrentMediaTime(), from: nil) + after
        f.duration = over
        f.fillMode = .both
        f.isRemovedOnCompletion = false
        layer.add(f, forKey: "out")
    }

    private func breathe(_ layer: CALayer, _ low: Float, _ high: Float, _ dur: Double) {
        layer.add(loop("opacity", low, high, dur, reverse: true, ease: .easeInEaseOut), forKey: "b")
    }

    private func calm(_ t: CGFloat, glowDepth: CGFloat = 16) {
        let l = line(t, lit(0, 0.85))
        breathe(l, 0.45, 1.0, 3.0)
        glow(c(0), glowDepth, 0.25)
    }

    func draw(_ look: StripLook, reduced: Bool, extra: CGFloat, segments: [CGColor] = []) {
        host.sublayers?.forEach { $0.removeFromSuperlayer() }
        guard look.enabled, look.style != StripStyles.none else { return }
        self.look = look
        cols = look.palette.map(cg)
        x = extra + CGFloat(look.thickness)
        switch look.style {
        case "comets": comets(reduced)
        case "rainbow": rainbow(reduced)
        case "chase": chase(reduced)
        case "breath": breath()
        case "strobe": strobe(reduced)
        case "burst": burst(reduced)
        case "wave": wave(reduced)
        case "scanner": scanner(reduced)
        case "plasma": plasma(reduced)
        case "heartbeat": heartbeat(reduced)
        case "equalizer": equalizer(reduced)
        case "meteors": meteors(reduced)
        case "glitch": glitch(reduced)
        case "aurora": aurora(reduced)
        case "police": police(reduced)
        case "progress": progress(reduced)
        case "sparkle": sparkle(reduced)
        case "solid": solid(reduced)
        case "segments": self.segments(reduced, segments)
        default: break
        }
    }

    private func comets(_ reduced: Bool) {
        line(1 + x, lit(2, 0.5))
        if reduced {
            let l = line(1 + x, lit(0, 0.8))
            breathe(l, 0.1, 0.8, 2.5)
        } else {
            comet(lit(0), d(2.4), leftToRight: true, 1.5 + x)
            comet(lit(1), d(3.1), leftToRight: false, 1.5 + x)
        }
    }

    private func rainbow(_ reduced: Bool) {
        let g = glow(c(1), 22, 0.35)
        breathe(g, 0.4, 1.0, reduced ? 3.0 : d(1.6))
        let band = cols.count > 1 ? cols.map { fade($0, a(1)) } : [lit(0), lit(0, 0.3)]
        scroller(band, 2 + x, d(3.0), moving: !reduced)
    }

    private func chase(_ reduced: Bool) {
        let g = glow(c(0), 20, 0.4)
        breathe(g, 0.2, 1.0, reduced ? 1.6 : d(0.8))
        if reduced {
            let l = line(2 + x, lit(0))
            breathe(l, 0.35, 1.0, 1.6)
        } else {
            scroller([lit(0), lit(0), clear, lit(1), lit(1), clear], 2 + x, d(0.9), tile: 0.08)
        }
    }

    private func breath() {
        line(2 + x, lit(0))
        let g = glow(c(0), 26, 0.5)
        breathe(g, 0.25, 1.0, d(1.3))
    }

    private func strobe(_ reduced: Bool) {
        let l = line(3 + x, lit(0))
        let g = glow(c(0), 40, 0.85)
        if reduced {
            breathe(g, 0.3, 1.0, 1.4)
            return
        }
        let period = StripTiming.flashPeriod(base: 0.5, speed: sp)
        let k = CAKeyframeAnimation(keyPath: "backgroundColor")
        k.values = [lit(0), lit(1), lit(0), darker(c(0), 0.35), lit(0)]
        k.keyTimes = [0, 0.12, 0.3, 0.65, 1]
        k.duration = period
        k.repeatCount = .infinity
        l.add(k, forKey: "strobe")
        let o = CAKeyframeAnimation(keyPath: "opacity")
        o.values = [1, 1, 0.15, 0.15, 1]
        o.keyTimes = [0, 0.3, 0.45, 0.85, 1]
        o.duration = period
        o.repeatCount = .infinity
        g.add(o, forKey: "flash")
        scroller([clear, clear, lit(1), clear, clear, clear], 3 + x, d(0.7), tile: 0.25)
        scroller([clear, clear, lit(2), clear, clear, clear], 3 + x, d(0.7), tile: 0.25, reverse: true)
    }

    private func burst(_ reduced: Bool) {
        let l = CAGradientLayer()
        l.frame = CGRect(x: 0, y: H - (2 + x), width: W, height: 2 + x)
        l.colors = [fade(c(0), 0), lit(0), white, lit(0), fade(c(0), 0)]
        l.startPoint = CGPoint(x: 0, y: 0.5)
        l.endPoint = CGPoint(x: 1, y: 0.5)
        host.addSublayer(l)
        if !reduced {
            let s = CABasicAnimation(keyPath: "transform.scale.x")
            s.fromValue = 0.02
            s.toValue = 1.0
            s.duration = d(0.7)
            s.timingFunction = CAMediaTimingFunction(name: .easeOut)
            l.add(s, forKey: "burst")
        }
        let g = glow(c(0), 30, 0.6)
        fadeOut(l, after: 0.9, over: 2.2)
        fadeOut(g, after: 0.9, over: 2.2)
    }

    private func wave(_ reduced: Bool) {
        if reduced {
            line(1 + x, lit(0, 0.6))
            return
        }
        let g = glow(c(0), 16, 0.25)
        breathe(g, 0.3, 1.0, d(3.0))
        scroller([lit(0, 0.12), lit(0), lit(0, 0.12)], 1 + x, d(7.0), tile: 0.5)
    }

    private func scanner(_ reduced: Bool) {
        line(1 + x, lit(0, 0.22))
        if reduced {
            calm(1 + x)
            return
        }
        let w = W * 0.12
        let dur = d(1.5)
        if gl > 0 {
            let halo = CAGradientLayer()
            halo.type = .radial
            halo.frame = CGRect(x: 0, y: H - 24 * gl, width: w * 2, height: 48 * gl)
            halo.colors = [fade(c(1), a(0.6)), fade(c(1), a(0.14)), fade(c(1), 0)]
            halo.locations = [0, 0.4, 1]
            halo.startPoint = CGPoint(x: 0.5, y: 0.5)
            halo.endPoint = CGPoint(x: 1, y: 1)
            host.addSublayer(halo)
            halo.add(loop("transform.translation.x", -w / 2, W - w * 1.5, dur, reverse: true, ease: .easeInEaseOut), forKey: "run")
        }
        let eye = CAGradientLayer()
        eye.frame = CGRect(x: 0, y: H - (2 + x), width: w, height: 2 + x)
        eye.colors = [fade(c(0), 0), lit(0), white, lit(0), fade(c(0), 0)]
        eye.locations = [0, 0.3, 0.5, 0.7, 1]
        eye.startPoint = CGPoint(x: 0, y: 0.5)
        eye.endPoint = CGPoint(x: 1, y: 0.5)
        host.addSublayer(eye)
        eye.add(loop("transform.translation.x", 0, W - w, dur, reverse: true, ease: .easeInEaseOut), forKey: "run")
    }

    private func plasma(_ reduced: Bool) {
        let band = cols.count > 1 ? cols.map { fade($0, a(1)) } : [lit(0), lit(0, 0.25)]
        let g = glow(c(1), 24, 0.32)
        breathe(g, 0.35, 1.0, reduced ? 5.0 : d(4.0))
        scroller(band, 2 + x, d(9.0), moving: !reduced)
        let over = scroller(band.reversed() + [white], 2 + x, d(14.0), tile: 0.6, reverse: true, moving: !reduced)
        over.opacity = 0.55
        if !reduced { breathe(over, 0.2, 0.7, d(2.7)) }
    }

    private func heartbeat(_ reduced: Bool) {
        line(1 + x, lit(0, 0.28))
        if reduced {
            calm(1 + x)
            return
        }
        let g = glow(c(0), 20, 0.4)
        let beat = CAKeyframeAnimation(keyPath: "opacity")
        beat.values = [0.15, 1, 0.25, 0.8, 0.15, 0.15]
        beat.keyTimes = [0, 0.08, 0.18, 0.28, 0.45, 1]
        beat.duration = StripTiming.flashPeriod(base: 1.2, speed: sp) * 2
        beat.repeatCount = .infinity
        g.add(beat, forKey: "beat")
        let w = W * 0.1
        let dur = d(2.6)
        for i in 0..<3 {
            let blip = CAGradientLayer()
            blip.frame = CGRect(x: 0, y: H - (2 + x), width: w, height: 2 + x)
            blip.colors = [fade(c(0), 0), lit(0, 0.5), white, lit(0, 0.2), lit(1), white, fade(c(1), 0)]
            blip.locations = [0, 0.3, 0.42, 0.52, 0.62, 0.72, 1]
            blip.startPoint = CGPoint(x: 0, y: 0.5)
            blip.endPoint = CGPoint(x: 1, y: 0.5)
            host.addSublayer(blip)
            let run = loop("transform.translation.x", -w, W, dur)
            run.timeOffset = dur * Double(i) / 3
            blip.add(run, forKey: "run")
        }
    }

    private func equalizer(_ reduced: Bool) {
        let n = 28
        let gap: CGFloat = 3
        let w = (W - gap * CGFloat(n - 1)) / CGFloat(n)
        glow(c(1), 14, 0.2)
        for i in 0..<n {
            let l = line(2 + x, lit(i), x0: CGFloat(i) * (w + gap), width: w)
            if reduced {
                l.opacity = 0.35 + Float(spread(i, 1)) * 0.5
                continue
            }
            let dur = max(0.25, d(0.35 + spread(i, 1) * 0.75))
            let pulse = loop("opacity", 0.1, 1.0, dur, reverse: true, ease: .easeInEaseOut)
            pulse.timeOffset = spread(i + 3, 1) * dur
            l.add(pulse, forKey: "eq")
        }
    }

    private func meteors(_ reduced: Bool) {
        line(1 + x, lit(0, 0.14))
        if reduced {
            calm(1 + x)
            return
        }
        for i in 0..<10 {
            let dur = d(1.3 + spread(i, 1) * 2.2)
            comet(lit(i), dur, leftToRight: i % 4 != 3, 1.5 + x, size: 0.03 + CGFloat(spread(i + 5, 1)) * 0.05, halo: i % 3 == 0, soft: true, ease: .linear, offset: spread(i + 9, 1) * dur)
        }
    }

    private func glitch(_ reduced: Bool) {
        line(1 + x, lit(0, 0.45))
        let blocks = 7
        for i in 0..<blocks {
            let w = W * (0.02 + CGFloat(spread(i, 1)) * 0.08)
            let home = W * CGFloat(spread(i + 11, 1))
            let parts: [(CGColor, CGFloat, CGFloat)] = [(lit(1, 0.9), -3, 1), (lit(0, 0.9), 3, 0), (fade(c(2), a(1)), 0, 0)]
            for (j, part) in parts.enumerated() {
                let l = line(2 + x, part.0, x0: home + part.1, width: w)
                l.frame.origin.y -= part.2
                if reduced {
                    l.opacity = i % 2 == 0 ? 0.6 : 0
                    continue
                }
                let steps = 8
                let dur = max(1.2, d(1.4 + spread(i + 2, 1) * 0.9))
                let jump = CAKeyframeAnimation(keyPath: "transform.translation.x")
                jump.values = (0..<steps).map { s in (CGFloat(spread(i * 13 + s, 1)) - 0.5) * W * 0.3 + (s % 2 == 0 ? part.1 * 2 : 0) }
                jump.calculationMode = .discrete
                jump.duration = dur
                jump.repeatCount = .infinity
                l.add(jump, forKey: "jump")
                let blink = CAKeyframeAnimation(keyPath: "opacity")
                blink.values = (0..<steps).map { s in (i * 5 + s * 3 + j) % 3 == 0 ? 0.0 : 1.0 }
                blink.calculationMode = .discrete
                blink.duration = dur
                blink.repeatCount = .infinity
                l.add(blink, forKey: "blink")
            }
        }
    }

    private func aurora(_ reduced: Bool) {
        let depth = max(34 * gl, 6)
        let box = CALayer()
        box.frame = CGRect(x: 0, y: H - depth, width: W, height: depth)
        let mask = CAGradientLayer()
        mask.frame = box.bounds
        mask.colors = [rgb(0, 0, 0, 0), rgb(0, 0, 0, 0.35), rgb(0, 0, 0, 1)]
        mask.locations = [0, 0.55, 1]
        mask.startPoint = CGPoint(x: 0.5, y: 0)
        mask.endPoint = CGPoint(x: 0.5, y: 1)
        box.mask = mask
        host.addSublayer(box)
        let one = scroller([fade(c(0), 0), lit(0, 0.55), fade(c(0), 0), lit(2, 0.35), fade(c(2), 0)], depth, d(13), tile: 0.8, moving: !reduced, into: box, y: 0)
        let two = scroller([fade(c(1), 0), lit(1, 0.5), fade(c(1), 0)], depth, d(19), tile: 0.55, reverse: true, moving: !reduced, into: box, y: 0)
        breathe(one, 0.5, 1.0, reduced ? 6 : d(5.0))
        breathe(two, 0.35, 1.0, reduced ? 7 : d(3.7))
        scroller([lit(0), lit(1), lit(2), lit(1)], 1 + x, d(11), tile: 0.7, moving: !reduced)
    }

    private func police(_ reduced: Bool) {
        let half = W / 2
        let left = [line(2 + x, lit(0), x0: 0, width: half), glow(c(0), 34, 0.7, x0: 0, width: half)]
        let right = [line(2 + x, lit(1), x0: half, width: half), glow(c(1), 34, 0.7, x0: half, width: half)]
        if reduced {
            for l in left + right { breathe(l, 0.4, 0.9, 2.4) }
            return
        }
        let period = StripTiming.flashPeriod(base: 0.5, speed: sp) * 2
        for (side, layers) in [left, right].enumerated() {
            for l in layers {
                let k = CAKeyframeAnimation(keyPath: "opacity")
                k.values = side == 0 ? [1.0, 0.08, 0.08] : [0.08, 1.0, 1.0]
                k.keyTimes = [0, 0.5, 1]
                k.calculationMode = .discrete
                k.duration = period
                k.repeatCount = .infinity
                l.add(k, forKey: "alt")
            }
        }
    }

    private func progress(_ reduced: Bool) {
        line(1 + x, lit(0, 0.2))
        let dur = d(10)
        let fill = CAGradientLayer()
        fill.anchorPoint = CGPoint(x: 0, y: 0.5)
        fill.frame = CGRect(x: 0, y: H - (2 + x), width: W, height: 2 + x)
        fill.colors = [lit(0), lit(1)]
        fill.startPoint = CGPoint(x: 0, y: 0.5)
        fill.endPoint = CGPoint(x: 1, y: 0.5)
        host.addSublayer(fill)
        fill.add(loop("transform.scale.x", 0.0, 1.0, dur), forKey: "fill")
        if reduced { return }
        comet(white, dur, leftToRight: true, 2 + x, size: 0.03, halo: true, soft: true, ease: .linear)
    }

    private func sparkle(_ reduced: Bool) {
        line(1 + x, lit(0, 0.12))
        let n = 34
        for i in 0..<n {
            let l = CALayer()
            let w: CGFloat = 3 + CGFloat(i % 3)
            l.frame = CGRect(x: W * CGFloat(spread(i + 1, 1)), y: H - (2 + x), width: w, height: 2 + x)
            l.backgroundColor = lit(i)
            l.cornerRadius = 1
            l.shadowColor = c(i)
            l.shadowRadius = 4 * max(gl, 0.2)
            l.shadowOpacity = Float(a(1))
            l.shadowOffset = .zero
            host.addSublayer(l)
            if reduced {
                l.opacity = i % 3 == 0 ? 0.6 : 0
                continue
            }
            l.opacity = 0
            let dur = max(0.5, d(0.9 + spread(i + 4, 1) * 2.0))
            let k = CAKeyframeAnimation(keyPath: "opacity")
            k.values = [0, 0, 1, 0, 0]
            k.keyTimes = [0, 0.35, 0.5, 0.65, 1]
            k.duration = dur
            k.repeatCount = .infinity
            k.timeOffset = spread(i + 8, 1) * dur
            l.add(k, forKey: "twinkle")
        }
    }

    private func solid(_ reduced: Bool) {
        let l = line(1 + x, lit(0))
        let g = glow(c(0), 14, 0.3)
        if reduced { return }
        breathe(l, 0.55, 1.0, d(3.5))
        breathe(g, 0.3, 1.0, d(3.5))
    }

    private func segments(_ reduced: Bool, _ given: [CGColor]) {
        let list = given.isEmpty ? cols : given
        guard !list.isEmpty else { return }
        let gap: CGFloat = list.count > 1 ? 6 : 0
        let w = (W - gap * CGFloat(list.count - 1)) / CGFloat(list.count)
        for (i, color) in list.enumerated() {
            let x0 = CGFloat(i) * (w + gap)
            let l = line(2 + x, fade(color, a(0.75)), x0: x0, width: w)
            l.masksToBounds = true
            let g = glow(color, 16, 0.3, x0: x0, width: w)
            if reduced { continue }
            let dur = d(1.8 + Double(i % 4) * 0.35)
            let sh = CAGradientLayer()
            sh.frame = l.bounds
            sh.colors = [fade(white, 0), white, fade(white, 0)]
            sh.startPoint = CGPoint(x: 0, y: 0.5)
            sh.endPoint = CGPoint(x: 1, y: 0.5)
            sh.locations = [-0.3, -0.15, 0]
            l.addSublayer(sh)
            sh.add(loop("locations", [-0.3, -0.15, 0], [1.0, 1.15, 1.3], dur), forKey: "scan")
            let b = loop("opacity", 0.35, 1.0, dur, reverse: true, ease: .easeInEaseOut)
            b.timeOffset = Double(i) * 0.4
            g.add(b, forKey: "b")
        }
    }
}
