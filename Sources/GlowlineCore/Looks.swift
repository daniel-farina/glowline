import Foundation

public struct StripLook: Equatable, Sendable {
    public var enabled: Bool
    public var style: String
    public var colors: [String]
    public var speed: Double
    public var intensity: Double
    public var thickness: Double
    public var glow: Double

    public init(style: String, colors: [String] = [], enabled: Bool = true, speed: Double = 1, intensity: Double = 1, thickness: Double = 0, glow: Double = 1) {
        self.enabled = enabled
        self.style = style
        self.colors = colors
        self.speed = speed
        self.intensity = intensity
        self.thickness = thickness
        self.glow = glow
    }

    public var palette: [String] {
        colors.isEmpty ? (StripStyles.info(style)?.colors ?? []) : colors
    }

    public static let speedRange = 0.25...3.0
    public static let intensityRange = 0.2...1.5
    public static let thicknessRange = 0.0...4.0
    public static let glowRange = 0.0...2.0

    var json: [String: Any] {
        ["enabled": enabled, "style": style, "colors": colors, "speed": speed, "intensity": intensity, "thickness": thickness, "glow": glow]
    }
}

public struct PillLook: Equatable, Sendable {
    public var style: String
    public var attention: Attention
    public var entrance: Entrance
    public var border: BorderMotion
    public var icon: IconMotion

    public init(style: String = "neon", attention: Attention = .none, entrance: Entrance = .drop, border: BorderMotion = .none, icon: IconMotion = .none) {
        self.style = style
        self.attention = attention
        self.entrance = entrance
        self.border = border
        self.icon = icon
    }

    var json: [String: Any] {
        ["style": style, "attention": attention.rawValue, "entrance": entrance.rawValue, "border": border.rawValue, "icon": icon.rawValue]
    }
}

public enum StripTiming {
    public static func flashPeriod(base: Double, speed: Double) -> Double {
        max(1 / StripStyles.maxFlashesPerSecond, base / max(speed, 0.01))
    }

    public static func duration(_ base: Double, speed: Double) -> Double {
        base / min(max(speed, StripLook.speedRange.lowerBound), StripLook.speedRange.upperBound)
    }
}

public struct Looks: Equatable, Sendable {
    public var strips: [Effect: StripLook]
    public var pills: [Kind: PillLook]

    public static let fileName = "animations.json"

    public static var path: String {
        (Paths.home as NSString).appendingPathComponent(fileName)
    }

    public static func standard(_ effect: Effect) -> StripLook {
        switch effect {
        case .idle: return StripLook(style: "none")
        case .wave: return StripLook(style: "wave", colors: [Palette.orange])
        case .done: return StripLook(style: "burst", colors: [Palette.green])
        case .rainbow: return StripLook(style: "rainbow", colors: Palette.neon)
        case .working: return StripLook(style: "comets", colors: [Palette.cyan, Palette.magenta, Palette.violet])
        case .needs: return StripLook(style: "chase", colors: [Palette.amber, Palette.magenta])
        case .blocked: return StripLook(style: "breath", colors: [Palette.red])
        case .critical: return StripLook(style: "strobe", colors: [Palette.red, Palette.white, Palette.yellow])
        }
    }

    public static func standard(_ kind: Kind) -> PillLook {
        switch kind {
        case .working: return PillLook(attention: .shimmer, border: .orbit, icon: .pulse)
        case .magenta, .violet: return PillLook(attention: .shimmer, border: .orbit)
        case .needs: return PillLook(attention: .pulse, border: .breathe, icon: .pulse)
        case .blocked: return PillLook(border: .breathe, icon: .wiggle)
        case .critical: return PillLook(attention: .alarm, border: .orbit, icon: .wiggle)
        case .done: return PillLook(border: .none, icon: .bounce)
        case .info: return PillLook()
        }
    }

    public static var standard: Looks {
        Looks(strips: Dictionary(uniqueKeysWithValues: Effect.allCases.map { ($0, standard($0)) }),
              pills: Dictionary(uniqueKeysWithValues: Kind.allCases.map { ($0, standard($0)) }))
    }

    public init(strips: [Effect: StripLook], pills: [Kind: PillLook]) {
        self.strips = strips
        self.pills = pills
    }

    public func strip(_ effect: Effect) -> StripLook { strips[effect] ?? Looks.standard(effect) }
    public func pill(_ kind: Kind) -> PillLook { pills[kind] ?? Looks.standard(kind) }

