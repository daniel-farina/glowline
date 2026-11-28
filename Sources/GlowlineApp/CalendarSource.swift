import EventKit
import Foundation
import GlowlineCore

final class CalendarSource {
    enum Access {
        case allowed, undecided, denied
    }

    private let store = EKEventStore()
    private var observer: NSObjectProtocol?

    init(changed: @escaping () -> Void) {
        observer = NotificationCenter.default.addObserver(forName: .EKEventStoreChanged, object: store, queue: .main) { _ in changed() }
    }

    deinit {
        if let observer { NotificationCenter.default.removeObserver(observer) }
    }

    static var access: Access {
        let s = EKEventStore.authorizationStatus(for: .event)
        if s == .notDetermined { return .undecided }
        if #available(macOS 14.0, *) {
            return s == .fullAccess ? .allowed : .denied
        }
        return s.rawValue == 3 ? .allowed : .denied
    }

    func request(_ done: @escaping () -> Void) {
        if #available(macOS 14.0, *) {
            store.requestFullAccessToEvents { _, _ in DispatchQueue.main.async(execute: done) }
        } else {
            store.requestAccess(to: .event) { _, _ in DispatchQueue.main.async(execute: done) }
        }
    }

    func events(now: Date) -> [CalendarEvent] {
        guard CalendarSource.access == .allowed else { return [] }
        let end = Calendar.current.startOfDay(for: now).addingTimeInterval(86400)
        let from = now.addingTimeInterval(-CalendarPill.linger)
        guard from < end else { return [] }
        let p = store.predicateForEvents(withStart: from, end: end, calendars: nil)
        return store.events(matching: p).map { CalendarEvent(title: $0.title ?? "", start: $0.startDate, allDay: $0.isAllDay) }
    }
}
