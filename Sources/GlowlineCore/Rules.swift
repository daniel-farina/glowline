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
    public var owner: String?
    public var source: String
    public var kind: Kind?
    public var contains: String?
    public var regex: String?
    public var metric: String?
    public var state: String?
    public var below: Double?
    public var above: Double?
    public var atLeast: Double?
    public var atMost: Double?
    public var goalPercent: Double?
    public var pace: Pace?
    public var after: String?
    public var before: String?
    public var action: RuleAction
    public var setKind: Kind?
    public var setZone: Zone?
    public var setTtl: Double?
    public var setIcon: String?
    public var setMark: String?
    public var template: String?
    public var effect: Effect?
    public var seconds: Double?
    public var goesOn: Bool

    public static let defaultSeconds: Double = 10

    public init(id: String = UUID().uuidString, name: String = "", enabled: Bool = true, owner: String? = nil, source: String = "*", kind: Kind? = nil,
                contains: String? = nil, regex: String? = nil, metric: String? = nil, state: String? = nil, below: Double? = nil, above: Double? = nil,
                atLeast: Double? = nil, atMost: Double? = nil, goalPercent: Double? = nil, pace: Pace? = nil, after: String? = nil,
                before: String? = nil, action: RuleAction = .show, setKind: Kind? = nil, setZone: Zone? = nil, setTtl: Double? = nil,
                setIcon: String? = nil, setMark: String? = nil, template: String? = nil, effect: Effect? = nil, seconds: Double? = nil,
                goesOn: Bool = false) {
        self.id = id
        self.name = name
        self.enabled = enabled
        self.owner = owner
        self.source = source
        self.kind = kind
        self.contains = contains
        self.regex = regex
        self.metric = metric
        self.state = state
        self.below = below
        self.above = above
        self.atLeast = atLeast
        self.atMost = atMost
        self.goalPercent = goalPercent
        self.pace = pace
        self.after = after
        self.before = before
        self.action = action
        self.setKind = setKind
        self.setZone = setZone
        self.setTtl = setTtl
        self.setIcon = setIcon
        self.setMark = setMark
        self.template = template
        self.effect = effect
        self.seconds = seconds
        self.goesOn = goesOn
    }

    enum CodingKeys: String, CodingKey {
        case id, name, enabled, owner, source, kind, contains, regex, metric, state, below, above, atLeast, atMost, goalPercent, pace, after, before
        case action, setKind, setZone, setTtl, setIcon, setMark, template, effect, seconds
        case goesOn = "continue"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(String.self, forKey: .id) ?? UUID().uuidString
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? ""
        enabled = try c.decodeIfPresent(Bool.self, forKey: .enabled) ?? true
        owner = try c.decodeIfPresent(String.self, forKey: .owner)
        source = try c.decodeIfPresent(String.self, forKey: .source) ?? "*"
        kind = try c.decodeIfPresent(Kind.self, forKey: .kind)
        contains = try c.decodeIfPresent(String.self, forKey: .contains)
        regex = try c.decodeIfPresent(String.self, forKey: .regex)
        metric = try c.decodeIfPresent(String.self, forKey: .metric)
        state = try c.decodeIfPresent(String.self, forKey: .state)
        below = try c.decodeIfPresent(Double.self, forKey: .below)
        above = try c.decodeIfPresent(Double.self, forKey: .above)
        atLeast = try c.decodeIfPresent(Double.self, forKey: .atLeast)
        atMost = try c.decodeIfPresent(Double.self, forKey: .atMost)
        goalPercent = try c.decodeIfPresent(Double.self, forKey: .goalPercent)
        pace = try c.decodeIfPresent(Pace.self, forKey: .pace)
        after = try c.decodeIfPresent(String.self, forKey: .after)
        before = try c.decodeIfPresent(String.self, forKey: .before)
        action = try c.decodeIfPresent(RuleAction.self, forKey: .action) ?? .show
        setKind = try c.decodeIfPresent(Kind.self, forKey: .setKind)
        setZone = try c.decodeIfPresent(Zone.self, forKey: .setZone)
        setTtl = try c.decodeIfPresent(Double.self, forKey: .setTtl)
        setIcon = try c.decodeIfPresent(String.self, forKey: .setIcon)
        setMark = try c.decodeIfPresent(String.self, forKey: .setMark)
        template = try c.decodeIfPresent(String.self, forKey: .template)
        effect = try c.decodeIfPresent(Effect.self, forKey: .effect)
        seconds = try c.decodeIfPresent(Double.self, forKey: .seconds)
        goesOn = try c.decodeIfPresent(Bool.self, forKey: .goesOn) ?? false
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(name, forKey: .name)
        try c.encode(enabled, forKey: .enabled)
        try c.encodeIfPresent(owner, forKey: .owner)
        try c.encode(source, forKey: .source)
        try c.encodeIfPresent(kind, forKey: .kind)
        try c.encodeIfPresent(contains, forKey: .contains)
        try c.encodeIfPresent(regex, forKey: .regex)
        try c.encodeIfPresent(metric, forKey: .metric)
        try c.encodeIfPresent(state, forKey: .state)
        try c.encodeIfPresent(below, forKey: .below)
        try c.encodeIfPresent(above, forKey: .above)
        try c.encodeIfPresent(atLeast, forKey: .atLeast)
        try c.encodeIfPresent(atMost, forKey: .atMost)
        try c.encodeIfPresent(goalPercent, forKey: .goalPercent)
        try c.encodeIfPresent(pace, forKey: .pace)
        try c.encodeIfPresent(after, forKey: .after)
        try c.encodeIfPresent(before, forKey: .before)
        try c.encode(action, forKey: .action)
        try c.encodeIfPresent(setKind, forKey: .setKind)
        try c.encodeIfPresent(setZone, forKey: .setZone)
        try c.encodeIfPresent(setTtl, forKey: .setTtl)
        try c.encodeIfPresent(setIcon, forKey: .setIcon)
        try c.encodeIfPresent(setMark, forKey: .setMark)
        try c.encodeIfPresent(template, forKey: .template)
        try c.encodeIfPresent(effect, forKey: .effect)
        try c.encodeIfPresent(seconds, forKey: .seconds)
        if goesOn { try c.encode(true, forKey: .goesOn) }
    }

    public var restyles: Bool { action == .restyle || action == .escalate }

    public var measures: Bool {
        (metric.map { !$0.isEmpty } ?? false) || (state.map { !$0.isEmpty } ?? false) || below != nil || above != nil || atLeast != nil || atMost != nil || goalPercent != nil || pace != nil
    }

    public var reads: Bool {
        measures || (contains.map { !$0.isEmpty } ?? false) || (regex.map { !$0.isEmpty } ?? false)
    }

    public var summary: String {
        func n(_ v: Double) -> String { v == v.rounded() ? String(Int(v)) : String(v) }
        var when: [String] = [source == "*" ? "any source" : source]
        if let kind { when.append(kind.rawValue) }
        if let contains, !contains.isEmpty { when.append("contains \"\(contains)\"") }
        if let regex, !regex.isEmpty { when.append("matches /\(regex)/") }
        if let metric, !metric.isEmpty { when.append(metric) }
        if let state, !state.isEmpty { when.append("is \(state)") }
        if let below { when.append("below \(n(below))") }
        if let above { when.append("above \(n(above))") }
        if let atLeast { when.append("at least \(n(atLeast))") }
        if let atMost { when.append("at most \(n(atMost))") }
        if let goalPercent { when.append("\(n(goalPercent))% of goal reached") }
        if let pace { when.append("\(pace.rawValue) for the time of day") }
        if let after, !after.isEmpty { when.append("after \(after)") }
        if let before, !before.isEmpty { when.append("before \(before)") }
        var then = action.rawValue
        if restyles {
            let parts = [setKind.map { "kind \($0.rawValue)" }, setZone.map { "zone \($0.rawValue)" }, setTtl.map { "ttl \(Int($0))" },
                         setIcon.map { "icon \($0)" }, setMark.map { "mark \($0)" }, template.map { "text \"\($0)\"" }].compactMap { $0 }
            if !parts.isEmpty { then += " " + parts.joined(separator: ", ") }
        }
        if action == .escalate { then += " + \((effect ?? .needs).rawValue) strip \(Int(seconds ?? Rule.defaultSeconds)) s" }
        if goesOn { then += ", then keep checking" }
        return when.joined(separator: ", ") + " -> " + then
    }
}

