import Foundation

extension Kind: Codable {}
extension Zone: Codable {}
extension Effect: Codable {}

public enum RuleAction: String, Codable, CaseIterable, Sendable {
    case show, mute, restyle, escalate, quiet
}

public struct Rule: Codable, Equatable, Identifiable, Sendable {
    public var id: String
    public var name: String
    public var enabled: Bool
    public var source: String
    public var kind: Kind?
    public var contains: String?
    public var regex: String?
    public var action: RuleAction
    public var setKind: Kind?
    public var setZone: Zone?
    public var setTtl: Double?
    public var effect: Effect?
    public var seconds: Double?

    public static let defaultSeconds: Double = 10

    public init(id: String = UUID().uuidString, name: String = "", enabled: Bool = true, source: String = "*", kind: Kind? = nil,
                contains: String? = nil, regex: String? = nil, action: RuleAction = .show, setKind: Kind? = nil, setZone: Zone? = nil,
                setTtl: Double? = nil, effect: Effect? = nil, seconds: Double? = nil) {
        self.id = id
        self.name = name
        self.enabled = enabled
        self.source = source
        self.kind = kind
        self.contains = contains
        self.regex = regex
        self.action = action
        self.setKind = setKind
        self.setZone = setZone
        self.setTtl = setTtl
        self.effect = effect
        self.seconds = seconds
    }

    enum CodingKeys: String, CodingKey {
        case id, name, enabled, source, kind, contains, regex, action, setKind, setZone, setTtl, effect, seconds
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(String.self, forKey: .id) ?? UUID().uuidString
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? ""
        enabled = try c.decodeIfPresent(Bool.self, forKey: .enabled) ?? true
        source = try c.decodeIfPresent(String.self, forKey: .source) ?? "*"
        kind = try c.decodeIfPresent(Kind.self, forKey: .kind)
        contains = try c.decodeIfPresent(String.self, forKey: .contains)
        regex = try c.decodeIfPresent(String.self, forKey: .regex)
        action = try c.decodeIfPresent(RuleAction.self, forKey: .action) ?? .show
        setKind = try c.decodeIfPresent(Kind.self, forKey: .setKind)
        setZone = try c.decodeIfPresent(Zone.self, forKey: .setZone)
        setTtl = try c.decodeIfPresent(Double.self, forKey: .setTtl)
        effect = try c.decodeIfPresent(Effect.self, forKey: .effect)
        seconds = try c.decodeIfPresent(Double.self, forKey: .seconds)
    }

    public var restyles: Bool { action == .restyle || action == .escalate }

    public var summary: String {
        var when: [String] = [source == "*" ? "any source" : source]
        if let kind { when.append(kind.rawValue) }
        if let contains, !contains.isEmpty { when.append("contains \"\(contains)\"") }
        if let regex, !regex.isEmpty { when.append("matches /\(regex)/") }
        var then = action.rawValue
        if restyles {
            let parts = [setKind.map { "kind \($0.rawValue)" }, setZone.map { "zone \($0.rawValue)" }, setTtl.map { "ttl \(Int($0))" }].compactMap { $0 }
            if !parts.isEmpty { then += " " + parts.joined(separator: ", ") }
        }
        if action == .escalate { then += " + \((effect ?? .needs).rawValue) strip \(Int(seconds ?? Rule.defaultSeconds)) s" }
        return when.joined(separator: ", ") + " -> " + then
    }
}

public struct SourcePrefs: Codable, Equatable, Sendable {
    public var enabled: Bool
    public var zone: Zone?

    public init(enabled: Bool = true, zone: Zone? = nil) {
        self.enabled = enabled
        self.zone = zone
    }

    enum CodingKeys: String, CodingKey { case enabled, zone }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        enabled = try c.decodeIfPresent(Bool.self, forKey: .enabled) ?? true
        zone = try c.decodeIfPresent(Zone.self, forKey: .zone)
    }

    public var isDefault: Bool { enabled && zone == nil }
}

public struct QuietHours: Codable, Equatable, Sendable {
    public var enabled: Bool
    public var start: String
    public var end: String

    public init(enabled: Bool = false, start: String = "22:00", end: String = "07:00") {
        self.enabled = enabled
        self.start = start
        self.end = end
    }

    enum CodingKeys: String, CodingKey { case enabled, start, end }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        enabled = try c.decodeIfPresent(Bool.self, forKey: .enabled) ?? false
        start = try c.decodeIfPresent(String.self, forKey: .start) ?? "22:00"
        end = try c.decodeIfPresent(String.self, forKey: .end) ?? "07:00"
    }

    public static func minutes(_ text: String) -> Int? {
        let p = text.split(separator: ":", omittingEmptySubsequences: false)
        guard p.count == 2, p[0].count <= 2, p[1].count == 2, let h = Int(p[0]), let m = Int(p[1]), (0..<24).contains(h), (0..<60).contains(m) else { return nil }
        return h * 60 + m
    }

    public static func text(_ minutes: Int) -> String {
        String(format: "%02d:%02d", (minutes / 60) % 24, minutes % 60)
    }

    public func active(at date: Date, calendar: Calendar = .current) -> Bool {
        guard enabled, let s = QuietHours.minutes(start), let e = QuietHours.minutes(end), s != e else { return false }
        let c = calendar.dateComponents([.hour, .minute], from: date)
        let m = (c.hour ?? 0) * 60 + (c.minute ?? 0)
        return s < e ? (m >= s && m < e) : (m >= s || m < e)
    }
}

