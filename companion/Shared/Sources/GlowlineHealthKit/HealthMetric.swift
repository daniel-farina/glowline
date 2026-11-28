import Foundation

public enum MetricGroup: String, CaseIterable, Sendable {
    case activity
    case body
    case phone

    public var title: String {
        switch self {
        case .activity: return "Activity"
        case .body: return "Body"
        case .phone: return "This iPhone"
        }
    }
}

public enum HealthMetric: String, CaseIterable, Codable, Sendable {
    case steps
    case energy
    case distance
    case stand
    case exercise
    case sleep
    case restingHeart
    case heart
    case walkingHeart
    case workouts
    case mindful
    case water
    case flights
    case battery

    public var original: Bool {
        switch self {
        case .steps, .energy, .distance, .stand, .exercise: return true
        default: return false
        }
    }

    public var fromHealth: Bool {
        self != .battery
    }

    public var group: MetricGroup {
        switch self {
        case .steps, .energy, .distance, .stand, .exercise, .workouts, .flights: return .activity
        case .sleep, .restingHeart, .heart, .walkingHeart, .mindful, .water: return .body
        case .battery: return .phone
        }
    }

    public var title: String {
        switch self {
        case .steps: return "Steps"
        case .energy: return "Active energy"
        case .distance: return "Distance"
        case .stand: return "Stand hours"
        case .exercise: return "Exercise"
        case .sleep: return "Sleep last night"
        case .restingHeart: return "Resting heart rate"
        case .heart: return "Heart rate"
        case .walkingHeart: return "Walking heart rate"
        case .workouts: return "Workouts"
        case .mindful: return "Mindful minutes"
        case .water: return "Water"
        case .flights: return "Flights climbed"
        case .battery: return "Battery"
        }
    }

    public var detail: String {
        switch self {
        case .steps: return "Today's step count"
        case .energy: return "Active energy burned today"
        case .distance: return "Walking and running distance today"
        case .stand: return "Hours in which you stood today"
        case .exercise: return "Exercise minutes today"
        case .sleep: return "Total time asleep in the night that ended today"
        case .restingHeart: return "The most recent resting heart rate"
        case .heart: return "The most recent heart rate reading"
        case .walkingHeart: return "The most recent walking average"
        case .workouts: return "Number of workouts today and their minutes"
        case .mindful: return "Mindful minutes logged today"
        case .water: return "Water logged today"
        case .flights: return "Flights of stairs climbed today"
        case .battery: return "Charge level, charging and Low Power Mode"
        }
    }

    public var symbol: String {
        switch self {
        case .steps: return "figure.walk"
        case .energy: return "flame"
        case .distance: return "map"
        case .stand: return "figure.stand"
        case .exercise: return "timer"
        case .sleep: return "bed.double"
        case .restingHeart: return "heart"
        case .heart: return "waveform.path.ecg"
        case .walkingHeart: return "heart.circle"
        case .workouts: return "dumbbell"
        case .mindful: return "brain.head.profile"
        case .water: return "drop"
        case .flights: return "stairs"
        case .battery: return "battery.75percent"
        }
    }

    public var icon: String {
        switch self {
        case .steps: return "👟"
        case .energy: return "🔥"
        case .distance: return "📍"
        case .stand: return "🧍"
        case .exercise: return "⏱"
        case .sleep: return "😴"
        case .restingHeart: return "💙"
        case .heart: return "❤️"
        case .walkingHeart: return "🚶"
        case .workouts: return "🏋️"
        case .mindful: return "🧘"
        case .water: return "💧"
        case .flights: return "🪜"
        case .battery: return "🔋"
        }
    }
}

public struct ShareSettings: Equatable, Sendable {
    public var enabled: Set<HealthMetric>

    public static let standard = ShareSettings(enabled: Set(HealthMetric.allCases.filter(\.original)))

    public init(enabled: Set<HealthMetric>) {
        self.enabled = enabled
    }

    public init(stored: [String]?) {
        guard let stored else {
            self = .standard
            return
        }
        enabled = Set(stored.compactMap(HealthMetric.init(rawValue:)))
    }

    public var stored: [String] {
        HealthMetric.allCases.filter(enabled.contains).map(\.rawValue)
    }

    public func has(_ metric: HealthMetric) -> Bool {
        enabled.contains(metric)
    }

    public mutating func set(_ metric: HealthMetric, _ on: Bool) {
        if on {
            enabled.insert(metric)
        } else {
            enabled.remove(metric)
        }
    }
}
