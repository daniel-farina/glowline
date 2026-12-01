import Foundation

public struct WaterPreset: Codable, Equatable, Identifiable, Sendable {
    public var id: String
    public var label: String
    public var milliliters: Double
    public var symbol: String

    public static let maxCount = 12

    public init(id: String, label: String, milliliters: Double, symbol: String) {
        self.id = id
        self.label = label
        self.milliliters = milliliters
        self.symbol = symbol
    }

    public static func symbol(for milliliters: Double) -> String {
        if milliliters <= 150 { return "drop" }
        if milliliters <= 300 { return "cup.and.saucer.fill" }
        if milliliters <= 420 { return "mug.fill" }
        return "waterbottle.fill"
    }

    public static func defaults(locale: Locale = WaterUnit.locale()) -> [WaterPreset] {
        if locale.measurementSystem == .us {
            return [
                WaterPreset(id: "sip", label: "Sip", milliliters: 118.3, symbol: "drop"),
                WaterPreset(id: "cup", label: "Cup", milliliters: 236.6, symbol: "cup.and.saucer.fill"),
                WaterPreset(id: "bottle", label: "Bottle", milliliters: 473.2, symbol: "waterbottle.fill"),
                WaterPreset(id: "large", label: "Large", milliliters: 709.8, symbol: "waterbottle.fill"),
                WaterPreset(id: "quart", label: "Quart", milliliters: 946.4, symbol: "waterbottle.fill"),
                WaterPreset(id: "big-bottle", label: "Big bottle", milliliters: 1478.7, symbol: "waterbottle.fill"),
            ]
        }
        return [
            WaterPreset(id: "sip", label: "Sip", milliliters: 100, symbol: "drop"),
            WaterPreset(id: "cup", label: "Cup", milliliters: 250, symbol: "cup.and.saucer.fill"),
            WaterPreset(id: "glass", label: "Glass", milliliters: 350, symbol: "mug.fill"),
            WaterPreset(id: "small-bottle", label: "Small bottle", milliliters: 500, symbol: "waterbottle.fill"),
            WaterPreset(id: "1l-bottle", label: "1 L bottle", milliliters: 1000, symbol: "waterbottle.fill"),
            WaterPreset(id: "1.5l-bottle", label: "1.5 L bottle", milliliters: 1500, symbol: "waterbottle.fill"),
        ]
    }

    public static func parseList(_ text: String, locale: Locale = .current) -> [WaterPreset]? {
        let parts = text.split(separator: ",", omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: .whitespaces) }
        guard !parts.isEmpty, parts.count <= maxCount else { return nil }
        var out: [WaterPreset] = []
        var used: Set<String> = []
        for (index, item) in parts.enumerated() {
            guard !item.isEmpty else { return nil }
            let label: String
            let amountText: String
            if let eq = item.firstIndex(of: "=") {
                let rawLabel = item[..<eq].trimmingCharacters(in: .whitespaces)
                let rawAmount = item[item.index(after: eq)...].trimmingCharacters(in: .whitespaces)
                guard !rawLabel.isEmpty, !rawAmount.isEmpty else { return nil }
                label = String(rawLabel.prefix(24))
                amountText = rawAmount
            } else {
                label = ""
                amountText = item
            }
            guard let ml = WaterAmount.parse(amountText) else { return nil }
            let finalLabel = label.isEmpty ? WaterAmount.short(ml, locale: locale) : label
            let base = finalLabel.lowercased().map { $0.isLetter || $0.isNumber ? $0 : "-" }
            let slug = String(base).trimmingCharacters(in: CharacterSet(charactersIn: "-"))
            var id = slug.isEmpty ? "preset-\(index)" : slug
            if used.contains(id) { id = "\(id)-\(index)" }
            used.insert(id)
            out.append(WaterPreset(id: id, label: finalLabel, milliliters: ml, symbol: symbol(for: ml)))
        }
        return out
    }
}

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
            let named = [
                "glass", "aglass", "cup", "acup", "sip", "asip",
                "bottle", "abottle", "smallbottle", "asmallbottle",
                "largebottle", "alargebottle", "bigbottle", "abigbottle",
            ]
            guard named.contains(unit) else { return nil }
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
        case "cup", "cups", "acup": ml = number * 236.588
        case "sip", "sips", "asip": ml = number * 100
        case "bottle", "bottles", "abottle", "smallbottle", "smallbottles", "asmallbottle": ml = number * 500
        case "largebottle", "largebottles", "alargebottle", "bigbottle", "bigbottles", "abigbottle": ml = number * 1500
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

    public static func short(_ milliliters: Double, locale: Locale = WaterUnit.locale()) -> String {
        if locale.measurementSystem == .us {
            let oz = milliliters / ounce
            if oz <= 0 { return "0 oz" }
            if oz >= 0.95 { return "\(Int(oz.rounded())) oz" }
            return String(format: "%.1f oz", oz)
        }
        if milliliters >= 1000 {
            let liters = milliliters / 1000
            if abs(liters - liters.rounded()) < 0.005 { return "\(Int(liters.rounded())) L" }
            let tenths = (liters * 10).rounded()
            if abs(liters * 10 - tenths) < 0.05 { return String(format: "%.1f L", tenths / 10) }
            return String(format: "%.2f L", liters)
        }
        if milliliters >= 500 {
            let tenths = (milliliters / 100).rounded()
            if abs(milliliters - tenths * 100) < 0.5 {
                return String(format: "%.1f L", tenths / 10)
            }
        }
        let rounded = (milliliters * 10).rounded() / 10
        return rounded == rounded.rounded() ? "\(Int(rounded)) ml" : "\(rounded) ml"
    }
}

public enum WaterAction: Equatable, Sendable {
    case log(milliliters: Double)
    case glasses(Double)
    case undo
}