public struct RulesError: Error, Equatable, CustomStringConvertible {
    public let problems: [String]
    public var description: String { problems.joined(separator: "\n") }
}

public struct RuleSet: Codable, Equatable, Sendable {
    public var version: Int
    public var sources: [String: SourcePrefs]
    public var rules: [Rule]
    public var quietHours: QuietHours

    public init(sources: [String: SourcePrefs] = [:], rules: [Rule] = [], quietHours: QuietHours = QuietHours()) {
        version = 1
        self.sources = sources
        self.rules = rules
        self.quietHours = quietHours
    }

    enum CodingKeys: String, CodingKey { case version, sources, rules, quietHours }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        version = try c.decodeIfPresent(Int.self, forKey: .version) ?? 1
        sources = try c.decodeIfPresent([String: SourcePrefs].self, forKey: .sources) ?? [:]
        rules = try c.decodeIfPresent([Rule].self, forKey: .rules) ?? []
        quietHours = try c.decodeIfPresent(QuietHours.self, forKey: .quietHours) ?? QuietHours()
    }

    public var problems: [String] {
        var out: [String] = []
        if version != 1 { out.append("version: \(version) is not supported, expected 1") }
        for (i, r) in rules.enumerated() {
            let at = "rules[\(i)]"
            if r.source.isEmpty { out.append("\(at).source: is empty, use \"*\" for any source") }
            if let x = r.regex, !x.isEmpty, (try? NSRegularExpression(pattern: x)) == nil { out.append("\(at).regex: \"\(x)\" is not a valid regular expression") }
            if let t = r.setTtl, t < 0 { out.append("\(at).setTtl: must be 0 or more seconds") }
            if let s = r.seconds, s <= 0 { out.append("\(at).seconds: must be more than 0") }
            if r.action == .escalate, r.effect == .idle { out.append("\(at).effect: idle cannot be used to escalate") }
        }
        if Set(rules.map(\.id)).count != rules.count { out.append("rules: two rules share the same id") }
        if QuietHours.minutes(quietHours.start) == nil { out.append("quietHours.start: \"\(quietHours.start)\" is not a time like 22:00") }
        if QuietHours.minutes(quietHours.end) == nil { out.append("quietHours.end: \"\(quietHours.end)\" is not a time like 07:00") }
        return out
    }

    public static func parse(_ data: Data) throws -> RuleSet {
        let set: RuleSet
        do {
            set = try JSONDecoder().decode(RuleSet.self, from: data)
        } catch let e as DecodingError {
            throw RulesError(problems: [describe(e)])
        } catch {
            throw RulesError(problems: ["the file is not valid JSON"])
        }
        let p = set.problems
        if !p.isEmpty { throw RulesError(problems: p) }
        return set
    }

    static func describe(_ e: DecodingError) -> String {
        func path(_ c: DecodingError.Context) -> String {
            var s = ""
            for k in c.codingPath {
                if let i = k.intValue { s += "[\(i)]" } else { s += (s.isEmpty ? "" : ".") + k.stringValue }
            }
            return s.isEmpty ? "file" : s
        }
        switch e {
        case let .dataCorrupted(c):
            if c.codingPath.isEmpty { return "the file is not valid JSON" }
            let allowed: String
            switch c.codingPath.last?.stringValue {
            case "action": allowed = RuleAction.allCases.map(\.rawValue).joined(separator: ", ")
            case "kind", "setKind": allowed = Kind.allCases.map(\.rawValue).joined(separator: ", ")
            case "zone", "setZone": allowed = Zone.allCases.map(\.rawValue).joined(separator: ", ")
            case "effect": allowed = Effect.allCases.map(\.rawValue).joined(separator: ", ")
            default: allowed = ""
            }
            return allowed.isEmpty ? "\(path(c)): has a value that is not allowed" : "\(path(c)): expected one of: \(allowed)"
        case let .typeMismatch(_, c):
            return "\(path(c)): has the wrong type"
        case let .valueNotFound(_, c):
            return "\(path(c)): is missing a value"
        case let .keyNotFound(k, c):
            return "\(path(c)): is missing \(k.stringValue)"
        @unknown default:
            return "the file cannot be read"
        }
    }

    public func json() -> Data {
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return ((try? enc.encode(self)) ?? Data("{}".utf8)) + Data("\n".utf8)
    }
}

public struct Engine {
    public static let escalated = "/escalated"
    public static let reserved = "glowline"

    public let set: RuleSet
    private let regexes: [String: NSRegularExpression]

    public init(_ set: RuleSet = RuleSet()) {
        self.set = set
        var r: [String: NSRegularExpression] = [:]
        for rule in set.rules {
            if let x = rule.regex, !x.isEmpty, let re = try? NSRegularExpression(pattern: x, options: [.caseInsensitive]) { r[rule.id] = re }
        }
        regexes = r
    }

