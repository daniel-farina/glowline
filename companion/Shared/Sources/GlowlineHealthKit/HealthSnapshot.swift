import Foundation

public struct HealthSnapshot: Codable, Equatable, Sendable {
    public var date: Date
    public var steps: Int
    public var activeEnergyKcal: Double
    public var distanceMeters: Double
    public var standHours: Int
    public var exerciseMinutes: Int
    public var lastMovementAt: Date?
    public var updatedAt: Date

    public init(
        date: Date,
        steps: Int = 0,
        activeEnergyKcal: Double = 0,
        distanceMeters: Double = 0,
        standHours: Int = 0,
        exerciseMinutes: Int = 0,
        lastMovementAt: Date? = nil,
        updatedAt: Date
    ) {
        self.date = date
        self.steps = steps
        self.activeEnergyKcal = activeEnergyKcal
        self.distanceMeters = distanceMeters
        self.standHours = standHours
        self.exerciseMinutes = exerciseMinutes
        self.lastMovementAt = lastMovementAt
        self.updatedAt = updatedAt
    }

    public func isForDay(_ day: Date, calendar: Calendar = .current) -> Bool {
        let age = day.timeIntervalSince(date)
        return age >= -300 && age < 86400
    }
}
