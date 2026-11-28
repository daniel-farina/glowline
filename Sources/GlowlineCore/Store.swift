import Foundation

public struct Pill: Equatable {
    public let source: String
    public let id: String
    public let kind: Kind
    public let text: String
    public let zone: Zone
    public let open: String?
    public let expires: Date?

    public var key: String { source + "\u{1f}" + id }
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
            var entry = sources[p.source] ?? ["effect": Effect.idle.rawValue, "pills": [[String: Any]]()]
            entry["pills"] = ((entry["pills"] as? [[String: Any]]) ?? []) + [o]
            sources[p.source] = entry
        }
        return ["ok": true, "version": version, "effect": effect.rawValue, "sources": sources]
    }
}