public enum Pace: String, Codable, CaseIterable, Sendable {
    case behind, ahead

    public static let dayStart = 8 * 60
    public static let dayEnd = 22 * 60
    public static let slack = 0.75

    public static func expected(goal: Double, minute: Int) -> Double {
        let f = Double(min(max(minute, dayStart), dayEnd) - dayStart) / Double(dayEnd - dayStart)
        return goal * f
    }
}

public struct PillPrefs: Codable, Equatable, Sendable {
    public var source: String
    public var id: String
    public var enabled: Bool
    public var zone: Zone?
    public var form: PillForm?
    public var mutedUntil: Double?
    public var icon: String?

    public init(source: String, id: String, enabled: Bool = true, zone: Zone? = nil, form: PillForm? = nil, mutedUntil: Double? = nil, icon: String? = nil) {
        self.source = source
        self.id = id
        self.enabled = enabled
        self.zone = zone
        self.form = form
        self.mutedUntil = mutedUntil
        self.icon = icon
    }

    enum CodingKeys: String, CodingKey { case source, id, enabled, zone, form, mutedUntil, icon }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        source = try c.decode(String.self, forKey: .source)
        id = try c.decode(String.self, forKey: .id)
        enabled = try c.decodeIfPresent(Bool.self, forKey: .enabled) ?? true
        zone = try c.decodeIfPresent(Zone.self, forKey: .zone)
        form = try c.decodeIfPresent(PillForm.self, forKey: .form)
        mutedUntil = try c.decodeIfPresent(Double.self, forKey: .mutedUntil)
        icon = try c.decodeIfPresent(String.self, forKey: .icon)
    }

    public var key: String { Pill.key(source, id) }

    public func muted(at now: Date) -> Bool {
        mutedUntil.map { $0 > now.timeIntervalSince1970 } ?? false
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
    public var pills: [PillPrefs]
    public var goals: [String: Double]
    public var seeded: [String]

    public init(sources: [String: SourcePrefs] = [:], rules: [Rule] = [], quietHours: QuietHours = QuietHours(), pills: [PillPrefs] = [],
                goals: [String: Double] = [:], seeded: [String] = []) {
        version = 1
        self.sources = sources
        self.rules = rules
        self.quietHours = quietHours
        self.pills = pills
        self.goals = goals
        self.seeded = seeded
    }

    enum CodingKeys: String, CodingKey { case version, sources, rules, quietHours, pills, goals, seeded }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        version = try c.decodeIfPresent(Int.self, forKey: .version) ?? 1
        sources = try c.decodeIfPresent([String: SourcePrefs].self, forKey: .sources) ?? [:]
        rules = try c.decodeIfPresent([Rule].self, forKey: .rules) ?? []
        quietHours = try c.decodeIfPresent(QuietHours.self, forKey: .quietHours) ?? QuietHours()
        pills = try c.decodeIfPresent([PillPrefs].self, forKey: .pills) ?? []
        goals = try c.decodeIfPresent([String: Double].self, forKey: .goals) ?? [:]
        seeded = try c.decodeIfPresent([String].self, forKey: .seeded) ?? []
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
            if let t = r.after, !t.isEmpty, QuietHours.minutes(t) == nil { out.append("\(at).after: \"\(t)\" is not a time like 15:00") }
            if let t = r.before, !t.isEmpty, QuietHours.minutes(t) == nil { out.append("\(at).before: \"\(t)\" is not a time like 15:00") }
            if let p = r.goalPercent, p < 0 { out.append("\(at).goalPercent: must be 0 or more") }
        }
        for (i, p) in pills.enumerated() where p.source.isEmpty || p.id.isEmpty { out.append("pills[\(i)]: needs a source and an id") }
        if Set(pills.map(\.key)).count != pills.count { out.append("pills: the same pill is listed twice") }
        for (k, v) in goals where v <= 0 { out.append("goals.\(k): must be more than 0") }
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
            case "pace": allowed = Pace.allCases.map(\.rawValue).joined(separator: ", ")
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

