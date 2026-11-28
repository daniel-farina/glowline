import XCTest
@testable import GlowlineCore

final class LocalHistoryTests: XCTestCase {
    var calendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }

    func at(_ day: Int, _ hour: Int = 0, _ minute: Int = 0, _ second: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2031, month: 3, day: day, hour: hour, minute: minute, second: second))!
    }

    func testKindFollowsTheSourceAndGoal() {
        XCTAssertEqual(SeriesKind.of(source: "health", id: "steps", metric: "steps", goal: 8000), .total)
        XCTAssertEqual(SeriesKind.of(source: "health", id: "heart", metric: "heart", goal: nil), .gauge)
        XCTAssertEqual(SeriesKind.of(source: "system", id: "cpu", metric: nil, goal: nil), .gauge)
        XCTAssertEqual(SeriesKind.of(source: "myapp", id: "tickets", metric: nil, goal: 20), .total)
        XCTAssertEqual(SeriesKind.of(source: "sitting", id: "sitting", metric: nil, goal: nil), .total)
    }

    func testMinutePointsKeepTheLastValueOfEachMinute() {
        var s = LocalSeries(source: "system", id: "cpu", kind: .gauge)
        s.record(10, at: at(1, 9, 0, 5), calendar: calendar)
        s.record(30, at: at(1, 9, 0, 50), calendar: calendar)
        s.record(20, at: at(1, 9, 1, 0), calendar: calendar)
        XCTAssertEqual(s.minutes.map(\.v), [30, 20])
        XCTAssertEqual(s.hours.count, 1)
        XCTAssertEqual(s.hours[0].n, 3)
        XCTAssertEqual(s.hours[0].lo, 10)
        XCTAssertEqual(s.hours[0].hi, 30)
        XCTAssertEqual(s.hours[0].mean, 20)
        XCTAssertEqual(s.days.count, 1)
    }

    func testOldPointsAreDroppedByTier() {
        var s = LocalSeries(source: "system", id: "cpu", kind: .gauge)
        let start = at(1)
        for h in 0..<(100 * 24) { s.record(Double(h % 50), at: start.addingTimeInterval(Double(h) * 3600), calendar: calendar) }
        XCTAssertLessThanOrEqual(s.minutes.count, 49)
        XCTAssertLessThanOrEqual(s.hours.count, LocalSeries.hourSpan + 1)
        XCTAssertEqual(s.days.count, 100)
        XCTAssertFalse(s.isEmpty)
    }

    func testClockGoingBackwardsIsIgnored() {
        var s = LocalSeries(source: "system", id: "cpu", kind: .gauge)
        s.record(5, at: at(2, 10), calendar: calendar)
        s.record(99, at: at(1, 10), calendar: calendar)
        XCTAssertEqual(s.days.count, 1)
        XCTAssertEqual(s.hours.count, 1)
        XCTAssertEqual(s.minutes.count, 1)
        s.record(.nan, at: at(2, 11), calendar: calendar)
        XCTAssertEqual(s.minutes.count, 1)
    }

    func testGaugeChartGivesAverageAndBand() {
        var s = LocalSeries(source: "system", id: "cpu", kind: .gauge)
        s.record(20, at: at(1, 8), calendar: calendar)
        s.record(60, at: at(1, 9), calendar: calendar)
        s.record(40, at: at(3, 9), calendar: calendar)
        let c = s.chart(now: at(3, 12), calendar: calendar)!
        XCTAssertEqual(c.firstDay, at(1))
        XCTAssertEqual(c.daily, [40, nil, 40])
        XCTAssertEqual(c.dailyLow, [20, nil, 40])
        XCTAssertEqual(c.dailyHigh, [60, nil, 40])
        XCTAssertEqual(c.hourly?.count, 13 * 24 + 13)
        let offset = 11 * 24
        XCTAssertEqual(c.hourly?[offset + 8], 20)
        XCTAssertEqual(c.hourlyHigh?[offset + 9], 60)
    }

    func testTotalChartUsesTheDayPeakAndHourlyGains() {
        var s = LocalSeries(source: "health", id: "steps", kind: .total)
        s.record(100, at: at(1, 8, 10), calendar: calendar)
        s.record(450, at: at(1, 8, 50), calendar: calendar)
        s.record(700, at: at(1, 10, 5), calendar: calendar)
        s.record(40, at: at(2, 7, 5), calendar: calendar)
        s.record(90, at: at(2, 9, 5), calendar: calendar)
        let c = s.chart(now: at(2, 9, 30), calendar: calendar, hourDays: 2)!
        XCTAssertEqual(c.daily, [700, 90])
        XCTAssertNil(c.dailyLow)
        XCTAssertEqual(c.hourlyStart, at(1))
        XCTAssertEqual(c.hourly?[8], 450)
        XCTAssertEqual(c.hourly?[10], 250)
        XCTAssertEqual(c.hourly?[24 + 7], 40)
        XCTAssertEqual(c.hourly?[24 + 9], 50)
        XCTAssertNil(c.hourly?[9] ?? nil)
    }

    func testEmptySeriesHasNoChart() {
        XCTAssertNil(LocalSeries(source: "a", id: "b", kind: .gauge).chart(now: at(1), calendar: calendar))
    }

    func testBookRecordsCapsAndClears() {
        var book = LocalHistoryBook()
        XCTAssertTrue(book.record(source: "system", id: "cpu", metric: nil, value: 12, unit: "%", label: "CPU", goal: nil, at: at(1), calendar: calendar))
        XCTAssertTrue(book.has("system", "cpu"))
        XCTAssertEqual(book.get("system", "cpu")?.unit, "%")
        XCTAssertEqual(book.takeDirty().count, 1)
        XCTAssertEqual(book.takeDirty().count, 0)
        for i in 0..<40 {
            _ = book.record(source: "noisy", id: "m\(i)", metric: nil, value: 1, unit: nil, label: nil, goal: nil, at: at(1), calendar: calendar)
        }
        XCTAssertEqual(book.series.values.filter { $0.source == "noisy" }.count, LocalHistoryBook.perSource)
        XCTAssertEqual(book.totals.series, LocalHistoryBook.perSource + 1)
        book.clear()
        XCTAssertFalse(book.has("system", "cpu"))
    }

    func testFileNamesAreSafeAndDistinct() {
        let a = LocalHistoryBook.fileName(LocalHistoryBook.key("my app", "../x"))
        let b = LocalHistoryBook.fileName(LocalHistoryBook.key("my_app", ".._x"))
        XCTAssertFalse(a.contains("/"))
        XCTAssertFalse(a.contains(" "))
        XCTAssertNotEqual(a, b)
        XCTAssertTrue(a.hasSuffix(".json"))
    }

    func testPrefsRoundTripAndDefaults() {
        var p = HistoryPrefs()
        XCTAssertTrue(p.keep)
        XCTAssertTrue(p.chartOn("health", "steps"))
        p.setChart("health", "steps", false)
        p.keep = false
        let back = HistoryPrefs.decode(p.data)
        XCTAssertEqual(back, p)
        XCTAssertFalse(back!.chartOn("health", "steps"))
        p.setChart("health", "steps", true)
        XCTAssertTrue(p.noChart.isEmpty)
        XCTAssertNil(HistoryPrefs.decode(Data("[]".utf8)))
        XCTAssertEqual(HistoryPrefs.decode(Data("{}".utf8)), HistoryPrefs())
    }

    func testSeriesSurvivesCoding() throws {
        var s = LocalSeries(source: "system", id: "cpu", kind: .gauge, unit: "%", label: "CPU")
        s.record(33, at: at(1, 9), calendar: calendar)
        let back = try JSONDecoder().decode(LocalSeries.self, from: try JSONEncoder().encode(s))
        XCTAssertEqual(back, s)
    }
}
