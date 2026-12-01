import Foundation

public struct StyleInfo: Equatable, Sendable {
    public let id: String
    public let name: String
    public let summary: String
    public let colors: [String]

    public init(_ id: String, _ name: String, _ summary: String, _ colors: [String] = []) {
        self.id = id
        self.name = name
        self.summary = summary
        self.colors = colors
    }
}

public enum Palette {
    public static let cyan = "#00F0FF"
    public static let magenta = "#FF28C8"
    public static let yellow = "#FFE628"
    public static let green = "#3CFF96"
    public static let red = "#FF2846"
    public static let violet = "#8C5AFF"
    public static let amber = "#FFB428"
    public static let orange = "#FF7828"
    public static let white = "#FFFFFF"
    public static let blue = "#2878FF"
    public static let neon = [cyan, violet, magenta, orange, yellow, green]
}

public enum StripStyles {
    public static let none = "none"
    public static let maxFlashesPerSecond = 2.0

    public static let all: [StyleInfo] = [
        StyleInfo("none", "Off", "No strip animation"),
        StyleInfo("comets", "Comets", "Two comets with halos racing in opposite directions", [Palette.cyan, Palette.magenta, Palette.violet]),
        StyleInfo("rainbow", "Rainbow", "A full width multicolor band scrolling over a breathing glow", Palette.neon),
        StyleInfo("chase", "Chase", "Marquee lights in two alternating colors", [Palette.amber, Palette.magenta]),
        StyleInfo("breath", "Breath", "A solid line with a slow breathing glow", [Palette.red]),
        StyleInfo("strobe", "Strobe", "A flashing line, a wash over the menu bar and crossing sparks", [Palette.red, Palette.white, Palette.yellow]),
        StyleInfo("burst", "Burst", "A burst expanding from the center that fades out", [Palette.green]),
        StyleInfo("wave", "Wave", "A slow gentle wave", [Palette.orange]),
        StyleInfo("scanner", "Scanner", "A bright eye sweeping back and forth with a trail", [Palette.red, Palette.orange]),
        StyleInfo("plasma", "Plasma", "Slow multicolor drift in two layers", [Palette.magenta, Palette.violet, Palette.cyan, Palette.blue]),
        StyleInfo("heartbeat", "Heartbeat", "Pulse blips travelling along the line", [Palette.green, Palette.cyan]),
        StyleInfo("equalizer", "Equalizer", "Segments rising and falling in brightness", [Palette.cyan, Palette.violet, Palette.magenta]),
        StyleInfo("meteors", "Meteor shower", "Many small comets at different speeds", [Palette.cyan, Palette.white, Palette.violet, Palette.magenta]),
        StyleInfo("glitch", "Glitch", "Segments jumping with a red and cyan split", [Palette.cyan, Palette.red, Palette.white]),
        StyleInfo("aurora", "Aurora", "Soft green and violet waves with a deep glow", [Palette.green, Palette.violet, Palette.cyan]),
        StyleInfo("police", "Police", "Left and right halves alternating", [Palette.red, Palette.blue]),
        StyleInfo("progress", "Progress", "Fills from left to right, once per cycle", [Palette.cyan, Palette.magenta]),
        StyleInfo("sparkle", "Sparkle", "Small points twinkling along the line", [Palette.white, Palette.cyan, Palette.yellow]),
        StyleInfo("solid", "Solid", "A steady line that breathes slowly, in any color", [Palette.cyan]),
        StyleInfo("segments", "Segments", "One colored segment per active pill", Palette.neon),
    ]

    public static func info(_ id: String) -> StyleInfo? { all.first { $0.id == id } }
    public static func known(_ id: String) -> Bool { info(id) != nil }
}

public enum PillStyles {
    public static let all: [StyleInfo] = [
        StyleInfo("neon", "Neon outline", "Dark capsule with a glowing colored border"),
        StyleInfo("solid", "Solid", "Capsule filled with the color, dark text"),
        StyleInfo("glass", "Glass", "Translucent capsule with a soft highlight"),
        StyleInfo("aurora", "Aurora", "Dark capsule with a soft iridescent shifting dual-color border glow"),
        StyleInfo("frosted", "Frosted", "Adaptive translucent capsule with crisp hairline border and subtle depth"),
        StyleInfo("accent", "Accent", "Tinted glass capsule with soft translucent opacity and crisp top highlight"),
        StyleInfo("minimal", "Minimal", "Text and dot only, no capsule"),
        StyleInfo("terminal", "Terminal", "Square brackets around the text, no capsule"),
    ]

    public static func info(_ id: String) -> StyleInfo? { all.first { $0.id == id } }
    public static func known(_ id: String) -> Bool { info(id) != nil }
}

public enum Attention: String, CaseIterable, Sendable {
    case none, pulse, shimmer, flash, shake, alarm
}

public enum Entrance: String, CaseIterable, Sendable {
    case drop, slide, pop, fade
}

public enum BorderMotion: String, CaseIterable, Sendable {
    case none, orbit, breathe, shimmer, rainbow
}

public enum IconMotion: String, CaseIterable, Sendable {
    case none, pulse, bounce, spin, wiggle
}

public enum PillProgress {
    public static func fraction(value: Double?, goal: Double?) -> Double? {
        guard let value, let goal, value.isFinite, goal.isFinite, goal > 0 else { return nil }
        return min(max(value / goal, 0), 1)
    }

    public static func reached(value: Double?, goal: Double?) -> Bool {
        guard let value, let goal, value.isFinite, goal.isFinite, goal > 0 else { return false }
        return value >= goal
    }
}

public struct HexColor: Equatable, Sendable {
    public let r: Double
    public let g: Double
    public let b: Double
    public let a: Double

    public init?(_ text: String) {
        var s = text.trimmingCharacters(in: .whitespaces)
        if s.hasPrefix("#") { s.removeFirst() }
        if s.count == 3 || s.count == 4 { s = s.map { "\($0)\($0)" }.joined() }
        guard s.count == 6 || s.count == 8, s.allSatisfy(\.isHexDigit), let v = UInt64(s, radix: 16) else { return nil }
        if s.count == 6 {
            r = Double((v >> 16) & 0xff) / 255
            g = Double((v >> 8) & 0xff) / 255
            b = Double(v & 0xff) / 255
            a = 1
        } else {
            r = Double((v >> 24) & 0xff) / 255
            g = Double((v >> 16) & 0xff) / 255
            b = Double((v >> 8) & 0xff) / 255
            a = Double(v & 0xff) / 255
        }
    }

    public init(r: Double, g: Double, b: Double, a: Double = 1) {
        self.r = r
        self.g = g
        self.b = b
        self.a = a
    }

    public var hex: String {
        func c(_ v: Double) -> String { String(format: "%02X", Int((min(max(v, 0), 1) * 255).rounded())) }
        return "#" + c(r) + c(g) + c(b) + (a < 0.999 ? c(a) : "")
    }

    public static func clean(_ list: [String], limit: Int = 8) -> [String] {
        Array(list.compactMap { HexColor($0)?.hex }.prefix(limit))
    }
}