extension RuleSet {
    public static let exampleGoals: [String: Double] = ["steps": 8000, "stand": 12]

    public static let examples: [Rule] = [
        Rule(id: "example.failed", name: "Example: anything that failed turns red", contains: "failed", action: .restyle, setKind: .blocked),
        Rule(id: "example.steps-goal", name: "Example: step goal reached", metric: "steps", goalPercent: 100, action: .restyle, setKind: .done, setMark: "checkmark.circle.fill"),
        Rule(id: "example.steps-low", name: "Example: few steps by mid afternoon", metric: "steps", below: 3000, after: "15:00", action: .restyle,
             setKind: .needs, setMark: "arrow.down.circle.fill"),
        Rule(id: "example.stand-behind", name: "Example: stand hours behind for the time of day", metric: "stand", pace: .behind, action: .restyle,
             setMark: "exclamationmark.triangle.fill"),
        Rule(id: "example.sitting-long", name: "Example: sitting for 90 minutes", source: "sitting", metric: "sitting", atLeast: 90, action: .escalate,
             setKind: .blocked, effect: .needs, seconds: 10),
        Rule(id: "example.water-goal", name: "Example: water goal reached", metric: "water", goalPercent: 100, action: .restyle, setKind: .done, setMark: "checkmark.circle.fill"),
        Rule(id: "example.water-low", name: "Example: under half the water goal by mid afternoon", metric: "water", below: 1000, after: "15:00",
             action: .restyle, setKind: .needs, setMark: "exclamationmark.triangle.fill"),
    ]

