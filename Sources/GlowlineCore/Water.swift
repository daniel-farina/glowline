import Foundation

public enum WaterAmount {
    public static let defaultGlass = 250.0
    public static let minimum = 1.0
    public static let maximum = 5000.0
    public static let minGlass = 50.0
    public static let maxGlass = 2000.0
    public static let ounce = 29.5735
    public static let metric = "water"
    public static let defaultGoal = 2000.0

    public static func parse(_ text: String, glass: Double = defaultGlass) -> Double? {
        let clean = text.lowercased().replacingOccurrences(of: ",", with: ".").trimmingCharacters(in: .whitespaces)
        guard !clean.isEmpty else { return nil }
        let digits = clean.prefix { $0.isNumber || $0 == "." }
        let unit = clean.dropFirst(digits.count).filter { !$0.isWhitespace && $0 != "." }
        let number: Double
        if digits.isEmpty {
            guard unit == "glass" || unit == "aglass" else { return nil }
            number = 1
        } else {
            guard let n = Double(digits), n.isFinite else { return nil }
            number = n
        }
        let ml: Double
        switch unit {
        case "", "ml", "milliliter", "milliliters", "millilitre", "millilitres": ml = number
        case "l", "liter", "liters", "litre", "litres": ml = number * 1000
        case "cl": ml = number * 10
        case "dl": ml = number * 100
        case "oz", "floz", "ounce", "ounces", "fluidounce", "fluidounces": ml = number * ounce
        case "glass", "glasses", "aglass": ml = number * glass
        case "cup", "cups": ml = number * 236.588
        default: return nil
        }
        guard ml >= minimum, ml <= maximum else { return nil }
        return (ml * 10).rounded() / 10
    }

    public static func glass(_ value: Double?) -> Double {
        guard let value, value >= minGlass, value <= maxGlass else { return defaultGlass }
        return value
    }

    public static func describe(_ milliliters: Double) -> String {
        let rounded = (milliliters * 10).rounded() / 10
        return rounded == rounded.rounded() ? "\(Int(rounded)) ml" : "\(rounded) ml"
    }
}

public enum WaterAction: Equatable, Sendable {
    case log(milliliters: Double)
    case glasses(Double)
    case undo
}
