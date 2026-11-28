import XCTest
@testable import GlowlineCore

final class FakeWeatherTransport: WeatherTransport {
    var replies: [String: Data] = [:]
    var asked: [URL] = []

    func get(_ url: URL, _ done: @escaping (Data?) -> Void) {
        asked.append(url)
        done(replies.first { url.absoluteString.contains($0.key) }?.value)
    }
}

final class ReadingSourcesTests: XCTestCase {
    let t0 = Date(timeIntervalSince1970: 1_700_000_000)

    func testFormats() {
        XCTAssertEqual(ReadingFormat.percent(41.6), "42%")
        XCTAssertEqual(ReadingFormat.bytes(2_054_000_000_000), "2.1 TB")
        XCTAssertEqual(ReadingFormat.bytes(512_000_000_000), "512 GB")
        XCTAssertEqual(ReadingFormat.bytes(42_300_000_000), "42.3 GB")
        XCTAssertEqual(ReadingFormat.bytes(300_000_000), "300 MB")
        XCTAssertEqual(ReadingFormat.countdown(1122), "18:42")
        XCTAssertEqual(ReadingFormat.countdown(0.2), "00:01")
        XCTAssertEqual(ReadingFormat.countdown(3725), "1:02:05")
        XCTAssertEqual(ReadingFormat.countdown(-5), "00:00")
    }

    func testBatteryPercentAndReading() {
        XCTAssertEqual(BatteryReading.percent(current: 41, capacity: 100), 41)
        XCTAssertEqual(BatteryReading.percent(current: 2500, capacity: 5000), 50)
        XCTAssertNil(BatteryReading.percent(current: 10, capacity: 0))
        XCTAssertEqual(BatteryReading.percent(current: 120, capacity: 100), 100)
        let low = BatteryReading.reading(BatteryState(percent: 12, charging: false, plugged: false))
        XCTAssertEqual(low.text, "12%")
        XCTAssertEqual(low.icon, "🪫")
        XCTAssertEqual(low.label, "BATTERY")
        XCTAssertEqual(low.value, 12)
        let charging = BatteryReading.reading(BatteryState(percent: 12, charging: true, plugged: true))
        XCTAssertEqual(charging.icon, "⚡")
        XCTAssertEqual(charging.label, "CHARGING")
        XCTAssertEqual(BatteryReading.reading(BatteryState(percent: 100, charging: false, plugged: true)).label, "PLUGGED")
    }

    func testAccessoryBatteriesGetStableIdsAndNoDeviceNames() {
        XCTAssertEqual(AccessoryBattery.sort(product: "Someone's Magic Keyboard"), .keyboard)
        XCTAssertEqual(AccessoryBattery.sort(product: "Magic Trackpad"), .trackpad)
        XCTAssertEqual(AccessoryBattery.sort(product: "Magic Mouse"), .mouse)
        XCTAssertEqual(AccessoryBattery.sort(product: ""), .other)
        let r = BatteryReading.readings([AccessoryBattery(sort: .keyboard, percent: 80), AccessoryBattery(sort: .mouse, percent: 30), AccessoryBattery(sort: .mouse, percent: 55)])
        XCTAssertEqual(r.map(\.id), ["battery.keyboard", "battery.mouse", "battery.mouse2"])
        XCTAssertEqual(r.map(\.label), ["KEYBOARD", "MOUSE", "MOUSE"])
        XCTAssertEqual(r[1].text, "30%")
    }

    func testCpuPercentFromTickDeltas() {
        let a = CPUTicks(user: 100, system: 50, idle: 850, nice: 0)
        let b = CPUTicks(user: 150, system: 75, idle: 875, nice: 0)
        XCTAssertEqual(SystemReading.cpuPercent(from: a, to: b) ?? -1, 75, accuracy: 0.001)
        XCTAssertNil(SystemReading.cpuPercent(from: b, to: b))
        XCTAssertNil(SystemReading.cpuPercent(from: b, to: a))
    }

    func testMemoryPercentAndPressure() {
        let m = MemoryPages(active: 1000, wired: 500, compressed: 500, pageSize: 4096, physical: 4096 * 8000)
        XCTAssertEqual(SystemReading.memoryPercent(m) ?? -1, 25, accuracy: 0.001)
        XCTAssertNil(SystemReading.memoryPercent(MemoryPages(active: 1, wired: 1, compressed: 1, pageSize: 4096, physical: 0)))
        XCTAssertEqual(MemoryPressure(level: 1), .normal)
        XCTAssertEqual(MemoryPressure(level: 2), .warning)
        XCTAssertEqual(MemoryPressure(level: 4), .critical)
        XCTAssertEqual(MemoryPressure(level: 0), .normal)
    }

