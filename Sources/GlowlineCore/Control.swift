import Foundation

public enum FocusAction: Equatable, Sendable {
    case start(minutes: Double)
    case rest(minutes: Double)
    case pause
    case resume
    case cancel
}

public enum ConfigValue: Equatable, Sendable {
    case text(String)
    case flag(Bool)
    case number(Double)
    case list([String])
    case none
}

public enum Control: Equatable, Sendable {
    case focus(FocusAction)
    case source(id: String, on: Bool)
    case config(key: String, value: ConfigValue)
    case water(WaterAction)

    public static let ops = ["focus", "source", "config", "water"]
    public static let maxMinutes = 24.0 * 60

    public enum Key: String, CaseIterable, Sendable {
        case clockZones, clockTwelveHour, weatherCity, weatherLatitude, weatherLongitude, weatherFahrenheit, waterGlass, waterPresets, iconSet
    }

    public static func parse(_ line: String) throws -> Control? {
        guard let data = line.data(using: .utf8),
              let o = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let op = o["op"] as? String, ops.contains(op) else { return nil }
        func flag(_ key: String) throws -> Bool {
            guard let v = o[key], let n = v as? NSNumber, CFGetTypeID(n) == CFBooleanGetTypeID() else { throw ParseError("\(key) must be true or false") }
            return n.boolValue
        }
        func number(_ v: Any?, _ what: String) throws -> Double {
            guard let n = v as? NSNumber, !(v is String), CFGetTypeID(n) != CFBooleanGetTypeID(), n.doubleValue.isFinite else { throw ParseError("\(what) must be a number") }
            return n.doubleValue
        }
        switch op {
        case "focus":
            guard let action = o["action"] as? String else { throw ParseError("missing action") }
            func minutes(_ fallback: Double) throws -> Double {
                guard let v = o["minutes"], !(v is NSNull) else { return fallback }
                let m = try number(v, "minutes")
                guard m > 0, m <= maxMinutes else { throw ParseError("minutes must be more than 0 and at most \(Int(maxMinutes))") }
                return m
            }
            switch action {
            case "start": return .focus(.start(minutes: try minutes(25)))
            case "rest", "break": return .focus(.rest(minutes: try minutes(5)))
            case "pause": return .focus(.pause)
            case "resume": return .focus(.resume)
            case "cancel", "stop": return .focus(.cancel)
            default: throw ParseError("unknown focus action \"\(action)\", expected one of: start, rest, pause, resume, cancel")
            }
        case "source":
            guard let id = o["id"] as? String, !id.isEmpty else { throw ParseError("missing id") }
            return .source(id: id, on: try flag("on"))
        case "water":
            if let action = o["action"] as? String {
                guard action == "undo" else { throw ParseError("unknown water action \"\(action)\", expected undo, or give ml or glasses") }
                return .water(.undo)
            }
            if let v = o["glasses"], !(v is NSNull) {
                let n = try number(v, "glasses")
                guard n > 0, n <= 20 else { throw ParseError("glasses must be more than 0 and at most 20") }
                return .water(.glasses(n))
            }
            let ml = try number(o["ml"], "ml")
            guard ml >= WaterAmount.minimum, ml <= WaterAmount.maximum else {
                throw ParseError("ml must be between \(Int(WaterAmount.minimum)) and \(Int(WaterAmount.maximum))")
            }
            return .water(.log(milliliters: ml))
        default:
            guard let name = o["key"] as? String, let key = Key(rawValue: name) else {
                throw ParseError("unknown key, expected one of: \(Key.allCases.map(\.rawValue).joined(separator: ", "))")
            }
            let v = o["value"]
            if v == nil || v is NSNull { return .config(key: name, value: .none) }
            switch key {
            case .clockZones:
                guard let list = v as? [String] else { throw ParseError("clockZones must be a list of strings") }
                let clean = list.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
                if let bad = clean.first(where: { ClockZone($0) == nil }) { throw ParseError("unknown time zone \"\(bad)\", use a name like Asia/Tokyo or LABEL=Asia/Tokyo") }
                guard clean.count <= 8 else { throw ParseError("at most 8 time zones") }
                return .config(key: name, value: .list(clean))
            case .clockTwelveHour, .weatherFahrenheit:
                return .config(key: name, value: .flag(try flag("value")))
            case .weatherCity:
                guard let s = v as? String else { throw ParseError("weatherCity must be text") }
                let city = String(s.trimmingCharacters(in: .whitespaces).prefix(80))
                return .config(key: name, value: city.isEmpty ? .none : .text(city))
            case .iconSet:
                guard let s = v as? String, IconSet(rawValue: s) != nil else {
                    throw ParseError("iconSet must be one of: \(IconSet.allCases.map(\.rawValue).joined(separator: ", "))")
                }
                return .config(key: name, value: .text(s))
            case .waterGlass:
                let n = try number(v, name)
                guard n >= WaterAmount.minGlass, n <= WaterAmount.maxGlass else {
                    throw ParseError("waterGlass must be between \(Int(WaterAmount.minGlass)) and \(Int(WaterAmount.maxGlass)) ml")
                }
                return .config(key: name, value: .number(n))
            case .waterPresets:
                if let list = v as? [String] {
                    let clean = list.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
                    if clean.isEmpty { return .config(key: name, value: .none) }
                    guard WaterPreset.parseList(clean.joined(separator: ",")) != nil else {
                        throw ParseError("waterPresets must be amounts like 100,250,500 or Name=Amount like Sip=100ml,Bottle=500ml")
                    }
                    return .config(key: name, value: .list(clean))
                }
                guard let s = v as? String else { throw ParseError("waterPresets must be text or a list of strings") }
                let trimmed = s.trimmingCharacters(in: .whitespaces)
                if trimmed.isEmpty { return .config(key: name, value: .none) }
                guard WaterPreset.parseList(trimmed) != nil else {
                    throw ParseError("waterPresets must be amounts like 100,250,500 or Name=Amount like Sip=100ml,Bottle=500ml")
                }
                return .config(key: name, value: .text(trimmed))
            case .weatherLatitude, .weatherLongitude:
                let n = try number(v, name)
                let limit = key == .weatherLatitude ? 90.0 : 180.0
                guard abs(n) <= limit else { throw ParseError("\(name) must be between -\(Int(limit)) and \(Int(limit))") }
                return .config(key: name, value: .number(n))
            }
        }
    }

    public var line: String {
        var o: [String: Any] = [:]
        switch self {
        case let .focus(action):
            o["op"] = "focus"
            switch action {
            case let .start(minutes):
                o["action"] = "start"
                o["minutes"] = minutes
            case let .rest(minutes):
                o["action"] = "rest"
                o["minutes"] = minutes
            case .pause: o["action"] = "pause"
            case .resume: o["action"] = "resume"
            case .cancel: o["action"] = "cancel"
            }
        case let .source(id, on):
            o = ["op": "source", "id": id, "on": on]
        case let .water(action):
            o["op"] = "water"
            switch action {
            case let .log(milliliters): o["ml"] = milliliters
            case let .glasses(n): o["glasses"] = n
            case .undo: o["action"] = "undo"
            }
        case let .config(key, value):
            o = ["op": "config", "key": key]
            switch value {
            case let .text(s): o["value"] = s
            case let .flag(b): o["value"] = b
            case let .number(n): o["value"] = n
            case let .list(l): o["value"] = l
            case .none: o["value"] = NSNull()
            }
        }
        return encode(o)
    }
}
