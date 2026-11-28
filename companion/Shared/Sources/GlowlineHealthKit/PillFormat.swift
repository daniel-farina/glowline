import Foundation

public struct HealthPill: Equatable, Sendable {
    public var id: String
    public var text: String

    public init(id: String, text: String) {
        self.id = id
        self.text = text
    }
}

public enum DistanceUnit: Equatable, Sendable {
    case kilometers
    case miles

    public init(locale: Locale) {
        switch locale.measurementSystem {
        case .us, .uk: self = .miles
        default: self = .kilometers
        }
    }

    public var label: String {
        self == .miles ? "MI" : "KM"
    }

    public func value(meters: Double) -> Double {
        self == .miles ? meters / 1609.344 : meters / 1000
    }
}

public enum PillFormat {
    public static func whole(_ value: Int, locale: Locale) -> String {
        let f = NumberFormatter()
        f.locale = locale
        f.numberStyle = .decimal
        f.maximumFractionDigits = 0
        return f.string(from: NSNumber(value: value)) ?? String(value)
    }

    public static func oneDecimal(_ value: Double, locale: Locale) -> String {
        let f = NumberFormatter()
        f.locale = locale
        f.numberStyle = .decimal
        f.minimumFractionDigits = 1
        f.maximumFractionDigits = 1
        return f.string(from: NSNumber(value: value)) ?? String(format: "%.1f", value)
    }

    public static func steps(_ snapshot: HealthSnapshot, locale: Locale) -> String {
        "\(whole(snapshot.steps, locale: locale)) STEPS"
    }

    public static func energy(_ snapshot: HealthSnapshot, locale: Locale) -> String {
        "\(whole(Int(snapshot.activeEnergyKcal.rounded()), locale: locale)) KCAL"
    }

    public static func distance(_ snapshot: HealthSnapshot, locale: Locale) -> String {
        let unit = DistanceUnit(locale: locale)
        return "\(oneDecimal(unit.value(meters: snapshot.distanceMeters), locale: locale)) \(unit.label)"
    }

    public static func stand(_ snapshot: HealthSnapshot, locale: Locale) -> String {
        "\(whole(snapshot.standHours, locale: locale)) STAND HR"
    }

    public static func pills(for snapshot: HealthSnapshot, locale: Locale = .current) -> [HealthPill] {
        var out = [
            HealthPill(id: "steps", text: steps(snapshot, locale: locale)),
            HealthPill(id: "energy", text: energy(snapshot, locale: locale)),
            HealthPill(id: "distance", text: distance(snapshot, locale: locale))
        ]
        if snapshot.standHours > 0 {
            out.append(HealthPill(id: "stand", text: stand(snapshot, locale: locale)))
        }
        return out
    }
}
