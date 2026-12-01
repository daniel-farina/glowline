import Foundation

public struct Pill: Equatable {
    public var source: String
    public var id: String
    public var kind: Kind
    public var text: String
    public var zone: Zone
    public var open: String?
    public var expires: Date?
    public var metric: String?
    public var value: Double?
    public var unit: String?
    public var label: String?
    public var icon: String?
    public var goal: Double?
    public var mark: String?
    public var body: String
    public var pinned: PillForm?
    public var chosen: String?
    public var nature: Nature?
    public var states: [String]?

    public var stateName: String? {
        Metric.stateName(nature: nature, value: value, states: states)
    }

    public static let iconSlot = "\u{1f}icon"

    public init(source: String, id: String, kind: Kind, text: String, zone: Zone, open: String? = nil, expires: Date? = nil,
                metric: String? = nil, value: Double? = nil, unit: String? = nil, label: String? = nil, icon: String? = nil,
                goal: Double? = nil, mark: String? = nil) {
        self.source = source
        self.id = id
        self.kind = kind
        self.text = text
        self.zone = zone
        self.open = open
        self.expires = expires
        self.metric = metric
        self.value = value
        self.unit = unit
        self.label = label
        self.icon = icon
        self.goal = goal
        self.mark = mark
        body = text
    }

    public var key: String { Pill.key(source, id) }

    public static func key(_ source: String, _ id: String) -> String { source + "\u{1f}" + id }

    public var measured: Bool { value != nil || metric != nil }

    public var name: String { metric ?? id }

    public static func compose(icon: String?, body: String, mark: String?) -> String {
        [icon, body, mark].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " ")
    }
}

public struct Snapshot: Equatable {
    public let effect: Effect
    public let burst: Int
    public let pills: [Pill]
}

public final class Store {
    public static let doneStrip: TimeInterval = 4
    public static let donePill: TimeInterval = 6

    private struct Strip {
        let effect: Effect
        let expires: Date?
    }

    private var strips: [String: Strip] = [:]
    private var pills: [Pill] = []
    private var burst = 0

    public init() {}

    public func apply(_ command: Command, now: Date) {
        switch command {
        case let .strip(source, effect, ttl):
            if effect == .idle {
                strips[source] = nil
                return
            }
            let life = ttl ?? (effect == .done ? Store.doneStrip : nil)
            strips[source] = Strip(effect: effect, expires: life.map { now.addingTimeInterval($0) })
            if effect == .done { burst += 1 }
        case let .pill(source, id, kind, text, zone, ttl, open):
            let life = ttl ?? (kind == .done ? Store.donePill : nil)
            let p = Pill(source: source, id: id, kind: kind, text: text, zone: zone, open: open, expires: life.map { now.addingTimeInterval($0) })
            if let i = pills.firstIndex(where: { $0.key == p.key }) {
                pills[i] = p
            } else {
                pills.append(p)
            }
        case let .data(d):
            let life = d.ttl ?? (d.kind == .done ? Store.donePill : nil)
            let body = d.body
            var p = Pill(source: d.source, id: d.id, kind: d.kind, text: Pill.compose(icon: d.icon, body: body, mark: nil), zone: d.zone, open: d.open,
                         expires: life.map { now.addingTimeInterval($0) }, metric: d.metric, value: d.value, unit: d.unit, label: d.label,
                         icon: d.icon, goal: d.goal)
            p.body = body
            p.nature = d.nature
            p.states = d.states
            if let i = pills.firstIndex(where: { $0.key == p.key }) {
                pills[i] = p
            } else {
                pills.append(p)
            }
        case let .unpill(source, id):
            pills.removeAll { $0.source == source && $0.id == id }
        case let .clear(source):
            strips[source] = nil
            pills.removeAll { $0.source == source }
        case .status:
            break
        }
    }

    @discardableResult
    public func expire(now: Date) -> Bool {
        let before = (strips.count, pills.count)
        strips = strips.filter { $0.value.expires.map { $0 > now } ?? true }
        pills.removeAll { $0.expires.map { $0 <= now } ?? false }
        return before != (strips.count, pills.count)
    }

    public var effect: Effect {
        strips.values.map(\.effect).max { $0.priority < $1.priority } ?? .idle
    }

    public var effects: [(source: String, effect: Effect)] {
        strips.map { (source: $0.key, effect: $0.value.effect) }
    }

    public func snapshot() -> Snapshot {
        Snapshot(effect: effect, burst: burst, pills: pills)
    }

    public func status() -> [String: Any] {
        var sources: [String: [String: Any]] = [:]
        for (name, strip) in strips {
            sources[name, default: ["effect": Effect.idle.rawValue, "pills": [[String: Any]]()]]["effect"] = strip.effect.rawValue
        }
        for p in pills {
            var o: [String: Any] = ["id": p.id, "kind": p.kind.rawValue, "text": p.text, "zone": p.zone.rawValue]
            if let open = p.open { o["open"] = open }
            if let v = p.metric { o["metric"] = v }
            if let v = p.value { o["value"] = v }
            if let v = p.unit { o["unit"] = v }
            if let v = p.label { o["label"] = v }
            if let v = p.icon { o["icon"] = v }
            if let v = p.goal { o["goal"] = v }
            if let v = p.nature { o["nature"] = v.rawValue }
            if let v = p.stateName { o["state"] = v }
            var entry = sources[p.source] ?? ["effect": Effect.idle.rawValue, "pills": [[String: Any]]()]
            entry["pills"] = ((entry["pills"] as? [[String: Any]]) ?? []) + [o]
            sources[p.source] = entry
        }
        return ["ok": true, "version": version, "effect": effect.rawValue, "sources": sources]
    }
}
