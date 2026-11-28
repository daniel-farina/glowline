import Foundation
import GlowlineHealthKit

public struct PhoneInbox: Equatable, Sendable {
    public static let source = "phone"
    public static let freshness: TimeInterval = 15 * 60
    public static let zone = "center"

    public private(set) var seen: Set<String>

    public init(seen: Set<String> = []) {
        self.seen = seen
    }

    public struct Step: Equatable {
        public var pills: [PillMessage]
        public var consumed: Set<String>
    }

    public static func pillID(_ message: PhoneMessage) -> String {
        "msg-" + message.id.prefix(8).lowercased()
    }

    public mutating func take(_ messages: [PhoneMessage], now: Date) -> Step {
        var pills: [PillMessage] = []
        var consumed: Set<String> = []
        for message in messages.sorted(by: { $0.createdAt < $1.createdAt }) {
            consumed.insert(message.id)
            if seen.contains(message.id) { continue }
            seen.insert(message.id)
            let age = now.timeIntervalSince(message.createdAt)
            guard age < Self.freshness, !message.text.isEmpty else { continue }
            pills.append(.pill(
                source: Self.source,
                id: Self.pillID(message),
                kind: message.kind.rawValue,
                text: message.text,
                zone: Self.zone,
                ttl: message.seconds
            ))
        }
        seen = seen.intersection(Set(messages.map(\.id)))
        return Step(pills: pills, consumed: consumed)
    }
}
