import Foundation

public struct CalendarEvent: Equatable {
    public let title: String
    public let start: Date
    public let allDay: Bool

    public init(title: String, start: Date, allDay: Bool) {
        self.title = title
        self.start = start
        self.allDay = allDay
    }
}

public enum CalendarPill {
    public static let source = "calendar"
    public static let id = "next"
    public static let soon: TimeInterval = 300
    public static let linger: TimeInterval = 300
    public static let maxTitle = 36

    public static func next(_ events: [CalendarEvent], now: Date, calendar: Calendar = .current) -> (text: String, kind: Kind)? {
        let dayEnd = calendar.startOfDay(for: now).addingTimeInterval(86400)
        let live = events
            .filter { !$0.allDay && $0.start < dayEnd && now < $0.start.addingTimeInterval(linger) }
            .sorted { $0.start < $1.start }
        guard let e = live.last(where: { $0.start <= now }) ?? live.first else { return nil }
        let raw = e.title.trimmingCharacters(in: .whitespacesAndNewlines)
        let title = raw.isEmpty ? "EVENT" : (raw.count > maxTitle ? String(raw.prefix(maxTitle - 1)) + "…" : raw)
        let left = e.start.timeIntervalSince(now)
        if left <= 0 { return ("\(title) NOW", .needs) }
        let minutes = Int((left / 60).rounded(.up))
        let when = minutes < 60 ? "\(minutes) MIN" : (minutes % 60 == 0 ? "\(minutes / 60) H" : "\(minutes / 60) H \(minutes % 60) MIN")
        return ("\(title) IN \(when)", left <= soon ? .needs : .info)
    }
}
