import Foundation

public struct SittingTracker {
    public var threshold: TimeInterval
    public var breakLength: TimeInterval
    public private(set) var activeSince: Date?

    public init(threshold: TimeInterval, breakLength: TimeInterval) {
        self.threshold = threshold
        self.breakLength = breakLength
    }

    public mutating func tick(idle: TimeInterval, now: Date) -> TimeInterval? {
        if idle >= breakLength {
            activeSince = nil
            return nil
        }
        if activeSince == nil { activeSince = now.addingTimeInterval(-idle) }
        let sat = now.timeIntervalSince(activeSince ?? now)
        return sat >= threshold ? sat : nil
    }

    public mutating func moved() {
        activeSince = nil
    }

    public static func label(_ sat: TimeInterval) -> String {
        sat < 60 ? "SITTING \(Int(sat)) SEC, MOVE" : "SITTING \(Int(sat / 60)) MIN, MOVE"
    }
}
