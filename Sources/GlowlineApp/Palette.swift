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