    public static let templates: [Rule] = [
        Rule(id: "template.vpn-disconnected", name: "VPN disconnected alert", source: "network", metric: "vpn", state: "OFF",
             action: .restyle, setKind: .needs, setMark: "exclamationmark.triangle.fill"),
        Rule(id: "template.network-offline", name: "Network offline alert", source: "network", metric: "online", state: "OFFLINE",
             action: .escalate, setKind: .blocked, effect: .blocked, seconds: 8),
        Rule(id: "template.high-cpu", name: "High CPU warning", source: "system", metric: "cpu", above: 85,
             action: .restyle, setKind: .needs),
        Rule(id: "template.low-battery", name: "Low battery alert", source: "battery", metric: "battery", below: 20,
             action: .escalate, setKind: .blocked, effect: .needs, seconds: 10),
        Rule(id: "template.thermal-throttling", name: "Thermal throttling warning", source: "system", metric: "thermal", state: "SERIOUS",
             action: .restyle, setKind: .blocked),
        Rule(id: "template.memory-pressure", name: "Memory pressure warning", source: "system", metric: "pressure", state: "WARNING",
             action: .restyle, setKind: .needs),
    ]

    public static let emojiMarks: [String: String] = [
        "example.steps-goal": "\u{2713}",
        "example.steps-low": "\u{2639}\u{FE0F}",
        "example.stand-behind": "\u{26A0}\u{FE0F}",
        "example.water-goal": "\u{2713}",
        "example.water-low": "\u{26A0}\u{FE0F}",
    ]

    public mutating func seed() -> Bool {
        var changed = false
        if !seeded.contains("symbols") {
            for ex in RuleSet.examples {
                guard let old = RuleSet.emojiMarks[ex.id], let i = rules.firstIndex(where: { $0.id == ex.id }) else { continue }
                var before = ex
                before.setMark = old
                if rules[i] == before { rules[i] = ex }
            }
            seeded.append("symbols")
            changed = true
        }
        for ex in RuleSet.examples where !seeded.contains(ex.id) {
            if !rules.contains(where: { $0.id == ex.id }) { rules.append(ex) }
            seeded.append(ex.id)
            changed = true
        }
        if !seeded.contains("goals") {
            for (k, v) in RuleSet.exampleGoals where goals[k] == nil { goals[k] = v }
            seeded.append("goals")
            changed = true
        }
        if !seeded.contains("goals.water") {
            if goals[WaterAmount.metric] == nil { goals[WaterAmount.metric] = WaterAmount.defaultGoal }
            seeded.append("goals.water")
            changed = true
        }
        return changed
    }

    public func pref(_ source: String, _ id: String) -> PillPrefs? {
        let key = Pill.key(source, id)
        return pills.first { $0.key == key }
    }

    public mutating func setPill(source: String, id: String, enabled: Bool) {
        if let i = pills.firstIndex(where: { $0.source == source && $0.id == id }) {
            pills[i].enabled = enabled
        } else {
            pills.append(PillPrefs(source: source, id: id, enabled: enabled))
        }
    }

    mutating func edit(_ source: String, _ id: String, _ change: (inout PillPrefs) -> Void) {
        if let i = pills.firstIndex(where: { $0.source == source && $0.id == id }) {
            change(&pills[i])
        } else {
            var p = PillPrefs(source: source, id: id)
            change(&p)
            pills.append(p)
        }
    }

