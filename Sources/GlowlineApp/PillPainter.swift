import AppKit
import GlowlineCore
import QuartzCore

struct PillPainter {
    let scale: CGFloat

    static let font = NSFont.monospacedSystemFont(ofSize: 11, weight: .semibold)

    func snap(_ v: CGFloat) -> CGFloat { (v * scale).rounded() / scale }

    func make(_ p: Pill, form: PillForm, icons: IconSet, height h: CGFloat, look: PillLook, reduced: Bool) -> CALayer {
        let d = p.display(as: form, icons: icons)
        let str = NSAttributedString(string: d.text.uppercased(), attributes: [.font: PillPainter.font, .foregroundColor: NSColor(white: 0.96, alpha: 1), .kern: 0.6])
        return make(text: str, color: tint(p.kind), side: p.zone != .center, height: h, look: look, reduced: reduced, seed: p.text.count,
                    leading: d.leading, trailing: d.trailing)
    }

    func make(text given: NSAttributedString, color c: CGColor, side: Bool, height h: CGFloat, look: PillLook, reduced: Bool, seed: Int,
              leading: IconSpec? = nil, trailing: IconSpec? = nil) -> CALayer {
        let style = look.style
        let capsule = style == "neon" || style == "solid" || style == "glass"
        let str = NSMutableAttributedString(attributedString: given)
        let plain: [NSAttributedString.Key: Any] = given.length > 0 ? given.attributes(at: 0, effectiveRange: nil)
            : [.font: PillPainter.font, .foregroundColor: NSColor(white: 0.96, alpha: 1), .kern: 0.6]
        let inkTone = style == "solid" ? rgb(12, 12, 16) : (c == tint(.info) ? rgb(208, 208, 220) : c)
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
        }
        let dot = CALayer()
        if hasDot {
            let dc = style == "solid" ? rgb(12, 12, 16) : c
            dot.frame = CGRect(x: dotX, y: (h - 6) / 2, width: 6, height: 6)
            dot.cornerRadius = 3
            dot.backgroundColor = dc
            dot.shadowColor = dc
            dot.shadowRadius = 4
            dot.shadowOpacity = style == "solid" ? 0 : 1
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
            il.position = CGPoint(x: snap(x - art.align.minX), y: snap(middle - art.align.midY))
            if style == "neon" || style == "minimal" || style == "terminal" {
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
        attend(l, clip: clip, dot: mark, color: c, rest: rest, look: look, capsule: capsule, reduced: reduced, seed: seed)
        return l
    }

    private func attend(_ l: CALayer, clip: CALayer, dot: CALayer, color c: CGColor, rest: CGColor, look: PillLook, capsule: Bool, reduced: Bool, seed: Int) {
        let glows = l.shadowOpacity > 0 && look.style != "glass"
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
                if capsule && look.style == "neon" { l.backgroundColor = darker(c, 0.35).copy(alpha: 0.95) }
                soft(1.4)
                break
            }
            flash()
            shake()
            if glows { l.add(loop("shadowRadius", 6, 16, 0.25, reverse: true), forKey: "g") }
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
            let k = CAKeyframeAnimation(keyPath: "transform.scale")
            k.values = [0.5, 1.12, 1.0]
            k.keyTimes = [0, 0.7, 1]
            k.duration = 0.35
            k.beginTime = begin
            k.fillMode = .backwards
            layer.add(k, forKey: "pop")
        }
    }
}
