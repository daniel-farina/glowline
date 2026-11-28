import Foundation

public struct FocusTimer: Equatable, Codable, Sendable {
    public enum Phase: String, Codable, Sendable {
        case idle, focus, rest
    }

    public enum Event: Equatable, Sendable {
        case focusFinished, restFinished
    }

    public private(set) var phase: Phase = .idle
    public private(set) var length: TimeInterval = 0
    public private(set) var endsAt: Date?
    public private(set) var pausedLeft: TimeInterval?
    public private(set) var completed = 0

    public init() {}

    public var paused: Bool { pausedLeft != nil }
    public var running: Bool { phase != .idle }

    public mutating func start(minutes: Double, now: Date) {
        begin(.focus, minutes, now)
    }

    public mutating func rest(minutes: Double, now: Date) {
        begin(.rest, minutes, now)
    }

    mutating func begin(_ p: Phase, _ minutes: Double, _ now: Date) {
        let secs = max(1, minutes * 60)
        phase = p
        length = secs
        endsAt = now.addingTimeInterval(secs)
        pausedLeft = nil
    }

    public mutating func pause(now: Date) {
        guard running, pausedLeft == nil else { return }
        pausedLeft = remaining(now: now)
        endsAt = nil
    }

    public mutating func resume(now: Date) {
        guard running, let left = pausedLeft else { return }
        endsAt = now.addingTimeInterval(left)
        pausedLeft = nil
    }

    public mutating func cancel() {
        phase = .idle
        length = 0
        endsAt = nil
        pausedLeft = nil
    }

    public func remaining(now: Date) -> TimeInterval {
        guard running else { return 0 }
        if let left = pausedLeft { return left }
        return max(0, (endsAt ?? now).timeIntervalSince(now))
    }

    public mutating func tick(now: Date) -> Event? {
        guard running, pausedLeft == nil, remaining(now: now) <= 0 else { return nil }
        let was = phase
        cancel()
        if was == .focus {
            completed += 1
            return .focusFinished
        }
        return .restFinished
    }

    public func readings(now: Date) -> [Reading] {
        guard running else { return [] }
        let left = remaining(now: now)
        let label = phase == .focus ? "FOCUS" : "BREAK"
        let icon = paused ? "⏸️" : (phase == .focus ? "🎯" : "☕")
        return [Reading(id: "focus", label: paused ? "\(label) PAUSED" : label, value: left, text: ReadingFormat.countdown(left), unit: "s", icon: icon, goal: length)]
    }
}