    public mutating func setPill(source: String, id: String, form: PillForm?) {
        edit(source, id) { $0.form = form }
    }

    public mutating func setPill(source: String, id: String, icon: String?) {
        edit(source, id) { $0.icon = icon.flatMap { $0.isEmpty ? nil : $0 } }
    }

    public mutating func mutePill(source: String, id: String, until: Date?) {
        edit(source, id) { $0.mutedUntil = until?.timeIntervalSince1970 }
    }

    public mutating func showAll(now: Date = Date()) -> Int {
        var changed = 0
        for i in pills.indices where !pills[i].enabled || pills[i].mutedUntil != nil {
            pills[i].enabled = true
            pills[i].mutedUntil = nil
            changed += 1
        }
        for (name, p) in sources where !p.enabled {
            var q = p
            q.enabled = true
            sources[name] = q.isDefault ? nil : q
            changed += 1
        }
        return changed
    }

    public mutating func placePill(source: String, id: String, zone: Zone, index: Int, order: [(source: String, id: String)]) {
        let target = Pill.key(source, id)
        var row = order.filter { Pill.key($0.source, $0.id) != target }
        row.insert((source: source, id: id), at: min(max(index, 0), row.count))
        for r in row where pref(r.source, r.id) == nil { pills.append(PillPrefs(source: r.source, id: r.id)) }
        if let i = pills.firstIndex(where: { $0.key == target }) { pills[i].zone = zone }
        let keys = row.map { Pill.key($0.source, $0.id) }
        let slots = pills.indices.filter { keys.contains(pills[$0].key) }
        let sorted = slots.map { pills[$0] }.sorted { (keys.firstIndex(of: $0.key) ?? 0) < (keys.firstIndex(of: $1.key) ?? 0) }
        for (slot, entry) in zip(slots, sorted) { pills[slot] = entry }
    }

    public mutating func merge(_ incoming: [Rule], owner: String) -> Int {
        rules.removeAll { $0.owner == owner }
        var added = 0
        for var r in incoming {
            r.owner = owner
            if rules.contains(where: { $0.id == r.id }) { r.id = owner + "." + r.id }
            if rules.contains(where: { $0.id == r.id }) { continue }
            rules.append(r)
            added += 1
        }
        return added
    }

    public mutating func remove(owner: String) -> Int {
        let before = rules.count
        rules.removeAll { $0.owner == owner }
        return before - rules.count
    }
}

public struct Facts: Equatable {
    public var source: String
    public var kind: String
    public var text: String?
    public var metric: String?
    public var value: Double?
    public var goal: Double?
    public var state: String?

    public init(source: String, kind: String, text: String? = nil, metric: String? = nil, value: Double? = nil, goal: Double? = nil, state: String? = nil) {
        self.source = source
        self.kind = kind
        self.text = text
        self.metric = metric
        self.value = value
        self.goal = goal
        self.state = state
    }
}

public struct Engine {
    public static let escalated = "/escalated"
    public static let reserved = "glowline"

    public let set: RuleSet
    private let regexes: [String: NSRegularExpression]
    private let order: [String: Int]

    public init(_ set: RuleSet = RuleSet()) {
        self.set = set
        var r: [String: NSRegularExpression] = [:]
        for rule in set.rules {
            if let x = rule.regex, !x.isEmpty, let re = try? NSRegularExpression(pattern: x, options: [.caseInsensitive]) { r[rule.id] = re }
        }
        regexes = r
        var o: [String: Int] = [:]
        for (i, p) in set.pills.enumerated() { o[p.key] = i }
        order = o
    }

    static func base(_ source: String) -> String {
        source.hasSuffix(escalated) ? String(source.dropLast(escalated.count)) : source
    }

    public static func exempt(_ source: String) -> Bool {
        source == reserved || source.hasPrefix(reserved + ".")
    }

    public func enabled(_ source: String) -> Bool {
        let b = Engine.base(source)
        return Engine.exempt(b) || (set.sources[b]?.enabled ?? true)
    }

    public func shows(_ source: String, _ id: String) -> Bool {
        guard let i = order[Pill.key(source, id)] else { return true }
        return set.pills[i].enabled
    }

