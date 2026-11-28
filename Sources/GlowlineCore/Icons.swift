import Foundation

public enum IconSet: String, CaseIterable, Sendable {
    case symbols, emoji, none

    public var title: String {
        switch self {
        case .symbols: return "Symbols"
        case .emoji: return "Emoji"
        case .none: return "None"
        }
    }
}

public enum IconSpec: Equatable, Sendable {
    case symbol(names: [String], variable: Double?)
    case text(String)

    public var isSymbol: Bool {
        if case .symbol = self { return true }
        return false
    }

    public var signature: String {
        switch self {
        case let .symbol(names, variable): return "sf:" + names.joined(separator: ",") + (variable.map { "@\(Int(($0 * 100).rounded()))" } ?? "")
        case let .text(t): return "t:" + t
        }
    }
}

public struct PillDisplay: Equatable, Sendable {
    public var leading: IconSpec?
    public var text: String
    public var trailing: IconSpec?

    public var signature: String {
        (leading?.signature ?? "") + "\u{1f}" + text + "\u{1f}" + (trailing?.signature ?? "")
    }
}

public enum Icons {
    public static let prefix = "sf:"

    public static func symbolLike(_ s: String) -> Bool {
        if s.hasPrefix(prefix) { return s.count > prefix.count }
        guard s.count >= 2, s.count <= 80, let first = s.first, first.isASCII, first.isLowercase else { return false }
        return s.allSatisfy { $0.isASCII && ($0.isLowercase || $0.isNumber || $0 == ".") } && !s.hasSuffix(".") && !s.contains("..")
    }

    public static func ref(_ raw: String?) -> IconSpec? {
        guard let raw, !raw.isEmpty else { return nil }
        if raw.hasPrefix(prefix) {
            let name = String(raw.dropFirst(prefix.count))
            return name.isEmpty ? nil : .symbol(names: [name], variable: nil)
        }
        return symbolLike(raw) ? .symbol(names: [raw], variable: nil) : .text(raw)
    }

    public static func battery(_ percent: Double?, charging: Bool) -> [String] {
        let p = percent ?? 100
        let level: String
        switch p {
        case ..<13: level = "0"
        case ..<38: level = "25"
        case ..<63: level = "50"
        case ..<88: level = "75"
        default: level = "100"
        }
        if charging { return ["battery.100percent.bolt", "battery.100.bolt", "bolt.fill"] }
        return ["battery.\(level)percent", "battery.\(level)", "battery.100percent"]
    }

    public static func weather(code: Int, day: Bool) -> [String] {
        switch code {
        case 0: return day ? ["sun.max.fill"] : ["moon.stars.fill", "moon.fill"]
        case 1, 2: return day ? ["cloud.sun.fill"] : ["cloud.moon.fill"]
        case 3: return ["cloud.fill"]
        case 45, 48: return ["cloud.fog.fill"]
        case 51, 53, 55, 56, 57: return ["cloud.drizzle.fill"]
        case 61, 63, 65, 66, 67, 80, 81, 82: return day ? ["cloud.rain.fill"] : ["cloud.moon.rain.fill", "cloud.rain.fill"]
        case 71, 73, 75, 77, 85, 86: return ["cloud.snow.fill", "snowflake"]
        case 95, 96, 99: return ["cloud.bolt.rain.fill", "cloud.bolt.fill"]
        default: return ["thermometer.medium", "thermometer"]
        }
    }

    static let nightGlyphs: Set<String> = ["\u{1F319}", "\u{2601}\u{FE0F}"]

    public static let health: [String: [String]] = [
        "steps": ["figure.walk"],
        "energy": ["flame.fill"],
        "distance": ["point.topleft.down.to.point.bottomright.curvepath.fill", "point.topleft.down.curvedto.point.bottomright.up.fill", "location.fill"],
        "stand": ["figure.stand"],
        "exercise": ["figure.run"],
        "sleep": ["bed.double.fill"],
        "restingHeart": ["heart.fill"],
        "heart": ["waveform.path.ecg"],
        "walkingHeart": ["heart.circle.fill"],
        "workouts": ["dumbbell.fill", "figure.strengthtraining.traditional"],
        "mindful": ["brain.head.profile"],
        "water": ["drop.fill"],
        "flights": ["stairs", "figure.stairs"],
    ]

