import CloudKit
import Foundation

public enum GlowlineCloud {
    public static let containerInfoKey = "GlowlineCloudContainer"
    public static let recordType = "HealthSnapshot"
    public static let recordName = "latest"
    public static let subscriptionID = "glowline-health-latest"
    public static let snapshotQuerySubscriptionID = "glowline-health-query"
    public static let inboxRecordType = "Inbox"
    public static let inboxRecordName = "inbox"
    public static let inboxSubscriptionID = "glowline-inbox-query"
    public static let requestsRecordType = "Requests"
    public static let requestsRecordName = "requests"
    public static let requestsSubscriptionID = "glowline-requests-query"

    public static var requestsRecordID: CKRecord.ID {
        CKRecord.ID(recordName: requestsRecordName)
    }

    public static var inboxRecordID: CKRecord.ID {
        CKRecord.ID(recordName: inboxRecordName)
    }

    public static var recordID: CKRecord.ID {
        CKRecord.ID(recordName: recordName)
    }

    public static func containerID(in info: [String: Any]?) -> String? {
        guard let raw = info?[containerInfoKey] as? String else { return nil }
        let value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard value.hasPrefix("iCloud."), value.count > "iCloud.".count, !value.contains("$(") else { return nil }
        return value
    }

    public static func containerID(bundle: Bundle = .main) -> String? {
        containerID(in: bundle.infoDictionary)
    }
}

public enum SnapshotField: String, CaseIterable {
    case date
    case steps
    case activeEnergyKcal
    case distanceMeters
    case standHours
    case exerciseMinutes
    case lastMovementAt
    case updatedAt
    case sleepMinutes
    case restingHeartRate
    case heartRate
    case heartRateAt
    case walkingHeartRate
    case workoutCount
    case workoutMinutes
    case mindfulMinutes
    case waterMilliliters
    case flightsClimbed
    case batteryPercent
    case charging
    case lowPower
    case shared
    case logsWater
}

public extension HealthSnapshot {
    init?(fields: [String: Any]) {
        guard let date = fields[SnapshotField.date.rawValue] as? Date,
              let updatedAt = fields[SnapshotField.updatedAt.rawValue] as? Date else { return nil }
        func whole(_ key: SnapshotField) -> Int? {
            (fields[key.rawValue] as? NSNumber)?.intValue
        }
        self.init(
            date: date,
            steps: (fields[SnapshotField.steps.rawValue] as? NSNumber)?.intValue ?? 0,
            activeEnergyKcal: (fields[SnapshotField.activeEnergyKcal.rawValue] as? NSNumber)?.doubleValue ?? 0,
            distanceMeters: (fields[SnapshotField.distanceMeters.rawValue] as? NSNumber)?.doubleValue ?? 0,
            standHours: (fields[SnapshotField.standHours.rawValue] as? NSNumber)?.intValue ?? 0,
            exerciseMinutes: (fields[SnapshotField.exerciseMinutes.rawValue] as? NSNumber)?.intValue ?? 0,
            lastMovementAt: fields[SnapshotField.lastMovementAt.rawValue] as? Date,
            updatedAt: updatedAt,
            sleepMinutes: whole(.sleepMinutes),
            restingHeartRate: whole(.restingHeartRate),
            heartRate: whole(.heartRate),
            heartRateAt: fields[SnapshotField.heartRateAt.rawValue] as? Date,
            walkingHeartRate: whole(.walkingHeartRate),
            workoutCount: whole(.workoutCount),
            workoutMinutes: whole(.workoutMinutes),
            mindfulMinutes: whole(.mindfulMinutes),
            waterMilliliters: (fields[SnapshotField.waterMilliliters.rawValue] as? NSNumber)?.doubleValue,
            flightsClimbed: whole(.flightsClimbed),
            batteryPercent: whole(.batteryPercent),
            charging: (fields[SnapshotField.charging.rawValue] as? NSNumber)?.boolValue,
            lowPower: (fields[SnapshotField.lowPower.rawValue] as? NSNumber)?.boolValue,
            shared: fields[SnapshotField.shared.rawValue] as? [String],
            logsWater: (fields[SnapshotField.logsWater.rawValue] as? NSNumber)?.boolValue
        )
    }

    var fields: [String: Any] {
        var out: [String: Any] = [
            SnapshotField.date.rawValue: date,
            SnapshotField.steps.rawValue: NSNumber(value: steps),
            SnapshotField.activeEnergyKcal.rawValue: NSNumber(value: activeEnergyKcal),
            SnapshotField.distanceMeters.rawValue: NSNumber(value: distanceMeters),
            SnapshotField.standHours.rawValue: NSNumber(value: standHours),
            SnapshotField.exerciseMinutes.rawValue: NSNumber(value: exerciseMinutes),
            SnapshotField.updatedAt.rawValue: updatedAt
        ]
        if let lastMovementAt {
            out[SnapshotField.lastMovementAt.rawValue] = lastMovementAt
        }
        func put(_ key: SnapshotField, _ value: Int?) {
            if let value { out[key.rawValue] = NSNumber(value: value) }
        }
        put(.sleepMinutes, sleepMinutes)
        put(.restingHeartRate, restingHeartRate)
        put(.heartRate, heartRate)
        put(.walkingHeartRate, walkingHeartRate)
        put(.workoutCount, workoutCount)
        put(.workoutMinutes, workoutMinutes)
        put(.mindfulMinutes, mindfulMinutes)
        put(.flightsClimbed, flightsClimbed)
        put(.batteryPercent, batteryPercent)
        if let heartRateAt { out[SnapshotField.heartRateAt.rawValue] = heartRateAt }
        if let waterMilliliters { out[SnapshotField.waterMilliliters.rawValue] = NSNumber(value: waterMilliliters) }
        if let charging { out[SnapshotField.charging.rawValue] = NSNumber(value: charging) }
        if let lowPower { out[SnapshotField.lowPower.rawValue] = NSNumber(value: lowPower) }
        if let shared { out[SnapshotField.shared.rawValue] = shared }
        if let logsWater { out[SnapshotField.logsWater.rawValue] = NSNumber(value: logsWater) }
        return out
    }

    init?(record: CKRecord) {
        guard record.recordType == GlowlineCloud.recordType else { return nil }
        var fields: [String: Any] = [:]
        for key in SnapshotField.allCases {
            if let value = record[key.rawValue] {
                fields[key.rawValue] = value
            }
        }
        self.init(fields: fields)
    }

    func apply(to record: CKRecord) {
        let values = fields
        for key in SnapshotField.allCases {
            if let list = values[key.rawValue] as? [String] {
                record[key.rawValue] = list as NSArray
            } else {
                record[key.rawValue] = values[key.rawValue] as? CKRecordValue
            }
        }
    }

    func makeRecord() -> CKRecord {
        let record = CKRecord(recordType: GlowlineCloud.recordType, recordID: GlowlineCloud.recordID)
        apply(to: record)
        return record
    }
}
