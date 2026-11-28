import Foundation

public enum HealthStatus: String, Equatable, CaseIterable {
    case off
    case unsigned
    case signedOut
    case checking
    case waiting
    case stale
    case live
    case error

    public static let source = "health"

    public enum Account: Equatable {
        case available
        case signedOut
        case unknown
    }

    public enum Outcome: Equatable {
        case pending
        case missing
        case old
        case today
        case failed
    }

    public static func resolve(enabled: Bool, entitled: Bool, account: Account, outcome: Outcome) -> HealthStatus {
        if !enabled { return .off }
        if !entitled { return .unsigned }
        if account == .signedOut { return .signedOut }
        switch outcome {
        case .pending: return .checking
        case .missing: return .waiting
        case .old: return .stale
        case .today: return .live
        case .failed: return .error
        }
    }

    public var text: String {
        switch self {
        case .off: return "Off. Shows steps, energy, distance and stand hours from your iPhone."
        case .unsigned: return "iPhone health needs a copy of Glowline that you build and sign with your own Apple team. Everything else works in this build. See docs/health.md."
        case .signedOut: return "Sign in to iCloud on this Mac"
        case .checking: return "Checking iCloud"
        case .waiting: return "Waiting for the iPhone. Open Glowline on the phone and allow Health."
        case .stale: return "Waiting for today's numbers from the iPhone"
        case .live: return "Showing today's numbers"
        case .error: return "iCloud is not answering. Trying again."
        }
    }
}
