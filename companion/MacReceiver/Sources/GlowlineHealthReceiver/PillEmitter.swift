import Foundation
import GlowlineHealthKit

public struct PillMessage: Encodable, Equatable {
    public var op: String
    public var source: String
    public var id: String?
    public var kind: String?
    public var text: String?
    public var zone: String?
    public var ttl: Int?

    public static func pill(source: String, id: String, text: String) -> PillMessage {
        PillMessage(op: "pill", source: source, id: id, kind: "info", text: text, zone: "left", ttl: 0)
    }

    public static func pill(source: String, id: String, kind: String, text: String, zone: String, ttl: Int) -> PillMessage {
        PillMessage(op: "pill", source: source, id: id, kind: kind, text: text, zone: zone, ttl: ttl)
    }

    public static func remove(source: String, id: String) -> PillMessage {
        PillMessage(op: "pill_rm", source: source, id: id)
    }

    public static func clear(source: String) -> PillMessage {
        PillMessage(op: "clear", source: source)
    }

    public var line: String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        guard let data = try? encoder.encode(self), let text = String(data: data, encoding: .utf8) else { return "" }
        return text
    }
}

public struct PillEmitter {
    public static let source = "health"
    public private(set) var shown: [String: String] = [:]
    private var order: [String] = []

    public init() {}

    public mutating func update(_ snapshot: HealthSnapshot?, now: Date, locale: Locale = .current, calendar: Calendar = .current) -> [PillMessage] {
        guard let snapshot, snapshot.isForDay(now, calendar: calendar) else {
            return reset()
        }
        let pills = PillFormat.pills(for: snapshot, locale: locale)
        var out: [PillMessage] = []
        let keep = Set(pills.map(\.id))
        for id in order where !keep.contains(id) {
            out.append(.remove(source: Self.source, id: id))
            shown[id] = nil
        }
        for pill in pills where shown[pill.id] != pill.text {
            out.append(.pill(source: Self.source, id: pill.id, text: pill.text))
            shown[pill.id] = pill.text
        }
        order = pills.map(\.id)
        return out
    }

    public mutating func reset() -> [PillMessage] {
        guard !shown.isEmpty else { return [] }
        shown = [:]
        order = []
        return [.clear(source: Self.source)]
    }

    public mutating func forget() {
        shown = [:]
        order = []
    }
}
