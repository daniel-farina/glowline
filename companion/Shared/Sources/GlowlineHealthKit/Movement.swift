import Foundation

public enum Movement {
    public static let defaultStepThreshold = 30

    public static func stepsGained(previous: HealthSnapshot?, current: HealthSnapshot, calendar: Calendar = .current) -> Int {
        guard let previous, calendar.isDate(previous.date, inSameDayAs: current.date) else {
            return current.steps
        }
        return max(0, current.steps - previous.steps)
    }

    public static func moved(
        previous: HealthSnapshot?,
        current: HealthSnapshot,
        threshold: Int = defaultStepThreshold,
        calendar: Calendar = .current
    ) -> Bool {
        guard previous != nil else { return false }
        return stepsGained(previous: previous, current: current, calendar: calendar) >= threshold
    }

    public static func movedRecently(_ snapshot: HealthSnapshot, now: Date, within seconds: TimeInterval = 15 * 60) -> Bool {
        guard let last = snapshot.lastMovementAt else { return false }
        let age = now.timeIntervalSince(last)
        return age >= 0 && age <= seconds
    }
}
