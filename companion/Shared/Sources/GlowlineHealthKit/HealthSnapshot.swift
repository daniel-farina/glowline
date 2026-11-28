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
    public var sleepMinutes: Int?
    public var restingHeartRate: Int?
    public var heartRate: Int?
    public var heartRateAt: Date?
    public var walkingHeartRate: Int?
    public var workoutCount: Int?
    public var workoutMinutes: Int?
    public var mindfulMinutes: Int?
    public var waterMilliliters: Double?
    public var flightsClimbed: Int?
    public var batteryPercent: Int?
    public var charging: Bool?
    public var lowPower: Bool?
    public var shared: [String]?
    public var logsWater: Bool?

    public init(
        date: Date,
        steps: Int = 0,
        activeEnergyKcal: Double = 0,
        distanceMeters: Double = 0,
        standHours: Int = 0,
        exerciseMinutes: Int = 0,
        lastMovementAt: Date? = nil,
        updatedAt: Date,
        sleepMinutes: Int? = nil,
        restingHeartRate: Int? = nil,
        heartRate: Int? = nil,
        heartRateAt: Date? = nil,
        walkingHeartRate: Int? = nil,
        workoutCount: Int? = nil,
        workoutMinutes: Int? = nil,
        mindfulMinutes: Int? = nil,
        waterMilliliters: Double? = nil,
        flightsClimbed: Int? = nil,
        batteryPercent: Int? = nil,
        charging: Bool? = nil,
        lowPower: Bool? = nil,
        shared: [String]? = nil,
        logsWater: Bool? = nil
    ) {
        self.date = date
        self.steps = steps
        self.activeEnergyKcal = activeEnergyKcal
        self.distanceMeters = distanceMeters
        self.standHours = standHours
        self.exerciseMinutes = exerciseMinutes
        self.lastMovementAt = lastMovementAt
        self.updatedAt = updatedAt
        self.sleepMinutes = sleepMinutes
        self.restingHeartRate = restingHeartRate
        self.heartRate = heartRate
        self.heartRateAt = heartRateAt
        self.walkingHeartRate = walkingHeartRate
        self.workoutCount = workoutCount
        self.workoutMinutes = workoutMinutes
        self.mindfulMinutes = mindfulMinutes
        self.waterMilliliters = waterMilliliters
        self.flightsClimbed = flightsClimbed
        self.batteryPercent = batteryPercent
        self.charging = charging
        self.lowPower = lowPower
        self.shared = shared
        self.logsWater = logsWater
    }

    public func isForDay(_ day: Date, calendar: Calendar = .current) -> Bool {
        let age = day.timeIntervalSince(date)
        return age >= -300 && age < 86400
    }

    public func shares(_ metric: HealthMetric) -> Bool {
        guard let shared else { return metric.original }
        return shared.contains(metric.rawValue)
    }
}