    func testSystemReadings() {
        let s = SystemState(cpu: 37.4, memoryUsed: 81.2, pressure: .warning, diskFree: 42_300_000_000, diskTotal: 500_000_000_000, thermal: .serious)
        let r = Dictionary(uniqueKeysWithValues: SystemReading.readings(s).map { ($0.id, $0) })
        XCTAssertEqual(r["cpu"]?.text, "37%")
        XCTAssertEqual(r["memory"]?.text, "81%")
        XCTAssertEqual(r["memory"]?.icon, "⚠️")
        XCTAssertEqual(r["pressure"]?.text, "WARNING")
        XCTAssertEqual(r["pressure"]?.value, 1)
        XCTAssertEqual(r["disk"]?.text, "42.3 GB")
        XCTAssertEqual(r["disk"]?.value ?? 0, 42.3, accuracy: 0.001)
        XCTAssertEqual(r["thermal"]?.text, "SERIOUS")
        XCTAssertEqual(r["thermal"]?.value, 2)
        let bare = SystemReading.readings(SystemState(cpu: nil, memoryUsed: nil, pressure: .normal, diskFree: nil, diskTotal: nil, thermal: .nominal))
        XCTAssertEqual(bare.map(\.id), ["pressure", "thermal"])
    }

    func testNetworkLinkAndTunnel() {
        XCTAssertEqual(NetworkReading.link(online: false, wifi: true, wired: false, cellular: false, expensive: false), .none)
        XCTAssertEqual(NetworkReading.link(online: true, wifi: true, wired: false, cellular: false, expensive: false), .wifi)
        XCTAssertEqual(NetworkReading.link(online: true, wifi: true, wired: false, cellular: false, expensive: true), .hotspot)
        XCTAssertEqual(NetworkReading.link(online: true, wifi: true, wired: true, cellular: false, expensive: false), .wired)
        XCTAssertEqual(NetworkReading.link(online: true, wifi: false, wired: false, cellular: true, expensive: true), .cellular)
        XCTAssertEqual(NetworkReading.link(online: true, wifi: false, wired: false, cellular: false, expensive: false), .other)
        XCTAssertFalse(NetworkReading.tunnelUp([NetworkInterface(name: "en0", up: true, hasIPv4: true), NetworkInterface(name: "utun0", up: true, hasIPv4: false)]))
        XCTAssertTrue(NetworkReading.tunnelUp([NetworkInterface(name: "utun4", up: true, hasIPv4: true)]))
        XCTAssertFalse(NetworkReading.tunnelUp([NetworkInterface(name: "utun4", up: false, hasIPv4: true)]))
        XCTAssertTrue(NetworkReading.tunnelUp([NetworkInterface(name: "ipsec0", up: true, hasIPv4: true)]))
    }

    func testNetworkReadingsCarryNoNamesOrAddresses() {
        let r = NetworkReading.readings(NetworkState(online: true, link: .wifi, tunnel: true))
        XCTAssertEqual(r.map(\.id), ["online", "vpn"])
        XCTAssertEqual(r.map(\.text), ["WI-FI", "ON"])
        XCTAssertEqual(r[0].pill(source: "network", zone: .right).body, "WI-FI")
        XCTAssertEqual(r[1].pill(source: "network", zone: .right).body, "VPN ON")
        XCTAssertEqual(r[1].nature, .state)
        let off = NetworkReading.readings(NetworkState(online: false, link: .none, tunnel: false))
        XCTAssertEqual(off.map(\.text), ["OFFLINE", "OFF"])
        XCTAssertEqual(off[0].pill(source: "network", zone: .right).body, "OFFLINE")
        XCTAssertEqual(off[1].pill(source: "network", zone: .right).body, "VPN OFF")
        XCTAssertEqual(off[0].value, 0)
    }

    func testStateRulesMatchByStateNameAndWireRoundTrip() throws {
        let wire = #"{"op":"pill","source":"custom","id":"vpn","value":0,"label":"VPN","nature":"state","states":["OFF","ON"]}"#
        let parsed = try Command.parse(wire)
        guard case let .data(d) = parsed else { return XCTFail("expected data pill") }
        XCTAssertEqual(d.nature, .state)
        XCTAssertEqual(d.states, ["OFF", "ON"])
        XCTAssertEqual(d.stateName, "OFF")
        XCTAssertEqual(d.body, "VPN OFF")
        let round = try Command.parse(parsed.line)
        XCTAssertEqual(round, parsed)

        let store = Store()
        store.apply(parsed, now: t0)
        var set = RuleSet()
        set.rules = [Rule(id: "vpn-off", name: "VPN off", source: "custom", metric: "vpn", state: "off", action: .restyle, setKind: .needs, template: "{label} {state}!")]
        let shown = Engine(set).present(store.snapshot().pills)
        XCTAssertEqual(shown.first?.kind, .needs)
        XCTAssertEqual(shown.first?.body, "VPN OFF!")
    }

