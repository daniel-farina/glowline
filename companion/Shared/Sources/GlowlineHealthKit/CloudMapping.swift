import CloudKit
import Foundation

public enum GlowlineCloud {
    public static let containerInfoKey = "GlowlineCloudContainer"
    public static let recordType = "HealthSnapshot"
    public static let recordName = "latest"
    public static let subscriptionID = "glowline-health-latest"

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
}

public extension HealthSnapshot {
    init?(fields: [String: Any]) {
        guard let date = fields[SnapshotField.date.rawValue] as? Date,
              let updatedAt = fields[SnapshotField.updatedAt.rawValue] as? Date else { return nil }
        self.init(
            date: date,
            steps: (fields[SnapshotField.steps.rawValue] as? NSNumber)?.intValue ?? 0,
            activeEnergyKcal: (fields[SnapshotField.activeEnergyKcal.rawValue] as? NSNumber)?.doubleValue ?? 0,
            distanceMeters: (fields[SnapshotField.distanceMeters.rawValue] as? NSNumber)?.doubleValue ?? 0,
            standHours: (fields[SnapshotField.standHours.rawValue] as? NSNumber)?.intValue ?? 0,
            exerciseMinutes: (fields[SnapshotField.exerciseMinutes.rawValue] as? NSNumber)?.intValue ?? 0,
            lastMovementAt: fields[SnapshotField.lastMovementAt.rawValue] as? Date,
            updatedAt: updatedAt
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
            record[key.rawValue] = values[key.rawValue] as? CKRecordValue
        }
    }

    func makeRecord() -> CKRecord {
        let record = CKRecord(recordType: GlowlineCloud.recordType, recordID: GlowlineCloud.recordID)
        apply(to: record)
        return record
    }
}
