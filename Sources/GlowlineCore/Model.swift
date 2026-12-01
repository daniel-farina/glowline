import Foundation

public enum Effect: String, CaseIterable, Sendable {
    case idle, wave, done, rainbow, working, needs, blocked, critical

    public var priority: Int { Effect.allCases.firstIndex(of: self) ?? 0 }
}

public enum Kind: String, CaseIterable, Sendable {
    case info, working, needs, blocked, critical, done, magenta, violet
}

public enum Zone: String, CaseIterable, Sendable {
    case left, center, right
}

public struct ParseError: Error, Equatable, CustomStringConvertible {
    public let description: String
    public init(_ description: String) { self.description = description }
}

public struct DataPill: Equatable, Sendable {
    public var source: String
    public var id: String
    public var kind: Kind
    public var text: String?
    public var zone: Zone
    public var ttl: Double?
    public var open: String?
    public var metric: String?
    public var value: Double?
    public var unit: String?
    public var label: String?
    public var icon: String?
    public var goal: Double?
    public var nature: Nature?
    public var states: [String]?

    public init(source: String, id: String, kind: Kind = .info, text: String? = nil, zone: Zone = .center, ttl: Double? = nil, open: String? = nil,
                metric: String? = nil, value: Double? = nil, unit: String? = nil, label: String? = nil, icon: String? = nil, goal: Double? = nil,
                nature: Nature? = nil, states: [String]? = nil) {
        self.source = source
        self.id = id
        self.kind = kind
        self.text = text
        self.zone = zone
        self.ttl = ttl
        self.open = open
        self.metric = metric
        self.value = value
        self.unit = unit
        self.label = label
        self.icon = icon
        self.goal = goal
        self.nature = nature
        self.states = states
    }

    public var stateName: String? {
        Metric.stateName(nature: nature, value: value, states: states)
    }

    public var body: String {
        if let text, !text.isEmpty { return text }
        if let name = stateName { return Metric.stateBody(label: label, state: name) }
        return Metric.body(value: value, unit: unit, label: label)
    }
}

public enum Metric {
    public static let keys = ["metric", "value", "unit", "label", "icon", "goal", "nature", "states"]
    public static let maxStates = 12

    public static func stateName(nature: Nature?, value: Double?, states: [String]?) -> String? {
        guard nature == .state, let value, value.isFinite else { return nil }
        let i = Int(value.rounded())
        if let states, !states.isEmpty { return i >= 0 && i < states.count ? states[i] : nil }
        return i == 0 ? "OFF" : (i == 1 ? "ON" : nil)
    }

    public static func stateBody(label: String?, state: String) -> String {
        [label?.uppercased() ?? "", state.uppercased()].filter { !$0.isEmpty }.joined(separator: " ")
    }

    public static func number(_ value: Double, locale: Locale = .current) -> String {
        let f = NumberFormatter()
        f.locale = locale
        f.numberStyle = .decimal
        let whole = value == value.rounded() || abs(value) >= 1000
        f.minimumFractionDigits = whole ? 0 : 1
        f.maximumFractionDigits = whole ? 0 : 1
        return f.string(from: NSNumber(value: value)) ?? String(value)
    }

    public static func body(value: Double?, unit: String?, label: String?, locale: Locale = .current) -> String {
        let tail = [label, unit].compactMap { $0 }.first { !$0.isEmpty } ?? ""
        let head = value.map { number($0, locale: locale) } ?? ""
        return [head, tail.uppercased()].filter { !$0.isEmpty }.joined(separator: " ")
    }

    public static func percent(value: Double?, goal: Double?) -> Double? {
        guard let value, let goal, goal > 0 else { return nil }
        return value / goal * 100
    }

    public static func fill(_ template: String, value: Double?, goal: Double?, unit: String?, label: String?, icon: String?, text: String,
                            state: String? = nil, locale: Locale = .current) -> String {
        var out = template
        let pct = percent(value: value, goal: goal).map { String(Int($0.rounded())) } ?? ""
        let pairs: [(String, String)] = [
            ("{value}", value.map { number($0, locale: locale) } ?? ""),
            ("{goal}", goal.map { number($0, locale: locale) } ?? ""),
            ("{percent}", pct),
            ("{unit}", unit ?? ""),
            ("{label}", label ?? ""),
            ("{icon}", icon ?? ""),
            ("{state}", state ?? ""),
            ("{text}", text),
        ]
        for (k, v) in pairs { out = out.replacingOccurrences(of: k, with: v) }
        return out.split(separator: " ", omittingEmptySubsequences: true).joined(separator: " ")
    }
}

public enum Command: Equatable {
    case strip(source: String, effect: Effect, ttl: Double?)
    case pill(source: String, id: String, kind: Kind, text: String, zone: Zone, ttl: Double?, open: String?)
    case data(DataPill)
    case unpill(source: String, id: String)
    case clear(source: String)
    case status

    public static let maxText = 80

