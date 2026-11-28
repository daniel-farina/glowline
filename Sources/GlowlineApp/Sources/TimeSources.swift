import Foundation
import GlowlineCore

final class FocusTimerSource: BuiltInReadingSource {
    static let stateKey = "focusTimerState"

    let sourceID = "focus"
    let title = "Focus timer"
    let summary = "A countdown you start for focused work, with breaks"
    let interval: TimeInterval = 1
    let defaultEnabled = true
    var onEvent: ((FocusTimer.Event) -> Void)?
    private let defaults: UserDefaults
    private(set) var timer: FocusTimer

    init(defaults: UserDefaults) {
        self.defaults = defaults
        if let d = defaults.data(forKey: FocusTimerSource.stateKey), let t = try? JSONDecoder().decode(FocusTimer.self, from: d) {
            timer = t
        } else {
            timer = FocusTimer()
        }
    }

    func start(minutes: Double = 25, now: Date = Date()) { change { $0.start(minutes: minutes, now: now) } }
    func rest(minutes: Double = 5, now: Date = Date()) { change { $0.rest(minutes: minutes, now: now) } }
    func pause(now: Date = Date()) { change { $0.pause(now: now) } }
    func resume(now: Date = Date()) { change { $0.resume(now: now) } }
    func cancel() { change { $0.cancel() } }

    func read() -> [Reading] {
        let now = Date()
        var event: FocusTimer.Event?
        change { event = $0.tick(now: now) }
        if let event { onEvent?(event) }
        return timer.readings(now: now)
    }

    private func change(_ f: (inout FocusTimer) -> Void) {
        let before = timer
        f(&timer)
        guard timer != before else { return }
        if let d = try? JSONEncoder().encode(timer) { defaults.set(d, forKey: FocusTimerSource.stateKey) }
    }
}

final class ClockSource: BuiltInReadingSource {
    static let zonesKey = "clockZones"
    static let twelveHourKey = "clockTwelveHour"

    let sourceID = ClockReading.source
    let title = "World clock"
    let summary = "The time in other time zones you list"
    let interval: TimeInterval = 15
    let defaultEnabled = false
    private let defaults: UserDefaults

    init(defaults: UserDefaults) {
        self.defaults = defaults
    }

    func read() -> [Reading] {
        let zones = ClockReading.zones(defaults.stringArray(forKey: ClockSource.zonesKey) ?? [])
        return ClockReading.readings(zones, now: Date(), twelveHour: defaults.bool(forKey: ClockSource.twelveHourKey))
    }
}

final class URLSessionWeatherTransport: WeatherTransport {
    private let session: URLSession = {
        let c = URLSessionConfiguration.ephemeral
        c.timeoutIntervalForRequest = 15
        c.httpAdditionalHeaders = ["User-Agent": "Glowline"]
        return URLSession(configuration: c)
    }()

    func get(_ url: URL, _ done: @escaping (Data?) -> Void) {
        session.dataTask(with: url) { data, response, _ in
            let ok = (response as? HTTPURLResponse)?.statusCode == 200
            done(ok ? data : nil)
        }.resume()
    }
}

final class WeatherSource: BuiltInReadingSource {
    static let cityKey = "weatherCity"
    static let latitudeKey = "weatherLatitude"
    static let longitudeKey = "weatherLongitude"
    static let fahrenheitKey = "weatherFahrenheit"

    let sourceID = WeatherReading.source
    let title = "Weather"
    let summary = "Current temperature and sky for a place you type in, from Open-Meteo"
    let interval: TimeInterval = 60
    let defaultEnabled = false
    private let defaults: UserDefaults
    private let service = WeatherService(transport: URLSessionWeatherTransport())

    init(defaults: UserDefaults) {
        self.defaults = defaults
    }

    var config: WeatherConfig {
        var place: WeatherPlace?
        if defaults.object(forKey: WeatherSource.latitudeKey) != nil, defaults.object(forKey: WeatherSource.longitudeKey) != nil {
            place = WeatherPlace(latitude: defaults.double(forKey: WeatherSource.latitudeKey), longitude: defaults.double(forKey: WeatherSource.longitudeKey))
        }
        return WeatherConfig(place: place, city: defaults.string(forKey: WeatherSource.cityKey) ?? "", fahrenheit: defaults.bool(forKey: WeatherSource.fahrenheitKey))
    }

    func read() -> [Reading] {
        service.configure(config)
        return service.current(now: Date()).map(WeatherReading.readings) ?? []
    }
}