    public static let system: [String: [String]] = [
        "cpu": ["cpu.fill", "cpu"],
        "memory": ["memorychip.fill", "memorychip"],
        "disk": ["internaldrive.fill", "internaldrive"],
    ]

    public static func agent(_ kind: Kind) -> [String] {
        switch kind {
        case .working, .magenta, .violet: return ["terminal.fill", "terminal"]
        case .needs: return ["hand.raised.fill"]
        case .blocked: return ["xmark.octagon.fill"]
        case .critical: return ["exclamationmark.octagon.fill", "exclamationmark.triangle.fill"]
        case .done: return ["checkmark.circle.fill"]
        case .info: return ["terminal"]
        }
    }

    public static func curated(_ p: Pill) -> IconSpec? {
        let id = p.metric ?? p.id
        let label = (p.label ?? "").uppercased()
        let body = p.body.uppercased()
        func plain(_ names: [String]) -> IconSpec { .symbol(names: names, variable: nil) }
        switch p.source {
        case "health":
            if id == "battery" {
                if label.contains("LOW POWER") { return plain(["battery.25percent", "battery.25"]) }
                return plain(battery(p.value, charging: label.contains("CHARGING")))
            }
            if id == "water", let sent = p.icon {
                if sent.unicodeScalars.contains("\u{26A0}") { return plain(["drop.triangle.fill", "exclamationmark.triangle.fill"]) }
                if sent.unicodeScalars.contains("\u{23F3}") { return plain(["drop.halffull", "drop"]) }
            }
            return health[id].map(plain)
        case "battery":
            if id == "battery" { return plain(battery(p.value, charging: label.contains("CHARGING"))) }
            if id.hasPrefix("battery.keyboard") { return plain(["keyboard.fill", "keyboard"]) }
            if id.hasPrefix("battery.mouse") { return plain(["magicmouse.fill", "computermouse.fill", "computermouse"]) }
            if id.hasPrefix("battery.trackpad") { return plain(["rectangle.and.hand.point.up.left.fill", "hand.point.up.left.fill"]) }
            return plain(battery(p.value, charging: false))
        case "system":
            if id == "pressure" {
                let level = p.value ?? 0
                return plain(level >= 2 ? ["gauge.with.dots.needle.100percent", "gauge.high", "gauge"] : (level >= 1 ? ["gauge.with.dots.needle.67percent", "gauge.medium", "gauge"] : ["gauge.with.dots.needle.33percent", "gauge.low", "gauge"]))
            }
            if id == "thermal" {
                let heat = p.value ?? 0
                return plain(heat >= 2 ? ["thermometer.high", "thermometer"] : (heat >= 1 ? ["thermometer.medium", "thermometer"] : ["thermometer.low", "thermometer"]))
            }
            return system[id].map(plain)
        case "network":
            if id == "vpn" { return plain((p.value ?? 0) > 0 ? ["lock.shield.fill", "lock.fill"] : ["lock.open.fill", "lock.open"]) }
            if id == "online" {
                if body.contains("OFFLINE") { return plain(["wifi.slash"]) }
                if body.contains("WI-FI") { return .symbol(names: ["wifi"], variable: nil) }
                if body.contains("WIRED") { return plain(["cable.connector", "network"]) }
                if body.contains("HOTSPOT") { return plain(["personalhotspot"]) }
                if body.contains("CELLULAR") { return plain(["antenna.radiowaves.left.and.right"]) }
                return plain(["network", "globe"])
            }
            return nil
        case "focus":
            if label.contains("PAUSED") { return plain(["pause.circle.fill"]) }
            if label.contains("BREAK") { return plain(["cup.and.saucer.fill"]) }
            return plain(["timer"])
        case "clock":
            return plain(["clock.fill", "clock"])
        case "weather":
            if id == "temperature" || id == "condition" {
                let night = p.icon.map { nightGlyphs.contains($0) } ?? false
                if id == "condition", let v = p.value { return plain(weather(code: Int(v), day: !night)) }
                return plain(["thermometer.medium", "thermometer"])
            }
            return nil
        case "calendar":
            return plain(["calendar"])
        case "sitting":
            return plain(["figure.seated.side.right", "figure.seated.side", "chair.fill", "figure.stand"])
        case "phone":
            return plain(["iphone.gen3", "iphone"])
        case "godterm":
            if p.text.hasPrefix("+") { return nil }
            return plain(agent(p.kind))
        default:
            return nil
        }
    }