    func testFocusTimerRunsPausesAndFinishes() {
        var t = FocusTimer()
        XCTAssertTrue(t.readings(now: t0).isEmpty)
        t.start(minutes: 25, now: t0)
        XCTAssertEqual(t.phase, .focus)
        let r = t.readings(now: t0.addingTimeInterval(378))[0]
        XCTAssertEqual(r.label, "FOCUS")
        XCTAssertEqual(r.text, "18:42")
        XCTAssertEqual(r.goal, 1500)
        t.pause(now: t0.addingTimeInterval(600))
        XCTAssertTrue(t.paused)
        XCTAssertEqual(t.remaining(now: t0.addingTimeInterval(5000)), 900)
        XCTAssertNil(t.tick(now: t0.addingTimeInterval(5000)))
        XCTAssertEqual(t.readings(now: t0.addingTimeInterval(5000))[0].label, "FOCUS PAUSED")
        t.resume(now: t0.addingTimeInterval(5000))
        XCTAssertFalse(t.paused)
        XCTAssertNil(t.tick(now: t0.addingTimeInterval(5899)))
        XCTAssertEqual(t.tick(now: t0.addingTimeInterval(5900)), .focusFinished)
        XCTAssertEqual(t.phase, .idle)
        XCTAssertEqual(t.completed, 1)
        XCTAssertNil(t.tick(now: t0.addingTimeInterval(6000)))
    }

    func testFocusTimerBreakCancelAndCoding() throws {
        var t = FocusTimer()
        t.rest(minutes: 5, now: t0)
        XCTAssertEqual(t.readings(now: t0)[0].label, "BREAK")
        XCTAssertEqual(t.readings(now: t0)[0].text, "05:00")
        let copy = try JSONDecoder().decode(FocusTimer.self, from: JSONEncoder().encode(t))
        XCTAssertEqual(copy, t)
        XCTAssertEqual(t.tick(now: t0.addingTimeInterval(300)), .restFinished)
        XCTAssertEqual(t.completed, 0)
        t.start(minutes: 10, now: t0)
        t.cancel()
        XCTAssertFalse(t.running)
        t.pause(now: t0)
        t.resume(now: t0)
        XCTAssertFalse(t.running)
    }

    func testClockZonesParseAndFormat() {
        let zones = ClockReading.zones(["Asia/Tokyo", "HQ=America/New_York", "America/Los_Angeles", "Nowhere/Nope", ""])
        XCTAssertEqual(zones.map(\.label), ["TOKYO", "HQ", "LOS ANGELES"])
        let home = TimeZone(identifier: "UTC")!
        let noon = Date(timeIntervalSince1970: 1_700_049_600)
        let r = ClockReading.readings(zones, now: noon, home: home)
        XCTAssertEqual(r.map(\.id), ["clock.tokyo", "clock.hq", "clock.los-angeles"])
        XCTAssertEqual(r[0].text, "21:00")
        XCTAssertEqual(r[0].icon, "🌙")
        XCTAssertEqual(r[1].text, "07:00")
        XCTAssertEqual(r[1].icon, "☀️")
        XCTAssertEqual(r[2].text, "04:00")
        let late = ClockReading.readings(zones, now: noon.addingTimeInterval(4 * 3600), twelveHour: true, home: home)
        XCTAssertEqual(late[0].text, "1:00 AM +1")
        XCTAssertEqual(late[1].text, "11:00 AM")
        let early = ClockReading.readings(zones, now: noon.addingTimeInterval(-9 * 3600), home: home)
        XCTAssertEqual(early[2].text, "19:00 -1")
        let twice = ClockReading.readings(ClockReading.zones(["Asia/Tokyo", "Asia/Tokyo"]), now: noon, home: home)
        XCTAssertEqual(twice.map(\.id), ["clock.tokyo", "clock.tokyo2"])
    }

