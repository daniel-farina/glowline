import Foundation

public struct HealthReading: Equatable, Sendable {
    public var id: String
    public var label: String
    public var value: Double?
    public var text: String
    public var unit: String
    public var icon: String
    public var goal: Double?

    public init(id: String, label: String, value: Double? = nil, text: String, unit: String = "", icon: String = "", goal: Double? = nil) {
        self.id = id
        self.label = label
        self.value = value
        self.text = text
        self.unit = unit
        self.icon = icon
        self.goal = goal
    }

    public var pillText: String {
        label.isEmpty ? text : "\(text) \(label)"
    }
}

public enum HealthReadings {
    public static func duration(minutes: Int) -> String {
        let m = max(0, minutes)
        if m < 60 { return "\(m)M" }
        return "\(m / 60)H \(String(format: "%02d", m % 60))M"
    }

    public static func all(for s: HealthSnapshot, locale: Locale = .current) -> [HealthReading] {
        var out: [HealthReading] = []
        func add(_ metric: HealthMetric, label: String, value: Double, text: String, unit: String, icon: String? = nil) {
            out.append(HealthReading(id: metric.rawValue, label: label, value: value, text: text, unit: unit, icon: icon ?? metric.icon))
        }
        func whole(_ metric: HealthMetric, _ value: Int?, label: String, unit: String) {
            guard s.shares(metric), let value else { return }
            add(metric, label: label, value: Double(value), text: PillFormat.whole(value, locale: locale), unit: unit)
        }
        if s.shares(.steps) {
            add(.steps, label: "STEPS", value: Double(s.steps), text: PillFormat.whole(s.steps, locale: locale), unit: "steps")
        }
        if s.shares(.energy) {
            add(.energy, label: "KCAL", value: s.activeEnergyKcal, text: PillFormat.whole(Int(s.activeEnergyKcal.rounded()), locale: locale), unit: "kcal")
        }
        if s.shares(.distance) {
            let unit = DistanceUnit(locale: locale)
            let v = unit.value(meters: s.distanceMeters)
            add(.distance, label: unit.label, value: v, text: PillFormat.oneDecimal(v, locale: locale), unit: unit.label.lowercased())
        }
        if s.shares(.stand) {
            add(.stand, label: "STAND HR", value: Double(s.standHours), text: PillFormat.whole(s.standHours, locale: locale), unit: "hours")
        }
        if s.shares(.exercise) {
            add(.exercise, label: "EXERCISE MIN", value: Double(s.exerciseMinutes), text: PillFormat.whole(s.exerciseMinutes, locale: locale), unit: "min")
        }
        if s.shares(.sleep), let m = s.sleepMinutes {
            add(.sleep, label: "SLEEP", value: Double(m), text: duration(minutes: m), unit: "min")
        }
        whole(.restingHeart, s.restingHeartRate, label: "RESTING BPM", unit: "bpm")
        whole(.heart, s.heartRate, label: "BPM", unit: "bpm")
        whole(.walkingHeart, s.walkingHeartRate, label: "WALKING BPM", unit: "bpm")
        if s.shares(.workouts), let count = s.workoutCount {
            if let minutes = s.workoutMinutes, minutes > 0 {
                add(.workouts, label: "WORKOUT MIN", value: Double(minutes), text: PillFormat.whole(minutes, locale: locale), unit: "min")
            } else {
                add(.workouts, label: count == 1 ? "WORKOUT" : "WORKOUTS", value: Double(count), text: PillFormat.whole(count, locale: locale), unit: "workouts")
            }
        }
        whole(.mindful, s.mindfulMinutes, label: "MINDFUL MIN", unit: "min")
        if s.shares(.water), let ml = s.waterMilliliters {
            if locale.measurementSystem == .us {
                let oz = ml / 29.5735
                add(.water, label: "FL OZ WATER", value: oz, text: PillFormat.whole(Int(oz.rounded()), locale: locale), unit: "fl oz")
            } else {
                let l = ml / 1000
                add(.water, label: "L WATER", value: l, text: PillFormat.oneDecimal(l, locale: locale), unit: "l")
            }
        }
        whole(.flights, s.flightsClimbed, label: "FLIGHTS", unit: "flights")
        if s.shares(.battery), let p = s.batteryPercent {
            let icon = s.charging == true ? "⚡" : (s.lowPower == true ? "🪫" : HealthMetric.battery.icon)
            let label = s.charging == true ? "PHONE CHARGING" : (s.lowPower == true ? "PHONE LOW POWER" : "PHONE")
            add(.battery, label: label, value: Double(p), text: "\(p)%", unit: "%", icon: icon)
        }
        return out
    }
}

public enum SleepMath {
    public static func asleepMinutes(_ intervals: [DateInterval]) -> Int {
        let sorted = intervals.filter { $0.duration > 0 }.sorted { $0.start < $1.start }
        guard var current = sorted.first else { return 0 }
        var total: TimeInterval = 0
        for next in sorted.dropFirst() {
            if next.start <= current.end {
                if next.end > current.end {
                    current = DateInterval(start: current.start, end: next.end)
                }
            } else {
                total += current.duration
                current = next
            }
        }
        total += current.duration
        return Int((total / 60).rounded())
    }

    public static func night(endingOn now: Date, calendar: Calendar = .current) -> DateInterval {
        let today = calendar.startOfDay(for: now)
        let start = today.addingTimeInterval(-6 * 3600)
        let end = min(now, today.addingTimeInterval(14 * 3600))
        return DateInterval(start: start, end: max(start, end))
    }
}
