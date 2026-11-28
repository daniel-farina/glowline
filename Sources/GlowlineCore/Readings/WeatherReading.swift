import Foundation

public struct WeatherPlace: Equatable, Sendable {
    public var latitude: Double
    public var longitude: Double
    public var name: String

    public init(latitude: Double, longitude: Double, name: String = "") {
        self.latitude = latitude
        self.longitude = longitude
        self.name = name
    }
}

public struct WeatherConfig: Equatable, Sendable {
    public var place: WeatherPlace?
    public var city: String
    public var fahrenheit: Bool

    public init(place: WeatherPlace? = nil, city: String = "", fahrenheit: Bool = false) {
        self.place = place
        self.city = city.trimmingCharacters(in: .whitespaces)
        self.fahrenheit = fahrenheit
    }

    public var configured: Bool { place != nil || !city.isEmpty }
}

public struct WeatherNow: Equatable, Sendable {
    public var temperature: Double
    public var code: Int
    public var day: Bool
    public var fahrenheit: Bool

    public init(temperature: Double, code: Int, day: Bool, fahrenheit: Bool) {
        self.temperature = temperature
        self.code = code
        self.day = day
        self.fahrenheit = fahrenheit
    }
}

public protocol WeatherTransport: AnyObject {
    func get(_ url: URL, _ done: @escaping (Data?) -> Void)
}

public enum WeatherReading {
    public static let source = "weather"

    public static func condition(_ code: Int, day: Bool) -> (text: String, icon: String) {
        switch code {
        case 0: return ("CLEAR", day ? "☀️" : "🌙")
        case 1, 2: return ("PARTLY CLOUDY", day ? "🌤️" : "☁️")
        case 3: return ("CLOUDY", "☁️")
        case 45, 48: return ("FOG", "🌫️")
        case 51, 53, 55, 56, 57: return ("DRIZZLE", "🌦️")
        case 61, 63, 65, 66, 67, 80, 81, 82: return ("RAIN", "🌧️")
        case 71, 73, 75, 77, 85, 86: return ("SNOW", "🌨️")
        case 95, 96, 99: return ("STORM", "⛈️")
        default: return ("WEATHER", "🌡️")
        }
    }

    public static func forecastURL(_ p: WeatherPlace, fahrenheit: Bool) -> URL? {
        var c = URLComponents(string: "https://api.open-meteo.com/v1/forecast")
        c?.queryItems = [
            URLQueryItem(name: "latitude", value: String(format: "%.2f", p.latitude)),
            URLQueryItem(name: "longitude", value: String(format: "%.2f", p.longitude)),
            URLQueryItem(name: "current", value: "temperature_2m,weather_code,is_day"),
            URLQueryItem(name: "temperature_unit", value: fahrenheit ? "fahrenheit" : "celsius"),
        ]
        return c?.url
    }

    public static func searchURL(city: String) -> URL? {
        var c = URLComponents(string: "https://geocoding-api.open-meteo.com/v1/search")
        c?.queryItems = [
            URLQueryItem(name: "name", value: city),
            URLQueryItem(name: "count", value: "1"),
            URLQueryItem(name: "format", value: "json"),
        ]
        return c?.url
    }

    public static func parseForecast(_ data: Data, fahrenheit: Bool) -> WeatherNow? {
        guard let o = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let cur = o["current"] as? [String: Any],
              let t = (cur["temperature_2m"] as? NSNumber)?.doubleValue,
              let code = (cur["weather_code"] as? NSNumber)?.intValue else { return nil }
        let day = ((cur["is_day"] as? NSNumber)?.intValue ?? 1) != 0
        return WeatherNow(temperature: t, code: code, day: day, fahrenheit: fahrenheit)
    }

    public static func parseSearch(_ data: Data) -> WeatherPlace? {
        guard let o = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let first = (o["results"] as? [[String: Any]])?.first,
              let lat = (first["latitude"] as? NSNumber)?.doubleValue,
              let lon = (first["longitude"] as? NSNumber)?.doubleValue else { return nil }
        return WeatherPlace(latitude: lat, longitude: lon, name: first["name"] as? String ?? "")
    }

    public static func readings(_ w: WeatherNow) -> [Reading] {
        let c = condition(w.code, day: w.day)
        let unit = w.fahrenheit ? "°F" : "°C"
        return [
            Reading(id: "temperature", label: "TEMP", value: w.temperature, text: "\(Int(w.temperature.rounded()))\(unit)", unit: unit, icon: c.icon, nature: .gauge),
            Reading(id: "condition", label: "SKY", value: Double(w.code), text: c.text, icon: c.icon),
        ]
    }
}

public final class WeatherService {
    public static let refreshEvery: TimeInterval = 900
    public static let retryEvery: TimeInterval = 120

    let transport: WeatherTransport
    let lock = NSLock()
    var config = WeatherConfig()
    var resolved: WeatherPlace?
    var latest: WeatherNow?
    var fetchedAt: Date?
    var triedAt: Date?
    var busy = false
    var generation = 0

    public init(transport: WeatherTransport) {
        self.transport = transport
    }

    public func configure(_ c: WeatherConfig) {
        lock.lock()
        defer { lock.unlock() }
        guard c != config else { return }
        config = c
        resolved = c.place
        latest = nil
        fetchedAt = nil
        triedAt = nil
        generation += 1
    }

    public func current(now: Date) -> WeatherNow? {
        lock.lock()
        let cfg = config
        let have = latest
        let due = cfg.configured && !busy
            && (fetchedAt.map { now.timeIntervalSince($0) >= WeatherService.refreshEvery } ?? true)
            && (triedAt.map { now.timeIntervalSince($0) >= WeatherService.retryEvery } ?? true)
        if due {
            busy = true
            triedAt = now
        }
        let gen = generation
        let place = resolved
        lock.unlock()
        if due { fetch(cfg, place, gen, now) }
        return cfg.configured ? have : nil
    }

    func finish(_ gen: Int, _ now: Date, place: WeatherPlace?, weather: WeatherNow?) {
        lock.lock()
        defer { lock.unlock() }
        busy = false
        guard gen == generation else { return }
        if let place { resolved = place }
        if let weather {
            latest = weather
            fetchedAt = now
        }
    }

    func fetch(_ cfg: WeatherConfig, _ place: WeatherPlace?, _ gen: Int, _ now: Date) {
        if let place {
            guard let url = WeatherReading.forecastURL(place, fahrenheit: cfg.fahrenheit) else { return finish(gen, now, place: nil, weather: nil) }
            transport.get(url) { [weak self] data in
                self?.finish(gen, now, place: place, weather: data.flatMap { WeatherReading.parseForecast($0, fahrenheit: cfg.fahrenheit) })
            }
            return
        }
        guard let url = WeatherReading.searchURL(city: cfg.city) else { return finish(gen, now, place: nil, weather: nil) }
        transport.get(url) { [weak self] data in
            guard let self else { return }
            guard let found = data.flatMap({ WeatherReading.parseSearch($0) }) else { return self.finish(gen, now, place: nil, weather: nil) }
            self.fetch(cfg, found, gen, now)
        }
    }
}