    public static func parse(_ data: Data) -> (looks: Looks, problems: [String]) {
        var out = Looks.standard
        var problems: [String] = []
        guard let o = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
            return (out, ["the file is not a JSON object"])
        }
        func number(_ v: Any?, _ range: ClosedRange<Double>, _ fallback: Double) -> Double {
            guard let n = v as? NSNumber, !(v is String) else { return fallback }
            return min(max(n.doubleValue, range.lowerBound), range.upperBound)
        }
        for (key, value) in (o["strips"] as? [String: Any]) ?? [:] {
            guard let effect = Effect(rawValue: key) else {
                problems.append("unknown alert type \"\(key)\"")
                continue
            }
            guard let s = value as? [String: Any] else { continue }
            var look = Looks.standard(effect)
            if let id = s["style"] as? String {
                if StripStyles.known(id) {
                    if id != look.style { look.colors = [] }
                    look.style = id
                } else {
                    problems.append("unknown strip style \"\(id)\" for \(key)")
                }
            }
            if let list = s["colors"] as? [Any] {
                let texts = list.compactMap { $0 as? String }
                let clean = HexColor.clean(texts)
                if clean.count != list.count { problems.append("some colors for \(key) are not hex colors") }
                if !clean.isEmpty || list.isEmpty { look.colors = clean }
            }
            if let b = s["enabled"] as? Bool { look.enabled = b }
            look.speed = number(s["speed"], StripLook.speedRange, look.speed)
            look.intensity = number(s["intensity"], StripLook.intensityRange, look.intensity)
            look.thickness = number(s["thickness"], StripLook.thicknessRange, look.thickness)
            look.glow = number(s["glow"], StripLook.glowRange, look.glow)
            out.strips[effect] = look
        }
        for (key, value) in (o["pills"] as? [String: Any]) ?? [:] {
            guard let kind = Kind(rawValue: key) else {
                problems.append("unknown pill kind \"\(key)\"")
                continue
            }
            guard let s = value as? [String: Any] else { continue }
            var look = Looks.standard(kind)
            if let id = s["style"] as? String {
                if PillStyles.known(id) { look.style = id } else { problems.append("unknown pill style \"\(id)\" for \(key)") }
            }
            if let a = s["attention"] as? String {
                if let v = Attention(rawValue: a) { look.attention = v } else { problems.append("unknown attention \"\(a)\" for \(key)") }
            }
            if let e = s["entrance"] as? String {
                if let v = Entrance(rawValue: e) { look.entrance = v } else { problems.append("unknown entrance \"\(e)\" for \(key)") }
            }
            if let b = s["border"] as? String {
                if let v = BorderMotion(rawValue: b) { look.border = v } else { problems.append("unknown border \"\(b)\" for \(key)") }
            }
            if let i = s["icon"] as? String {
                if let v = IconMotion(rawValue: i) { look.icon = v } else { problems.append("unknown icon \"\(i)\" for \(key)") }
            }
            out.pills[kind] = look
        }
        return (out, problems)
    }

    public var data: Data {
        var s: [String: Any] = [:]
        for e in Effect.allCases { s[e.rawValue] = strip(e).json }
        var p: [String: Any] = [:]
        for k in Kind.allCases { p[k.rawValue] = pill(k).json }
        let o: [String: Any] = ["strips": s, "pills": p]
        return (try? JSONSerialization.data(withJSONObject: o, options: [.prettyPrinted, .sortedKeys])) ?? Data("{}".utf8)
    }

    public static func load(_ path: String = Looks.path) -> (looks: Looks, problems: [String]) {
        guard let d = FileManager.default.contents(atPath: path) else { return (Looks.standard, []) }
        return parse(d)
    }

    @discardableResult
    public func save(_ path: String = Looks.path) -> Bool {
        let dir = (path as NSString).deletingLastPathComponent
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        return (try? data.write(to: URL(fileURLWithPath: path), options: .atomic)) != nil
    }
}

public struct StripRequest: Equatable, Sendable {
    public let source: String
    public let effect: Effect
    public let style: String?
    public let colors: [String]

    public static func parse(_ line: String) -> StripRequest? {
        guard let d = line.data(using: .utf8),
              let o = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any],
              o["op"] as? String == "strip",
              let source = o["source"] as? String, !source.isEmpty,
              let name = o["effect"] as? String, let effect = Effect(rawValue: name) else { return nil }
        let style = (o["style"] as? String).flatMap { StripStyles.known($0) ? $0 : nil }
        let colors = HexColor.clean(((o["colors"] as? [Any]) ?? []).compactMap { $0 as? String })
        return StripRequest(source: source, effect: effect, style: style, colors: colors)
    }

    public var asks: Bool { style != nil || !colors.isEmpty }

    public func apply(to look: StripLook) -> StripLook {
        var out = look
        if let style, style != look.style {
            out.style = style
            out.colors = []
        }
        if !colors.isEmpty { out.colors = colors }
        return out
    }
}

public struct StripRequests: Equatable, Sendable {
    private var asked: [String: StripRequest] = [:]

    public init() {}

    public mutating func note(_ line: String) {
        if let r = StripRequest.parse(line) {
            asked[r.source] = r.effect != .idle && r.asks ? r : nil
            return
        }
        guard let d = line.data(using: .utf8),
              let o = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any],
              o["op"] as? String == "clear", let source = o["source"] as? String else { return }
        asked[source] = nil
    }

    public func look(for effect: Effect, base: StripLook) -> StripLook {
        let match = asked.values.filter { $0.effect == effect }.sorted { $0.source < $1.source }.first
        return match?.apply(to: base) ?? base
    }

    public var isEmpty: Bool { asked.isEmpty }
}