    static func base(_ source: String) -> String {
        source.hasSuffix(escalated) ? String(source.dropLast(escalated.count)) : source
    }

    static func exempt(_ source: String) -> Bool {
        source == reserved || source.hasPrefix(reserved + ".")
    }

    public func enabled(_ source: String) -> Bool {
        let b = Engine.base(source)
        return Engine.exempt(b) || (set.sources[b]?.enabled ?? true)
    }

    public func match(source: String, kind: String, text: String?) -> Rule? {
        if Engine.exempt(source) { return nil }
        for r in set.rules where r.enabled {
            if r.source != "*" && r.source != source { continue }
            if let k = r.kind, k.rawValue != kind { continue }
            if let c = r.contains, !c.isEmpty {
                guard let text, text.range(of: c, options: [.caseInsensitive]) != nil else { continue }
            }
            if let x = r.regex, !x.isEmpty {
                guard let text, let re = regexes[r.id], re.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) != nil else { continue }
            }
            return r
        }
        return nil
    }

    public func route(_ command: Command) -> [Command] {
        switch command {
        case let .pill(source, id, kind, text, zone, ttl, open):
            guard let r = match(source: source, kind: kind.rawValue, text: text), r.restyles else { return [command] }
            let life = r.setTtl.map { $0 == 0 ? nil : $0 } ?? ttl
            var out: [Command] = [.pill(source: source, id: id, kind: kind, text: text, zone: zone, ttl: life, open: open)]
            if r.action == .escalate, enabled(source) {
                out.append(.strip(source: source + Engine.escalated, effect: r.effect ?? .needs, ttl: r.seconds ?? Rule.defaultSeconds))
            }
            return out
        case let .clear(source):
            return [command, .clear(source: source + Engine.escalated)]
        default:
            return [command]
        }
    }

    public func present(_ pills: [Pill]) -> [Pill] {
        pills.compactMap { p in
            guard enabled(p.source) else { return nil }
            let r = match(source: p.source, kind: p.kind.rawValue, text: p.text)
            if r?.action == .mute { return nil }
            let styled = r?.restyles == true ? r : nil
            let zone = styled?.setZone ?? (Engine.exempt(p.source) ? nil : set.sources[p.source]?.zone) ?? p.zone
            return Pill(source: p.source, id: p.id, kind: styled?.setKind ?? p.kind, text: p.text, zone: zone, open: p.open, expires: p.expires)
        }
    }

    public func effect(_ strips: [(source: String, effect: Effect)], now: Date, calendar: Calendar = .current) -> Effect {
        let quiet = set.quietHours.active(at: now, calendar: calendar)
        var best = Effect.idle
        for s in strips {
            guard enabled(s.source) else { continue }
            if quiet && s.effect != .critical { continue }
            if !s.source.hasSuffix(Engine.escalated) {
                let r = match(source: s.source, kind: s.effect.rawValue, text: nil)
                if r?.action == .mute || r?.action == .quiet { continue }
            }
            if s.effect.priority > best.priority { best = s.effect }
        }
        return best
    }

    public func describe(_ rule: Rule, sample: Command) -> String {
        guard case let .pill(source, _, kind, text, zone, _, _) = sample else { return "" }
        guard let r = match(source: source, kind: kind.rawValue, text: text), r.id == rule.id else { return "The sample does not match this rule" }
        switch r.action {
        case .mute: return "Muted: nothing is shown"
        case .show: return "Shown as sent"
        case .quiet: return "Pill shown, strip effects from this source are dropped"
        case .restyle, .escalate:
            var s = "Shown as \((r.setKind ?? kind).rawValue) in the \((r.setZone ?? zone).rawValue) zone"
            if let t = r.setTtl { s += t == 0 ? ", until removed" : ", for \(Int(t)) s" }
            if r.action == .escalate { s += ", plus the \((r.effect ?? .needs).rawValue) strip for \(Int(r.seconds ?? Rule.defaultSeconds)) s" }
            return s
        }
    }
}

public struct SourceLog {
    public struct Entry: Equatable {
        public var last: String
        public var at: Date?
        public var count: Int
    }

    public private(set) var entries: [String: Entry] = [:]

    public init(names: [String] = []) {
        for n in names { entries[n] = Entry(last: "", at: nil, count: 0) }
    }

    public mutating func note(_ command: Command, now: Date) {
        let source: String
        var last: String?
        switch command {
        case let .pill(s, _, _, text, _, _, _):
            source = s
            last = text
        case let .strip(s, effect, _):
            source = s
            last = "strip: " + effect.rawValue
        case let .unpill(s, _), let .clear(s):
            source = s
        case .status:
            return
        }
        if Engine.exempt(source) || source.hasSuffix(Engine.escalated) { return }
        var e = entries[source] ?? Entry(last: "", at: nil, count: 0)
        if let last {
            e.last = last
            e.at = now
            e.count += 1
        }
        entries[source] = e
    }

    public var names: [String] { entries.keys.sorted() }
}