    public static func parse(_ line: String) throws -> Command {
        guard let data = line.data(using: .utf8),
              let o = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
            throw ParseError("message is not a JSON object")
        }
        guard let op = o["op"] as? String else { throw ParseError("missing op") }
        func text(_ key: String) throws -> String {
            guard let v = o[key] as? String, !v.isEmpty else { throw ParseError("missing \(key)") }
            return v
        }
        func ttl() throws -> Double? {
            guard let v = o["ttl"], !(v is NSNull) else { return nil }
            guard let n = v as? NSNumber, !(v is String), n.doubleValue >= 0 else { throw ParseError("ttl must be a number of seconds, 0 for until removed") }
            return n.doubleValue == 0 ? nil : n.doubleValue
        }
        func pick<T: RawRepresentable & CaseIterable>(_ key: String, _ fallback: T?) throws -> T where T.RawValue == String {
            guard let v = o[key] as? String else {
                if let fallback { return fallback }
                throw ParseError("missing \(key)")
            }
            guard let r = T(rawValue: v) else {
                throw ParseError("unknown \(key) \"\(v)\", expected one of: \(T.allCases.map(\.rawValue).joined(separator: ", "))")
            }
            return r
        }
        switch op {
        case "strip":
            return .strip(source: try text("source"), effect: try pick("effect", nil), ttl: try ttl())
        case "pill" where Metric.keys.contains(where: { o[$0] != nil && !(o[$0] is NSNull) }):
            func number(_ key: String) throws -> Double? {
                guard let v = o[key], !(v is NSNull) else { return nil }
                guard let n = v as? NSNumber, !(v is String), n.doubleValue.isFinite else { throw ParseError("\(key) must be a number") }
                return n.doubleValue
            }
            func short(_ key: String, _ limit: Int) throws -> String? {
                guard let v = o[key], !(v is NSNull) else { return nil }
                guard let s = v as? String else { throw ParseError("\(key) must be text") }
                return s.isEmpty ? nil : String(s.prefix(limit))
            }
            let value = try number("value")
            var nature: Nature?
            if let raw = o["nature"], !(raw is NSNull) {
                guard let s = raw as? String, let n = Nature(rawValue: s) else {
                    throw ParseError("unknown nature, expected one of: \(Nature.allCases.map(\.rawValue).joined(separator: ", "))")
                }
                nature = n
            }
            var states: [String]?
            if let raw = o["states"], !(raw is NSNull) {
                guard let list = raw as? [String], !list.isEmpty, list.count <= Metric.maxStates else {
                    throw ParseError("states must be a list of 1 to \(Metric.maxStates) names")
                }
                states = list.map { String($0.prefix(24)) }
                if nature == nil { nature = .state }
            }
            let body = try short("text", maxText)
            if body == nil && value == nil { throw ParseError("a pill needs text or a value") }
            return .data(DataPill(source: try text("source"), id: try text("id"), kind: try pick("kind", Kind.info), text: body,
                                  zone: try pick("zone", Zone.center), ttl: try ttl(), open: (o["open"] as? String).flatMap { $0.isEmpty ? nil : $0 },
                                  metric: try short("metric", 40), value: value, unit: try short("unit", 16), label: try short("label", 24),
                                  icon: try short("icon", 80), goal: try number("goal"), nature: nature, states: states))
        case "pill":
            let t = try text("text")
            return .pill(source: try text("source"), id: try text("id"), kind: try pick("kind", Kind.info),
                         text: String(t.prefix(maxText)), zone: try pick("zone", Zone.center), ttl: try ttl(),
                         open: (o["open"] as? String).flatMap { $0.isEmpty ? nil : $0 })
        case "pill_rm":
            return .unpill(source: try text("source"), id: try text("id"))
        case "clear":
            return .clear(source: try text("source"))
        case "status":
            return .status
        default:
            throw ParseError("unknown op \"\(op)\", expected one of: strip, pill, pill_rm, clear, status")
        }
    }

    public var line: String {
        var o: [String: Any] = [:]
        switch self {
        case let .strip(source, effect, ttl):
            o = ["op": "strip", "source": source, "effect": effect.rawValue]
            if let ttl { o["ttl"] = ttl }
        case let .pill(source, id, kind, text, zone, ttl, open):
            o = ["op": "pill", "source": source, "id": id, "kind": kind.rawValue, "text": text, "zone": zone.rawValue]
            if let ttl { o["ttl"] = ttl }
            if let open { o["open"] = open }
        case let .data(d):
            o = ["op": "pill", "source": d.source, "id": d.id, "kind": d.kind.rawValue, "zone": d.zone.rawValue]
            if let v = d.text { o["text"] = v }
            if let v = d.ttl { o["ttl"] = v }
            if let v = d.open { o["open"] = v }
            if let v = d.metric { o["metric"] = v }
            if let v = d.value { o["value"] = v }
            if let v = d.unit { o["unit"] = v }
            if let v = d.label { o["label"] = v }
            if let v = d.icon { o["icon"] = v }
            if let v = d.goal { o["goal"] = v }
            if let v = d.nature { o["nature"] = v.rawValue }
            if let v = d.states { o["states"] = v }
        case let .unpill(source, id):
            o = ["op": "pill_rm", "source": source, "id": id]
        case let .clear(source):
            o = ["op": "clear", "source": source]
        case .status:
            o = ["op": "status"]
        }
        return encode(o)
    }
}

public let version = "0.2.0"

public func encode(_ o: [String: Any]) -> String {
    guard let d = try? JSONSerialization.data(withJSONObject: o, options: [.sortedKeys, .withoutEscapingSlashes]),
          let s = String(data: d, encoding: .utf8) else { return "{}" }
    return s
}
