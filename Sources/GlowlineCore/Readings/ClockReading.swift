import Foundation

public struct ClockZone: Equatable, Sendable {
    public var label: String
    public var zone: TimeZone

    public init(label: String, zone: TimeZone) {
        self.label = label
        self.zone = zone
    }

    public init?(_ entry: String) {
        let parts = entry.split(separator: "=", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) }
        guard let id = parts.last, !id.isEmpty, let tz = TimeZone(identifier: id) ?? TimeZone(abbreviation: id.uppercased()) else { return nil }
        let name = parts.count == 2 && !parts[0].isEmpty ? parts[0] : (id.split(separator: "/").last.map(String.init) ?? id)
        self.label = name.replacingOccurrences(of: "_", with: " ").uppercased()
        self.zone = tz
    }
}

public enum ClockReading {
    public static let source = "clock"

    public static func zones(_ entries: [String]) -> [ClockZone] {
        entries.compactMap { ClockZone($0) }
    }

    public static func readings(_ zones: [ClockZone], now: Date, twelveHour: Bool = false, home: TimeZone = .current) -> [Reading] {
        var used: [String: Int] = [:]
        return zones.map { z in
            let f = DateFormatter()
            f.locale = Locale(identifier: "en_US_POSIX")
            f.timeZone = z.zone
            f.dateFormat = twelveHour ? "h:mm a" : "HH:mm"
            var cal = Calendar(identifier: .gregorian)
            cal.timeZone = z.zone
            let c = cal.dateComponents([.hour, .minute], from: now)
            var homeCal = Calendar(identifier: .gregorian)
            homeCal.timeZone = home
            let there = cal.dateComponents([.year, .month, .day], from: now)
            let here = homeCal.dateComponents([.year, .month, .day], from: now)
            let a = (there.year ?? 0, there.month ?? 0, there.day ?? 0)
            let b = (here.year ?? 0, here.month ?? 0, here.day ?? 0)
            let shift = a == b ? "" : (a > b ? " +1" : " -1")
            let hour = c.hour ?? 0
            let slug = z.label.lowercased().replacingOccurrences(of: " ", with: "-")
            let n = used[slug, default: 0]
            used[slug] = n + 1
            return Reading(id: "clock." + (n == 0 ? slug : "\(slug)\(n + 1)"), label: z.label,
                           value: Double(hour * 60 + (c.minute ?? 0)), text: f.string(from: now) + shift,
                           icon: hour >= 6 && hour < 18 ? "☀️" : "🌙")
        }
    }
}
