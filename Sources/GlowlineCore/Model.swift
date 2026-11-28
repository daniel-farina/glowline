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

public enum Command: Equatable {
    case strip(source: String, effect: Effect, ttl: Double?)
    case pill(source: String, id: String, kind: Kind, text: String, zone: Zone, ttl: Double?, open: String?)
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

public let version = "0.1.0"

public func encode(_ o: [String: Any]) -> String {
    guard let d = try? JSONSerialization.data(withJSONObject: o, options: [.sortedKeys, .withoutEscapingSlashes]),
          let s = String(data: d, encoding: .utf8) else { return "{}" }
    return s
}
