import AppKit
import GlowlineCore
import QuartzCore

struct PillPainter {
    let scale: CGFloat

    static let font = NSFont.monospacedSystemFont(ofSize: 11, weight: .semibold)
    static let hoverBorderName = "glowline.hoverBorder"

    func snap(_ v: CGFloat) -> CGFloat { (v * scale).rounded() / scale }

    func make(_ p: Pill, form: PillForm, icons: IconSet, height h: CGFloat, look: PillLook, reduced: Bool) -> CALayer {
        let d = p.display(as: form, icons: icons)
        let str = NSAttributedString(string: d.text.uppercased(), attributes: [.font: PillPainter.font, .foregroundColor: NSColor(white: 0.96, alpha: 1), .kern: 0.6])
        let frac = PillProgress.fraction(value: p.value, goal: p.goal)
        let reached = PillProgress.reached(value: p.value, goal: p.goal)
        return make(text: str, color: tint(p.kind), side: p.zone != .center, height: h, look: look, reduced: reduced, seed: p.text.count,
                    leading: d.leading, trailing: d.trailing, progress: frac, goalReached: reached)
    }

    func make(text given: NSAttributedString, color c: CGColor, side: Bool, height h: CGFloat, look: PillLook, reduced: Bool, seed: Int,
              leading: IconSpec? = nil, trailing: IconSpec? = nil, progress: Double? = nil, goalReached: Bool = false) -> CALayer {
        let style = look.style
        let capsule = style != "minimal" && style != "terminal"
        let dark = isDarkAppearance()
        let lightFrosted = style == "frosted" && !dark
        let str = NSMutableAttributedString(attributedString: given)
        let plain: [NSAttributedString.Key: Any] = given.length > 0 ? given.attributes(at: 0, effectiveRange: nil)
            : [.font: PillPainter.font, .foregroundColor: NSColor(white: 0.96, alpha: 1), .kern: 0.6]
        let inkTone: CGColor
        if style == "solid" {
            inkTone = rgb(12, 12, 16)
        } else if lightFrosted {
            inkTone = c == tint(.info) ? rgb(72, 74, 84) : darker(c, 0.72)
        } else {
            inkTone = c == tint(.info) ? rgb(208, 208, 220) : c
        }
        var head: IconArt?
        var tail: IconArt?
        if let leading {
            head = IconPainter.art(leading, color: inkTone, scale: scale, inner: style == "solid" ? c : nil)
            if head == nil, let n = IconPainter.spoken(leading) {
                str.insert(NSAttributedString(string: n + (str.length > 0 ? " " : ""), attributes: plain), at: 0)
            }
        }
        if let trailing {
            tail = IconPainter.art(trailing, color: inkTone, scale: scale, pointSize: IconPainter.pointSize - 1, inner: style == "solid" ? c : nil)
            if tail == nil, let n = IconPainter.spoken(trailing) {
                str.append(NSAttributedString(string: (str.length > 0 ? " " : "") + n, attributes: plain))
            }
        }
        let hasDot = style != "terminal" && head == nil
        let whole = NSRange(location: 0, length: str.length)
        if style == "solid" {
            str.addAttribute(.foregroundColor, value: NSColor(white: 0.05, alpha: 1), range: whole)
        } else if lightFrosted {
            str.addAttribute(.foregroundColor, value: NSColor(white: 0.10, alpha: 1), range: whole)
        }
        if style == "terminal" {
            let font = (given.length > 0 ? given.attribute(.font, at: 0, effectiveRange: nil) as? NSFont : nil) ?? NSFont.monospacedSystemFont(ofSize: 11, weight: .semibold)
            let mark: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: NSColor(cgColor: c) ?? .white]
            str.insert(NSAttributedString(string: "[ ", attributes: mark), at: 0)
            str.append(NSAttributedString(string: " ]", attributes: mark))
        }
        let worded = str.length > 0
        let tw = worded ? ceil(str.size().width) + 2 : 0
        let th = ceil(str.size().height)
        let dotX: CGFloat = capsule ? 11 : 4
        let iconX: CGFloat = capsule ? 10 : 4
        let iconW = head.map { $0.align.width } ?? 0
        let markW = tail.map { $0.align.width } ?? 0
        let lead: CGFloat = head != nil ? iconX + iconW + (worded ? 6 : 0) : (hasDot ? dotX + 6 + 8 : (capsule ? 12 : 4))
        let markGap: CGFloat = tail != nil ? (worded || head != nil ? 5 : 0) : 0
        let trail: CGFloat = capsule ? (worded || tail != nil ? 12 : 10) : 4
        let w = ((lead + tw + markGap + markW + trail) * scale).rounded(.up) / scale
        let l = CALayer()
        l.anchorPoint = .zero
        l.bounds = CGRect(x: 0, y: 0, width: w, height: h)
        l.cornerRadius = h / 2
        l.shadowColor = c
        l.shadowOffset = .zero
        l.opacity = side ? 0.8 : 1
        let rest: CGColor
        switch style {
        case "solid":
            rest = fade(c, 0.94)
            l.shadowRadius = side ? 3 : 6
            l.shadowOpacity = side ? 0.4 : 0.7
        case "glass":
            rest = rgb(255, 255, 255, 0.10)
            l.borderWidth = 1
            l.borderColor = rgb(255, 255, 255, 0.28)
            l.shadowColor = rgb(0, 0, 0)
            l.shadowRadius = 4
            l.shadowOpacity = 0.35
        case "aurora":
            rest = rgb(10, 10, 18, 0.92)
            l.shadowRadius = side ? 4 : 7
            l.shadowOpacity = side ? 0.45 : 0.75
        case "frosted":
            if dark {
                rest = rgb(34, 36, 44, 0.64)
                l.borderWidth = 0.75
                l.borderColor = rgb(255, 255, 255, 0.24)
                l.shadowColor = rgb(0, 0, 0)
                l.shadowOffset = CGSize(width: 0, height: -1)
                l.shadowRadius = 4
                l.shadowOpacity = 0.35
            } else {
                rest = rgb(246, 247, 250, 0.78)
                l.borderWidth = 0.75
                l.borderColor = rgb(0, 0, 0, 0.14)
                l.shadowColor = rgb(0, 0, 0)
                l.shadowOffset = CGSize(width: 0, height: -1)
                l.shadowRadius = 4
                l.shadowOpacity = 0.16
            }
        case "accent":
            rest = fade(darker(c, 0.34), 0.58)
            l.borderWidth = 1
            l.borderColor = fade(c, side ? 0.48 : 0.68)
            l.shadowRadius = side ? 3 : 6
            l.shadowOpacity = side ? 0.35 : 0.55
        case "minimal", "terminal":
            rest = clear
            l.shadowOpacity = 0
        default:
            rest = ink
            l.borderWidth = 1
            l.borderColor = side ? fade(c, 0.7) : c
            l.shadowRadius = side ? 3 : 7
            l.shadowOpacity = side ? 0.5 : 0.9
        }
        l.backgroundColor = rest
        let clip = CALayer()
        clip.frame = l.bounds
        clip.cornerRadius = h / 2
        clip.masksToBounds = true
        l.addSublayer(clip)
        if style == "glass" {
            let hi = CAGradientLayer()
            hi.frame = clip.bounds
            hi.colors = [rgb(255, 255, 255, 0), rgb(255, 255, 255, 0.05), rgb(255, 255, 255, 0.22)]
            hi.locations = [0, 0.5, 1]
            hi.startPoint = CGPoint(x: 0.5, y: 0)
            hi.endPoint = CGPoint(x: 0.5, y: 1)
            clip.addSublayer(hi)
        } else if style == "aurora" {
            let c2 = auroraPair(c)
            let sheen = CAGradientLayer()
            sheen.frame = clip.bounds
            sheen.colors = [fade(c, 0), fade(c2, 0.06), fade(c2, 0.16)]
            sheen.locations = [0, 0.55, 1]
            sheen.startPoint = CGPoint(x: 0.5, y: 0)
            sheen.endPoint = CGPoint(x: 0.5, y: 1)
            clip.addSublayer(sheen)
            let ring = CAGradientLayer()
            ring.frame = l.bounds
            ring.colors = [c, c2, c]
            ring.startPoint = CGPoint(x: 0, y: 0.5)
            ring.endPoint = CGPoint(x: 1, y: 0.5)
            let mask = CAShapeLayer()
            mask.frame = l.bounds
            mask.path = capsulePath(in: l.bounds, inset: 0.75)
            mask.fillColor = nil
            mask.strokeColor = white
            mask.lineWidth = 1.5
            ring.mask = mask
            l.addSublayer(ring)
            if !reduced {
                ring.add(loop("colors", [c, c2, c], [c2, c, c2], 3.2, reverse: true, ease: .easeInEaseOut), forKey: "auroraShift")
                l.add(loop("shadowColor", c, c2, 3.2, reverse: true, ease: .easeInEaseOut), forKey: "auroraGlow")
            }
        } else if style == "frosted" {
            let hi = CAGradientLayer()
            hi.frame = clip.bounds
            hi.colors = dark
                ? [rgb(255, 255, 255, 0.02), rgb(255, 255, 255, 0.06), rgb(255, 255, 255, 0.16)]
                : [rgb(255, 255, 255, 0.0), rgb(255, 255, 255, 0.18), rgb(255, 255, 255, 0.45)]
            hi.locations = [0, 0.55, 1]
            hi.startPoint = CGPoint(x: 0.5, y: 0)
            hi.endPoint = CGPoint(x: 0.5, y: 1)
            clip.addSublayer(hi)
        } else if style == "accent" {
            let hi = CAGradientLayer()
            hi.frame = clip.bounds
            hi.colors = [fade(c, 0.06), fade(c, 0.16), rgb(255, 255, 255, 0.14), rgb(255, 255, 255, 0.36)]
            hi.locations = [0, 0.58, 0.90, 1]
            hi.startPoint = CGPoint(x: 0.5, y: 0)
            hi.endPoint = CGPoint(x: 0.5, y: 1)
            clip.addSublayer(hi)
        }
        if let frac = progress {
            let inset: CGFloat = capsule ? max(min(h * 0.28, 7), 4) : 2
            let trackW = max(w - inset * 2, 4)
            let track = CALayer()
            track.frame = CGRect(x: snap(inset), y: snap(capsule ? 1 : 0), width: snap(trackW), height: 2)
            track.cornerRadius = 1
            track.masksToBounds = true
            track.backgroundColor = style == "solid" ? rgb(0, 0, 0, 0.22) : (lightFrosted ? rgb(0, 0, 0, 0.12) : rgb(255, 255, 255, 0.14))
            let fillColor: CGColor
            if goalReached {
                fillColor = lightFrosted ? rgb(16, 175, 100) : rgb(32, 224, 136)
            } else {
                fillColor = style == "solid" ? rgb(12, 12, 16, 0.78) : inkTone
            }
            let fill = CALayer()
            let fillW = frac > 0 ? max(snap(trackW * CGFloat(frac)), 2) : 0
            fill.frame = CGRect(x: 0, y: 0, width: fillW, height: 2)
            fill.cornerRadius = 1
            fill.backgroundColor = fillColor
            track.addSublayer(fill)
            clip.addSublayer(track)
        }
        let dot = CALayer()
        if hasDot {
            let dc = style == "solid" ? rgb(12, 12, 16) : (lightFrosted ? inkTone : c)
            dot.frame = CGRect(x: dotX, y: (h - 6) / 2, width: 6, height: 6)
            dot.cornerRadius = 3
            dot.backgroundColor = dc
            dot.shadowColor = dc
            dot.shadowRadius = 4
            dot.shadowOpacity = (style == "solid" || lightFrosted) ? 0 : 1
            dot.shadowOffset = .zero
            l.addSublayer(dot)
        }
        let t = CATextLayer()
        t.string = str
        t.contentsScale = scale
        let textY = snap((h - th) / 2)
        t.frame = CGRect(x: snap(lead), y: textY, width: tw, height: th)
        if worded { l.addSublayer(t) }
        let f = PillPainter.font
        let middle = worded ? textY + th - f.ascender + f.capHeight / 2 : h / 2
        func seat(_ art: IconArt, x: CGFloat) -> CALayer {
            let il = IconPainter.layer(art, scale: scale)
            let ox = snap(x - art.align.minX)
            let oy = snap(middle - art.align.midY)
            il.anchorPoint = CGPoint(x: 0.5, y: 0.5)
            il.position = CGPoint(x: ox + art.size.width / 2, y: oy + art.size.height / 2)
            if style == "neon" || style == "aurora" || style == "minimal" || style == "terminal" {
                il.shadowColor = c
                il.shadowOffset = .zero
                il.shadowRadius = 3
                il.shadowOpacity = side ? 0.45 : 0.8
            }
            l.addSublayer(il)
            return il
        }
        var mark = dot
        if let head { mark = seat(head, x: iconX) }
        if let tail { _ = seat(tail, x: lead + tw + markGap) }
        if capsule {
            animateBorder(l, color: c, side: side, motion: look.border, reduced: reduced, seed: seed)
            let hb = CAShapeLayer()
            hb.name = PillPainter.hoverBorderName
            hb.frame = l.bounds
            hb.path = capsulePath(in: l.bounds, inset: 0.5)
            hb.fillColor = nil
            hb.strokeColor = lightFrosted ? rgb(0, 0, 0, 0.45) : white
            hb.lineWidth = 1.25
            hb.shadowColor = lightFrosted ? rgb(0, 0, 0, 0.3) : c
            hb.shadowRadius = 4
            hb.shadowOpacity = 0.75
            hb.shadowOffset = .zero
            hb.opacity = 0
            l.addSublayer(hb)
        }
        animateIcon(mark, motion: look.icon, reduced: reduced)
        attend(l, clip: clip, dot: mark, color: c, rest: rest, look: look, capsule: capsule, reduced: reduced, seed: seed)
        return l
    }

    private func isDarkAppearance() -> Bool {
        (NSApp?.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) ?? .darkAqua) == .darkAqua
    }

    private func auroraPair(_ c: CGColor) -> CGColor {
        if c == cyan { return violet }
        if c == magenta { return cyan }
        if c == green { return cyan }
        if c == amber { return magenta }
        if c == red { return orange }
        if c == violet { return magenta }
        return cyan
    }

    private func capsulePath(in bounds: CGRect, inset: CGFloat, repeatTwice: Bool = false) -> CGPath {
        let r = bounds.insetBy(dx: inset, dy: inset)
        let radius = min(r.width, r.height) / 2
        let path = CGMutablePath()
        path.move(to: CGPoint(x: r.midX, y: r.maxY))
        for _ in 0..<(repeatTwice ? 2 : 1) {
            path.addArc(tangent1End: CGPoint(x: r.maxX, y: r.maxY), tangent2End: CGPoint(x: r.maxX, y: r.midY), radius: radius)
            path.addArc(tangent1End: CGPoint(x: r.maxX, y: r.minY), tangent2End: CGPoint(x: r.midX, y: r.minY), radius: radius)
            path.addArc(tangent1End: CGPoint(x: r.minX, y: r.minY), tangent2End: CGPoint(x: r.minX, y: r.midY), radius: radius)
            path.addArc(tangent1End: CGPoint(x: r.minX, y: r.maxY), tangent2End: CGPoint(x: r.midX, y: r.maxY), radius: radius)
            path.addLine(to: CGPoint(x: r.midX, y: r.maxY))
        }
        return path
    }

    private func animateBorder(_ l: CALayer, color c: CGColor, side: Bool, motion: BorderMotion, reduced: Bool, seed: Int) {
        switch motion {
        case .none:
            break
        case .orbit:
            if reduced {
                let steady = CAShapeLayer()
                steady.frame = l.bounds
                steady.path = capsulePath(in: l.bounds, inset: 0.5)
                steady.fillColor = nil
                steady.strokeColor = fade(c, 0.7)
                steady.lineWidth = 1.5
                steady.shadowColor = c
                steady.shadowOffset = .zero
                steady.shadowRadius = 5
                steady.shadowOpacity = side ? 0.45 : 0.7
                l.addSublayer(steady)
                return
            }
            let doublePath = capsulePath(in: l.bounds, inset: 0.5, repeatTwice: true)
            let dur = 2.4
            let offset = Double(seed % 7) * 0.25
            let tail = CAShapeLayer()
            tail.frame = l.bounds
            tail.path = doublePath
            tail.fillColor = nil
            tail.strokeColor = c
            tail.lineWidth = 1.75
            tail.lineCap = .round
            tail.lineJoin = .round
            tail.shadowColor = c
            tail.shadowOffset = .zero
            tail.shadowRadius = 5
            tail.shadowOpacity = side ? 0.65 : 0.95
            tail.strokeStart = 0
            tail.strokeEnd = 0.12
            let s1 = CABasicAnimation(keyPath: "strokeStart")
            s1.fromValue = 0.0
            s1.toValue = 0.5
            let e1 = CABasicAnimation(keyPath: "strokeEnd")
            e1.fromValue = 0.12
            e1.toValue = 0.62
            let g1 = CAAnimationGroup()
            g1.animations = [s1, e1]
            g1.duration = dur
            g1.repeatCount = .infinity
            g1.timeOffset = offset
            tail.add(g1, forKey: "orbitTail")
            l.addSublayer(tail)
            let head = CAShapeLayer()
            head.frame = l.bounds
            head.path = doublePath
            head.fillColor = nil
            head.strokeColor = fade(white, 0.92)
            head.lineWidth = 1.25
            head.lineCap = .round
            head.lineJoin = .round
            head.strokeStart = 0.09
            head.strokeEnd = 0.12
            let s2 = CABasicAnimation(keyPath: "strokeStart")
            s2.fromValue = 0.09
            s2.toValue = 0.59
            let e2 = CABasicAnimation(keyPath: "strokeEnd")
            e2.fromValue = 0.12
            e2.toValue = 0.62
            let g2 = CAAnimationGroup()
            g2.animations = [s2, e2]
            g2.duration = dur
            g2.repeatCount = .infinity
            g2.timeOffset = offset
            head.add(g2, forKey: "orbitHead")
            l.addSublayer(head)
        case .breathe:
            let ring = CAShapeLayer()
            ring.frame = l.bounds
            ring.path = capsulePath(in: l.bounds, inset: 0.5)
            ring.fillColor = nil
            ring.strokeColor = c
            ring.lineWidth = 1.25
            ring.shadowColor = c
            ring.shadowOffset = .zero
            ring.shadowRadius = 4
            ring.shadowOpacity = side ? 0.55 : 0.85
            l.addSublayer(ring)
            let dur = reduced ? 2.6 : 1.5
            ring.add(loop("opacity", 0.25, 1.0, dur, reverse: true, ease: .easeInEaseOut), forKey: "borderBreathe")
            if !reduced {
                ring.add(loop("lineWidth", 1.0, 2.0, dur, reverse: true, ease: .easeInEaseOut), forKey: "borderWidth")
                ring.add(loop("shadowRadius", 2.5, 8.0, dur, reverse: true, ease: .easeInEaseOut), forKey: "borderGlow")
            }
        case .shimmer:
            let glint = CAGradientLayer()
            glint.frame = l.bounds
            glint.startPoint = CGPoint(x: 0, y: 0)
            glint.endPoint = CGPoint(x: 1, y: 1)
            glint.colors = [fade(white, 0), fade(c, 0.4), fade(white, 0.95), fade(c, 0.4), fade(white, 0)]
            let mask = CAShapeLayer()
            mask.frame = l.bounds
            mask.path = capsulePath(in: l.bounds, inset: 0.75)
            mask.fillColor = nil
            mask.strokeColor = white
            mask.lineWidth = 1.75
            glint.mask = mask
            l.addSublayer(glint)
            if reduced {
                glint.locations = [0, 0.25, 0.5, 0.75, 1]
                glint.opacity = 0.5
            } else {
                glint.locations = [-0.6, -0.45, -0.3, -0.15, 0.0]
                glint.add(loop("locations", [-0.6, -0.45, -0.3, -0.15, 0.0], [1.4, 1.55, 1.7, 1.85, 2.0], 2.3 + Double(seed % 5) * 0.15), forKey: "borderShimmer")
            }
        case .rainbow:
            let neon = Palette.neon.map(cg)
            guard !neon.isEmpty else { return }
            if reduced {
                let band = CAGradientLayer()
                band.frame = l.bounds
                band.colors = neon
                band.startPoint = CGPoint(x: 0, y: 0.5)
                band.endPoint = CGPoint(x: 1, y: 0.5)
                let mask = CAShapeLayer()
                mask.frame = l.bounds
                mask.path = capsulePath(in: l.bounds, inset: 0.5)
                mask.fillColor = nil
                mask.strokeColor = white
                mask.lineWidth = 1.5
                band.mask = mask
                l.addSublayer(band)
                return
            }
            let ring = CAShapeLayer()
            ring.frame = l.bounds
            ring.path = capsulePath(in: l.bounds, inset: 0.5)
            ring.fillColor = nil
            ring.lineWidth = 1.5
            ring.strokeColor = neon[0]
            ring.shadowColor = neon[0]
            ring.shadowOffset = .zero
            ring.shadowRadius = 4
            ring.shadowOpacity = side ? 0.45 : 0.8
            let cycle = neon + [neon[0]]
            let stroke = CAKeyframeAnimation(keyPath: "strokeColor")
            stroke.values = cycle
            stroke.duration = 4.5
            stroke.repeatCount = .infinity
            ring.add(stroke, forKey: "rainbowStroke")
            let glow = CAKeyframeAnimation(keyPath: "shadowColor")
            glow.values = cycle
            glow.duration = 4.5
            glow.repeatCount = .infinity
            ring.add(glow, forKey: "rainbowGlow")
            l.addSublayer(ring)
        }
    }

    private func animateIcon(_ mark: CALayer, motion: IconMotion, reduced: Bool) {
        guard !reduced, motion != .none, mark.superlayer != nil else { return }
        mark.magnificationFilter = .linear
        mark.minificationFilter = .linear
        switch motion {
        case .none:
            break
        case .pulse:
            mark.add(loop("transform.scale", 1.0, 1.12, 0.85, reverse: true, ease: .easeInEaseOut), forKey: "iconScale")
            mark.add(loop("opacity", 1.0, 0.72, 0.85, reverse: true, ease: .easeInEaseOut), forKey: "iconFade")
        case .bounce:
            let hop = CAKeyframeAnimation(keyPath: "transform.translation.y")
            hop.values = [0, 2.2, -0.4, 0.6, 0, 0]
            hop.keyTimes = [0, 0.14, 0.26, 0.36, 0.46, 1.0]
            hop.timingFunctions = [
                CAMediaTimingFunction(name: .easeOut),
                CAMediaTimingFunction(name: .easeIn),
                CAMediaTimingFunction(name: .easeOut),
                CAMediaTimingFunction(name: .easeInEaseOut),
                CAMediaTimingFunction(name: .linear),
            ]
            hop.duration = 1.6
            hop.repeatCount = .infinity
            mark.add(hop, forKey: "iconBounce")
        case .spin:
            mark.add(loop("transform.rotation.z", 0.0, -CGFloat.pi * 2, 2.4, ease: .linear), forKey: "iconSpin")
        case .wiggle:
            let tilt = CAKeyframeAnimation(keyPath: "transform.rotation.z")
            tilt.values = [0, -0.14, 0.14, -0.10, 0.10, 0, 0]
            tilt.keyTimes = [0, 0.08, 0.16, 0.24, 0.32, 0.40, 1.0]
            tilt.duration = 1.8
            tilt.repeatCount = .infinity
            mark.add(tilt, forKey: "iconWiggle")
        }
    }

    private func attend(_ l: CALayer, clip: CALayer, dot: CALayer, color c: CGColor, rest: CGColor, look: PillLook, capsule: Bool, reduced: Bool, seed: Int) {
        let glows = l.shadowOpacity > 0 && look.style != "glass" && look.style != "frosted"
        func soft(_ dur: Double) {
            if glows {
                l.add(loop("shadowOpacity", 1.0, 0.15, dur, reverse: true, ease: .easeInEaseOut), forKey: "p")
            } else {
                l.add(loop("opacity", l.opacity, l.opacity * 0.55, dur, reverse: true, ease: .easeInEaseOut), forKey: "p")
            }
        }
        let hot = look.style == "solid" ? rgb(255, 255, 255, 0.95) : fade(c, 0.85)
        func flash() {
            if capsule {
                let k = CAKeyframeAnimation(keyPath: "backgroundColor")
                k.values = [rest, hot, rest]
                k.keyTimes = [0, 0.3, 1]
                k.duration = StripTiming.flashPeriod(base: 0.5, speed: 1)
                k.repeatCount = .infinity
                l.add(k, forKey: "flash")
            } else {
                let k = CAKeyframeAnimation(keyPath: "opacity")
                k.values = [l.opacity, l.opacity * 0.25, l.opacity]
                k.keyTimes = [0, 0.3, 1]
                k.duration = StripTiming.flashPeriod(base: 0.5, speed: 1)
                k.repeatCount = .infinity
                l.add(k, forKey: "flash")
            }
        }
        func shake() {
            let s = CAKeyframeAnimation(keyPath: "transform.translation.x")
            s.values = [0, -3, 3, -2, 2, 0, 0]
            s.keyTimes = [0, 0.05, 0.1, 0.15, 0.2, 0.25, 1]
            s.duration = 1.0
            s.repeatCount = .infinity
            l.add(s, forKey: "shake")
        }
        switch look.attention {
        case .none:
            break
        case .pulse:
            soft(reduced ? 1.4 : 0.7)
            dot.add(loop("opacity", 1.0, 0.2, reduced ? 1.4 : 0.7, reverse: true), forKey: "p")
        case .shimmer:
            if !reduced {
                let sh = CAGradientLayer()
                sh.frame = clip.bounds
                let tone = look.style == "solid" ? white : c
                sh.colors = [fade(tone, 0), fade(tone, capsule ? 0.45 : 0.22), fade(tone, 0)]
                sh.startPoint = CGPoint(x: 0, y: 0.5)
                sh.endPoint = CGPoint(x: 1, y: 0.5)
                sh.locations = [-0.4, -0.2, 0]
                clip.addSublayer(sh)
                sh.add(loop("locations", [-0.4, -0.2, 0], [1.0, 1.2, 1.4], 1.6 + Double(seed % 5) * 0.15), forKey: "scan")
            }
            dot.add(loop("opacity", 1.0, 0.25, reduced ? 1.4 : 0.6, reverse: true), forKey: "p")
        case .flash:
            if reduced { soft(1.4) } else { flash() }
        case .shake:
            if reduced { soft(1.4) } else { shake() }
        case .alarm:
            if reduced {
                if capsule && (look.style == "neon" || look.style == "aurora") { l.backgroundColor = darker(c, 0.35).copy(alpha: 0.95) }
                soft(1.4)
                break
            }
            flash()
            shake()
            if glows { l.add(loop("shadowRadius", 6, 16, 0.25, reverse: true), forKey: "g") }
        }
    }

    static func centeredScale(_ s: CGFloat, size: CGSize) -> CATransform3D {
        let tx = size.width * (1 - s) / 2
        let ty = size.height * (1 - s) / 2
        return CATransform3DConcat(CATransform3DMakeScale(s, s, 1), CATransform3DMakeTranslation(tx, ty, 0))
    }

    static func pop(_ layer: CALayer, hovered: Bool = false, reduced: Bool) {
        guard !reduced else { return }
        let base = hovered ? centeredScale(1.035, size: layer.bounds.size) : CATransform3DIdentity
        let peak = centeredScale(hovered ? 1.075 : 1.055, size: layer.bounds.size)
        let k = CAKeyframeAnimation(keyPath: "transform")
        k.values = [base, peak, base]
        k.keyTimes = [0, 0.45, 1]
        k.duration = 0.22
        k.timingFunctions = [
            CAMediaTimingFunction(name: .easeOut),
            CAMediaTimingFunction(name: .easeInEaseOut),
        ]
        layer.add(k, forKey: "valuePop")
    }

    static func applyHover(_ layer: CALayer, on: Bool, reduced: Bool, animated: Bool = true) {
        let target = (!reduced && on) ? centeredScale(1.035, size: layer.bounds.size) : CATransform3DIdentity
        let borderOpacity: Float = (!reduced && on) ? 0.55 : 0
        let hb = layer.sublayers?.first { $0.name == hoverBorderName }
        let dur: CFTimeInterval = on ? 0.16 : 0.18
        let ease: CAMediaTimingFunctionName = on ? .easeOut : .easeInEaseOut
        if animated && !reduced {
            let fromT = layer.presentation()?.transform ?? layer.transform
            let tAnim = CABasicAnimation(keyPath: "transform")
            tAnim.fromValue = NSValue(caTransform3D: fromT)
            tAnim.toValue = NSValue(caTransform3D: target)
            tAnim.duration = dur
            tAnim.timingFunction = CAMediaTimingFunction(name: ease)
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            layer.transform = target
            CATransaction.commit()
            layer.add(tAnim, forKey: "hoverScale")
            if let hb {
                let fromO = hb.presentation()?.opacity ?? hb.opacity
                let oAnim = CABasicAnimation(keyPath: "opacity")
                oAnim.fromValue = fromO
                oAnim.toValue = borderOpacity
                oAnim.duration = dur
                oAnim.timingFunction = CAMediaTimingFunction(name: ease)
                CATransaction.begin()
                CATransaction.setDisableActions(true)
                hb.opacity = borderOpacity
                CATransaction.commit()
                hb.add(oAnim, forKey: "hoverBorder")
            }
        } else {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            layer.removeAnimation(forKey: "hoverScale")
            layer.transform = target
            if let hb {
                hb.removeAnimation(forKey: "hoverBorder")
                hb.opacity = borderOpacity
            }
            CATransaction.commit()
        }
    }

    static func enter(_ layer: CALayer, _ entrance: Entrance, at: CGPoint, begin: CFTimeInterval, reduced: Bool) {
        let a = CABasicAnimation(keyPath: "opacity")
        a.fromValue = 0
        a.toValue = layer.opacity
        a.duration = 0.3
        a.beginTime = begin
        a.fillMode = .backwards
        layer.add(a, forKey: "in")
        if reduced { return }
        switch entrance {
        case .fade:
            break
        case .drop:
            let m = CABasicAnimation(keyPath: "position.y")
            m.fromValue = at.y + 10
            m.toValue = at.y
            m.duration = 0.3
            m.beginTime = begin
            m.fillMode = .backwards
            m.timingFunction = CAMediaTimingFunction(name: .easeOut)
            layer.add(m, forKey: "drop")
        case .slide:
            let m = CABasicAnimation(keyPath: "position.x")
            m.fromValue = at.x - 36
            m.toValue = at.x
            m.duration = 0.35
            m.beginTime = begin
            m.fillMode = .backwards
            m.timingFunction = CAMediaTimingFunction(name: .easeOut)
            layer.add(m, forKey: "slide")
        case .pop:
            let k = CAKeyframeAnimation(keyPath: "transform")
            k.values = [
                centeredScale(0.5, size: layer.bounds.size),
                centeredScale(1.12, size: layer.bounds.size),
                CATransform3DIdentity,
            ]
            k.keyTimes = [0, 0.7, 1]
            k.duration = 0.35
            k.beginTime = begin
            k.fillMode = .backwards
            layer.add(k, forKey: "pop")
        }
    }
}