    func testWeatherParsingAndReadings() {
        let body = Data(#"{"current":{"temperature_2m":21.6,"weather_code":61,"is_day":1}}"#.utf8)
        let w = WeatherReading.parseForecast(body, fahrenheit: false)
        XCTAssertEqual(w, WeatherNow(temperature: 21.6, code: 61, day: true, fahrenheit: false))
        let r = WeatherReading.readings(w!)
        XCTAssertEqual(r.map(\.text), ["22°C", "RAIN"])
        XCTAssertEqual(r[0].icon, "🌧️")
        XCTAssertNil(WeatherReading.parseForecast(Data("{}".utf8), fahrenheit: false))
        XCTAssertNil(WeatherReading.parseForecast(Data("nope".utf8), fahrenheit: false))
        XCTAssertEqual(WeatherReading.condition(0, day: false).icon, "🌙")
        XCTAssertEqual(WeatherReading.condition(999, day: true).text, "WEATHER")
        XCTAssertEqual(WeatherReading.readings(WeatherNow(temperature: 71.4, code: 0, day: true, fahrenheit: true))[0].text, "71°F")
        let place = WeatherReading.parseSearch(Data(#"{"results":[{"name":"Springfield","latitude":10.5,"longitude":-20.25}]}"#.utf8))
        XCTAssertEqual(place, WeatherPlace(latitude: 10.5, longitude: -20.25, name: "Springfield"))
        XCTAssertNil(WeatherReading.parseSearch(Data(#"{"results":[]}"#.utf8)))
    }

    func testWeatherUrlsRoundCoordinatesAndPickUnits() {
        let u = WeatherReading.forecastURL(WeatherPlace(latitude: 10.123456, longitude: -20.987654), fahrenheit: true)!.absoluteString
        XCTAssertTrue(u.hasPrefix("https://api.open-meteo.com/v1/forecast?"))
        XCTAssertTrue(u.contains("latitude=10.12"))
        XCTAssertTrue(u.contains("longitude=-20.99"))
        XCTAssertFalse(u.contains("10.123"))
        XCTAssertTrue(u.contains("temperature_unit=fahrenheit"))
        let s = WeatherReading.searchURL(city: "Spring Field")!.absoluteString
        XCTAssertTrue(s.hasPrefix("https://geocoding-api.open-meteo.com/v1/search?name=Spring%20Field"))
    }

    func testWeatherServiceCachesAndRefetchesAfterFifteenMinutes() {
        let net = FakeWeatherTransport()
        net.replies["forecast"] = Data(#"{"current":{"temperature_2m":5,"weather_code":3,"is_day":0}}"#.utf8)
        let s = WeatherService(transport: net)
        XCTAssertNil(s.current(now: t0))
        XCTAssertTrue(net.asked.isEmpty)
        s.configure(WeatherConfig(place: WeatherPlace(latitude: 1, longitude: 2)))
        XCTAssertEqual(s.current(now: t0)?.temperature, nil)
        XCTAssertEqual(net.asked.count, 1)
        XCTAssertEqual(s.current(now: t0.addingTimeInterval(60))?.temperature, 5)
        XCTAssertEqual(s.current(now: t0.addingTimeInterval(899))?.code, 3)
        XCTAssertEqual(net.asked.count, 1)
        net.replies["forecast"] = Data(#"{"current":{"temperature_2m":9,"weather_code":0,"is_day":1}}"#.utf8)
        _ = s.current(now: t0.addingTimeInterval(900))
        XCTAssertEqual(net.asked.count, 2)
        XCTAssertEqual(s.current(now: t0.addingTimeInterval(901))?.temperature, 9)
    }

    func testWeatherServiceLooksUpACityOnceAndBacksOffOnFailure() {
        let net = FakeWeatherTransport()
        let s = WeatherService(transport: net)
        s.configure(WeatherConfig(city: " Springfield "))
        XCTAssertNil(s.current(now: t0))
        XCTAssertEqual(net.asked.count, 1)
        XCTAssertNil(s.current(now: t0.addingTimeInterval(30)))
        XCTAssertEqual(net.asked.count, 1)
        net.replies["search"] = Data(#"{"results":[{"name":"Springfield","latitude":10,"longitude":20}]}"#.utf8)
        net.replies["forecast"] = Data(#"{"current":{"temperature_2m":18,"weather_code":2,"is_day":1}}"#.utf8)
        _ = s.current(now: t0.addingTimeInterval(120))
        XCTAssertEqual(net.asked.count, 3)
        XCTAssertEqual(s.current(now: t0.addingTimeInterval(121))?.temperature, 18)
        _ = s.current(now: t0.addingTimeInterval(1200))
        XCTAssertEqual(net.asked.count, 4)
        XCTAssertTrue(net.asked[3].absoluteString.contains("forecast"))
        s.configure(WeatherConfig())
        XCTAssertNil(s.current(now: t0.addingTimeInterval(1300)))
        XCTAssertEqual(net.asked.count, 4)
    }
}