    public static let marks: [(emoji: String, symbol: String, plain: String)] = [
        ("\u{2713}", "checkmark.circle.fill", "\u{2713}"),
        ("\u{2705}", "checkmark.circle.fill", "\u{2713}"),
        ("\u{26A0}\u{FE0F}", "exclamationmark.triangle.fill", "!"),
        ("\u{2639}\u{FE0F}", "arrow.down.circle.fill", "\u{2193}"),
        ("\u{1F4A7}", "drop.fill", "~"),
    ]

    public static func plain(_ raw: String?) -> String? {
        guard let raw, !raw.isEmpty else { return nil }
        guard symbolLike(raw) else { return raw }
        let name = raw.hasPrefix(prefix) ? String(raw.dropFirst(prefix.count)) : raw
        return marks.first { $0.symbol == name }?.plain
    }

    public static func resolve(_ p: Pill, set: IconSet) -> IconSpec? {
        if set == .none { return nil }
        if let chosen = p.chosen, !chosen.isEmpty { return filled(ref(chosen), p) }
        if set == .symbols, let c = curated(p) { return c }
        return filled(ref(p.icon), p)
    }

    static func filled(_ spec: IconSpec?, _ p: Pill) -> IconSpec? {
        guard case let .symbol(names, nil)? = spec, let v = p.value, let g = p.goal, g > 0 else { return spec }
        return .symbol(names: names, variable: min(1, max(0, v / g)))
    }

    public static func mark(_ raw: String?, set: IconSet) -> IconSpec? {
        guard let raw, !raw.isEmpty else { return nil }
        guard let r = ref(raw) else { return nil }
        if set == .symbols { return r }
        if case let .symbol(names, _) = r {
            if let m = marks.first(where: { names.contains($0.symbol) }) { return .text(set == .emoji ? m.emoji : m.plain) }
            return r
        }
        return r
    }

    public static let curatedNames: [(name: String, use: String)] = [
        ("figure.walk", "steps"), ("flame.fill", "active energy"), ("point.topleft.down.to.point.bottomright.curvepath.fill", "distance"),
        ("figure.stand", "stand hours"), ("figure.run", "exercise"), ("bed.double.fill", "sleep"), ("heart.fill", "resting heart rate"),
        ("waveform.path.ecg", "heart rate"), ("heart.circle.fill", "walking heart rate"), ("dumbbell.fill", "workouts"),
        ("brain.head.profile", "mindful minutes"), ("drop.fill", "water"), ("stairs", "flights climbed"),
        ("battery.100percent", "battery, by level"), ("battery.100percent.bolt", "charging"), ("battery.25percent", "low power"),
        ("keyboard.fill", "keyboard battery"), ("magicmouse.fill", "mouse battery"), ("cpu.fill", "cpu"), ("memorychip.fill", "memory"),
        ("gauge.with.dots.needle.33percent", "memory pressure, by level"), ("internaldrive.fill", "disk"), ("thermometer.medium", "thermal state, temperature"),
        ("wifi", "online over wi-fi"), ("wifi.slash", "offline"), ("cable.connector", "wired"), ("personalhotspot", "hotspot"),
        ("lock.shield.fill", "vpn on"), ("lock.open.fill", "vpn off"), ("timer", "focus timer"), ("pause.circle.fill", "focus paused"),
        ("cup.and.saucer.fill", "break"), ("clock.fill", "clock"), ("sun.max.fill", "clear"), ("moon.stars.fill", "clear night"),
        ("cloud.sun.fill", "partly cloudy"), ("cloud.fill", "cloudy"), ("cloud.fog.fill", "fog"), ("cloud.drizzle.fill", "drizzle"),
        ("cloud.rain.fill", "rain"), ("cloud.snow.fill", "snow"), ("cloud.bolt.rain.fill", "storm"), ("calendar", "next event"),
        ("figure.seated.side.right", "sitting"), ("iphone.gen3", "phone message"), ("terminal.fill", "agent working"),
        ("hand.raised.fill", "agent needs you"), ("xmark.octagon.fill", "agent blocked"), ("checkmark.circle.fill", "done, goal reached"),
        ("exclamationmark.triangle.fill", "warning"), ("arrow.down.circle.fill", "behind"),
    ]