    public func wanted(source: String, ids: [String]) -> Bool {
        enabled(source) && (ids.isEmpty || ids.contains { shows(source, $0) })
    }

    public func goal(_ f: Facts) -> Double? {
        f.goal ?? f.metric.flatMap { set.goals[$0] }
    }

    func holds(_ r: Rule, _ f: Facts, minute: Int) -> Bool {
        if r.source != "*" && r.source != f.source { return false }
        if let k = r.kind, k.rawValue != f.kind { return false }
        if let c = r.contains, !c.isEmpty {
            guard let text = f.text, text.range(of: c, options: [.caseInsensitive]) != nil else { return false }
        }
        if let x = r.regex, !x.isEmpty {
            guard let text = f.text, let re = regexes[r.id], re.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) != nil else { return false }
        }
        if let m = r.metric, !m.isEmpty, m != f.metric { return false }
        if let st = r.state, !st.isEmpty {
            guard let cur = f.state, cur.caseInsensitiveCompare(st) == .orderedSame else { return false }
        }
        if r.below != nil || r.above != nil || r.atLeast != nil || r.atMost != nil || r.goalPercent != nil || r.pace != nil {
            guard let v = f.value else { return false }
            if let x = r.below, !(v < x) { return false }
            if let x = r.above, !(v > x) { return false }
            if let x = r.atLeast, !(v >= x) { return false }
            if let x = r.atMost, !(v <= x) { return false }
            if r.goalPercent != nil || r.pace != nil {
                guard let g = goal(f), g > 0 else { return false }
                if let x = r.goalPercent, !(v / g * 100 >= x) { return false }
                if let pace = r.pace {
                    let expected = Pace.expected(goal: g, minute: minute)
                    if pace == .behind && !(v < expected * Pace.slack) { return false }
                    if pace == .ahead && !(v >= expected) { return false }
                }
            }
        }
        if let t = r.after, let m = QuietHours.minutes(t), minute < m { return false }
        if let t = r.before, let m = QuietHours.minutes(t), minute >= m { return false }
        return true
    }

    public func matches(_ f: Facts, now: Date = Date(), calendar: Calendar = .current) -> [Rule] {
        if Engine.exempt(f.source) { return [] }
        let c = calendar.dateComponents([.hour, .minute], from: now)
        let minute = (c.hour ?? 0) * 60 + (c.minute ?? 0)
        var out: [Rule] = []
        for r in set.rules where r.enabled && holds(r, f, minute: minute) {
            out.append(r)
            if !r.goesOn { break }
        }
        return out
    }

    public func match(source: String, kind: String, text: String?, now: Date = Date(), calendar: Calendar = .current) -> Rule? {
        matches(Facts(source: source, kind: kind, text: text), now: now, calendar: calendar).first
    }

    static func facts(_ d: DataPill) -> Facts {
        Facts(source: d.source, kind: d.kind.rawValue, text: d.body, metric: d.metric ?? (d.value != nil ? d.id : nil), value: d.value, goal: d.goal, state: d.stateName)
    }

    static func facts(_ p: Pill) -> Facts {
        Facts(source: p.source, kind: p.kind.rawValue, text: p.body, metric: p.metric ?? (p.value != nil ? p.id : nil), value: p.value, goal: p.goal, state: p.stateName)
    }

    func escalation(_ chain: [Rule], source: String) -> [Command] {
        guard let r = chain.first(where: { $0.action == .escalate }), enabled(source) else { return [] }
        return [.strip(source: source + Engine.escalated, effect: r.effect ?? .needs, ttl: r.seconds ?? Rule.defaultSeconds)]
    }

    public func route(_ command: Command, now: Date = Date(), calendar: Calendar = .current) -> [Command] {
        switch command {
        case let .pill(source, id, kind, text, zone, ttl, open):
            let chain = matches(Facts(source: source, kind: kind.rawValue, text: text), now: now, calendar: calendar).filter(\.restyles)
            if chain.isEmpty { return [command] }
            let life = chain.compactMap(\.setTtl).first.map { $0 == 0 ? nil : $0 } ?? ttl
            return [.pill(source: source, id: id, kind: kind, text: text, zone: zone, ttl: life, open: open)] + escalation(chain, source: source)
        case let .data(d):
            let chain = matches(Engine.facts(d), now: now, calendar: calendar).filter(\.restyles)
            if chain.isEmpty { return [command] }
            var out = d
            if let t = chain.compactMap(\.setTtl).first { out.ttl = t == 0 ? nil : t }
            return [.data(out)] + escalation(chain, source: d.source)
        case let .clear(source):
            return [command, .clear(source: source + Engine.escalated)]
        default:
            return [command]
        }
    }

    public func present(_ pills: [Pill], now: Date = Date(), calendar: Calendar = .current) -> [Pill] {
        var out: [(Int, Int, Pill)] = []
        for (arrival, p) in pills.enumerated() {
            guard enabled(p.source) else { continue }
            let slot = order[p.key]
            let prefs = slot.map { set.pills[$0] }
            if prefs?.enabled == false || prefs?.muted(at: now) == true { continue }
            let f = Engine.facts(p)
            let chain = matches(f, now: now, calendar: calendar)
            if chain.contains(where: { $0.action == .mute }) { continue }
            let styled = chain.filter(\.restyles)
            var q = p
            q.kind = styled.compactMap(\.setKind).first ?? p.kind
            q.zone = prefs?.zone ?? styled.compactMap(\.setZone).first ?? (Engine.exempt(p.source) ? nil : set.sources[p.source]?.zone) ?? p.zone
            let picked = prefs?.icon.flatMap { $0.isEmpty ? nil : $0 } ?? styled.compactMap(\.setIcon).first { !$0.isEmpty }
            q.chosen = picked
            q.icon = picked ?? p.icon
            q.mark = styled.compactMap(\.setMark).first { !$0.isEmpty }
            q.goal = goal(f)
            var body = p.body
            var whole = false
            if let t = styled.compactMap(\.template).first(where: { !$0.isEmpty }) {
                whole = t.contains("{icon}")
                body = Metric.fill(t, value: p.value, goal: q.goal, unit: p.unit, label: p.label, icon: whole ? Pill.iconSlot : q.icon, text: p.body, state: p.stateName)
            }
            q.body = body
            q.pinned = prefs?.form
            let said = Icons.plain(q.icon)
            q.text = Pill.compose(icon: whole ? nil : said, body: body.replacingOccurrences(of: Pill.iconSlot, with: said ?? ""), mark: Icons.plain(q.mark))
            out.append((slot ?? Int.max, arrival, q))
        }
        return out.sorted { ($0.0, $0.1) < ($1.0, $1.1) }.map(\.2)
    }

    public func effect(_ strips: [(source: String, effect: Effect)], now: Date, calendar: Calendar = .current) -> Effect {
        let quiet = set.quietHours.active(at: now, calendar: calendar)
        var best = Effect.idle
        for s in strips {
            guard enabled(s.source) else { continue }
            if quiet && s.effect != .critical { continue }
            if !s.source.hasSuffix(Engine.escalated) {
                let r = match(source: s.source, kind: s.effect.rawValue, text: nil, now: now, calendar: calendar)
                if r?.action == .mute || r?.action == .quiet { continue }
            }
            if s.effect.priority > best.priority { best = s.effect }
        }
        return best
    }

    public func describe(_ rule: Rule, sample: Command, now: Date = Date(), calendar: Calendar = .current) -> String {
        let f: Facts
        let kind: Kind
        let zone: Zone
        switch sample {
        case let .pill(source, _, k, text, z, _, _):
            f = Facts(source: source, kind: k.rawValue, text: text)
            kind = k
            zone = z
        case let .data(d):
            f = Engine.facts(d)
            kind = d.kind
            zone = d.zone
        default:
            return ""
        }
        guard let r = matches(f, now: now, calendar: calendar).first, r.id == rule.id else { return "The sample does not match this rule" }
        switch r.action {
        case .mute: return "Muted: nothing is shown"
        case .show: return "Shown as sent"
        case .quiet: return "Pill shown, strip effects from this source are dropped"
        case .restyle, .escalate:
            var s = "Shown as \((r.setKind ?? kind).rawValue) in the \((r.setZone ?? zone).rawValue) zone"
            if let t = r.setTtl { s += t == 0 ? ", until removed" : ", for \(Int(t)) s" }
            if let i = r.setIcon, !i.isEmpty { s += ", icon \(i)" }
            if let m = r.setMark, !m.isEmpty { s += ", mark \(m)" }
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
        case let .data(d):
            source = d.source
            last = d.body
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