    public static let more: [String] = [
        "star.fill", "star", "heart", "bolt.fill", "bolt", "flame", "drop", "leaf.fill", "leaf", "sparkles", "sparkle", "wand.and.stars",
        "bell.fill", "bell", "bell.badge.fill", "bell.slash.fill", "envelope.fill", "envelope", "envelope.badge.fill", "tray.fill", "tray.full.fill",
        "paperplane.fill", "message.fill", "bubble.left.fill", "bubble.left.and.bubble.right.fill", "phone.fill", "video.fill", "mic.fill", "mic.slash.fill",
        "speaker.wave.2.fill", "speaker.slash.fill", "music.note", "headphones", "airpodspro", "play.fill", "pause.fill", "stop.fill", "forward.fill",
        "backward.fill", "record.circle", "checkmark", "checkmark.circle", "checkmark.seal.fill", "xmark", "xmark.circle.fill", "exclamationmark.circle.fill",
        "questionmark.circle.fill", "info.circle.fill", "plus", "plus.circle.fill", "minus.circle.fill", "arrow.up", "arrow.down", "arrow.up.circle.fill",
        "arrow.up.right", "arrow.down.right", "arrow.triangle.2.circlepath", "arrow.clockwise", "arrow.down.to.line", "arrow.up.to.line",
        "chart.bar.fill", "chart.line.uptrend.xyaxis", "chart.pie.fill", "waveform", "gauge.medium", "speedometer", "target", "scope",
        "flag.fill", "flag.checkered", "trophy.fill", "medal.fill", "crown.fill", "gift.fill", "tag.fill", "bookmark.fill", "pin.fill", "mappin",
        "location.fill", "map.fill", "globe", "network", "antenna.radiowaves.left.and.right", "dot.radiowaves.left.and.right", "server.rack",
        "externaldrive.fill", "opticaldiscdrive.fill", "desktopcomputer", "laptopcomputer", "display", "iphone", "ipad", "applewatch", "keyboard",
        "computermouse.fill", "printer.fill", "gamecontroller.fill", "tv.fill", "terminal", "chevron.left.forwardslash.chevron.right", "curlybraces",
        "hammer.fill", "wrench.and.screwdriver.fill", "gearshape.fill", "gearshape.2.fill", "cube.fill", "shippingbox.fill", "ladybug.fill", "ant.fill",
        "doc.fill", "doc.text.fill", "folder.fill", "archivebox.fill", "trash.fill", "square.and.arrow.up", "square.and.arrow.down", "link",
        "lock.fill", "lock.open", "key.fill", "shield.fill", "shield.lefthalf.filled", "eye.fill", "eye.slash.fill", "person.fill", "person.2.fill",
        "person.crop.circle.fill", "figure.walk.motion", "figure.hiking", "figure.outdoor.cycle", "figure.pool.swim", "figure.yoga", "figure.mind.and.body",
        "figure.cooldown", "bicycle", "car.fill", "bus.fill", "tram.fill", "airplane", "ferry.fill", "fuelpump.fill", "house.fill", "building.2.fill",
        "bed.double", "sofa.fill", "chair.fill", "lightbulb.fill", "lamp.desk.fill", "fan.fill", "thermometer.low", "thermometer.high", "humidity.fill",
        "wind", "tornado", "snowflake", "sun.max", "sunrise.fill", "sunset.fill", "moon.fill", "moon.zzz.fill", "cloud", "cloud.rain", "cloud.bolt.fill",
        "umbrella.fill", "cup.and.saucer", "mug.fill", "wineglass.fill", "fork.knife", "carrot.fill", "pills.fill", "cross.case.fill", "stethoscope",
        "lungs.fill", "bandage.fill", "scalemass.fill", "calendar.badge.clock", "clock", "alarm.fill", "stopwatch.fill", "hourglass", "timer.circle.fill",
        "creditcard.fill", "banknote.fill", "dollarsign.circle.fill", "bitcoinsign.circle.fill", "cart.fill", "bag.fill", "book.fill", "graduationcap.fill",
        "newspaper.fill", "photo.fill", "camera.fill", "paintbrush.fill", "pencil", "scissors", "command", "power", "battery.50percent", "battery.0percent",
        "bolt.horizontal.fill", "powerplug.fill", "wifi.exclamationmark", "icloud.fill", "icloud.slash.fill", "arrow.triangle.branch", "circle.fill",
        "circle", "square.fill", "triangle.fill", "diamond.fill", "hexagon.fill", "seal.fill", "capsule.fill", "smallcircle.filled.circle", "face.smiling",
        "hand.thumbsup.fill", "hand.thumbsdown.fill", "hands.clap.fill", "pawprint.fill", "tortoise.fill", "hare.fill", "bird.fill", "fish.fill",
    ]

    public static func search(_ query: String) -> [(name: String, use: String)] {
        let q = query.lowercased().trimmingCharacters(in: .whitespaces)
        let all = curatedNames + more.map { (name: $0, use: "") }
        if q.isEmpty { return all }
        return all.filter { $0.name.contains(q) || $0.use.contains(q) }
    }

    public static func text(_ query: String?) -> String {
        let hits = search(query ?? "")
        var lines = hits.map { $0.use.isEmpty ? "  \($0.name)" : "  \($0.name.padding(toLength: 44, withPad: " ", startingAt: 0)) \($0.use)" }
        if hits.isEmpty { lines.append("  no curated name matches \"\(query ?? "")\"") }
        lines.append("")
        lines.append("Any SF Symbol name works as a pill icon, for example --icon bolt.fill or \"icon\":\"sf:bolt.fill\".")
        lines.append("Emoji and short text are drawn as they are. Symbols are drawn by macOS; none are stored in this project.")
        return lines.joined(separator: "\n")
    }
}

public extension Pill {
    func display(as form: PillForm, icons set: IconSet) -> PillDisplay {
        let icon = Icons.resolve(self, set: set)
        let end = Icons.mark(mark, set: set)
        var glyph: String?
        var leading: IconSpec?
        switch icon {
        case let .text(t): glyph = t
        case .symbol: leading = icon
        case nil: break
        }
        var tail: String?
        var trailing: IconSpec?
        switch end {
        case let .text(t): tail = t
        case .symbol: trailing = end
        case nil: break
        }
        let inline = body.contains(Pill.iconSlot)
        let clean = body.replacingOccurrences(of: Pill.iconSlot, with: glyph ?? "")
        if inline, glyph != nil { glyph = nil }
        switch form {
        case .full:
            return PillDisplay(leading: leading, text: Pill.compose(icon: glyph, body: clean, mark: tail), trailing: trailing)
        case .compact:
            let short = PillText.compact(clean, keepWord: icon == nil)
            return PillDisplay(leading: leading, text: Pill.compose(icon: glyph, body: short, mark: tail), trailing: trailing)
        case .icon:
            return PillDisplay(leading: leading, text: glyph ?? "", trailing: nil)
        }
    }
}
