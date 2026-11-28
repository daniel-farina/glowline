import XCTest
@testable import GlowlineHealthKit

final class HistoryTests: XCTestCase {
    var calendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Europe/Lisbon")!
        return c
    }

    func day(_ y: Int, _ m: Int, _ d: Int, hour: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: y, month: m, day: d, hour: hour))!
    }

    func sample(days: Int, ending now: Date, value: (Int) -> Double?) -> MetricHistory {
        let first = calendar.date(byAdding: .day, value: -(days - 1), to: calendar.startOfDay(for: now))!
        return MetricHistory(metric: "steps", style: .sum, unit: "steps", timeZone: "Europe/Lisbon",
                             firstDay: MetricHistory.dayName(first, calendar: calendar), daily: (0..<days).map(value), updatedAt: now)
    }

    func testDayNamesRoundTrip() {
        let d = day(2031, 3, 9)
        XCTAssertEqual(MetricHistory.dayName(d, calendar: calendar), "2031-03-09")
        XCTAssertEqual(MetricHistory.day(named: "2031-03-09", calendar: calendar), d)
        XCTAssertNil(MetricHistory.day(named: "nonsense", calendar: calendar))
    }

    func testIndexAndDateAcrossClockChange() {
        let now = day(2031, 4, 2, hour: 15)
        let h = sample(days: 10, ending: now) { Double($0) }
        XCTAssertEqual(h.index(of: now), 9)
        XCTAssertEqual(h.date(ofDay: 9), day(2031, 4, 2))
        XCTAssertEqual(h.index(of: day(2031, 3, 30, hour: 23)), 6)
    }

    func testCodingRoundTripIsCompact() throws {
        let now = day(2031, 6, 1, hour: 12)
        var h = sample(days: 3650, ending: now) { i in i % 37 == 0 ? nil : Double(4000 + (i * 7919) % 9000) }
        h.hourlyStart = day(2031, 5, 19)
        h.hourly = (0..<336).map { Double(($0 * 131) % 900) + 0.26 }
        let data = try HistoryCoding.encode(h)
        XCTAssertLessThan(data.count, 40_000)
        let back = try HistoryCoding.decode(data)
        XCTAssertEqual(back.daily, h.daily)
        XCTAssertEqual(back.firstDay, h.firstDay)
        XCTAssertEqual(back.hourly?.first ?? nil, 0.3)
        XCTAssertEqual(back.hourlyStart, h.hourlyStart)
    }

    func testDecodeAcceptsPlainJSONAndRejectsJunk() throws {
        let now = day(2031, 6, 1)
        let h = sample(days: 3, ending: now) { Double($0 + 1) }
        let e = JSONEncoder()
        e.dateEncodingStrategy = .secondsSince1970
        XCTAssertEqual(try HistoryCoding.decode(try e.encode(h)).daily, [1, 2, 3])
        XCTAssertThrowsError(try HistoryCoding.decode(Data("hello".utf8)))
    }

    func testMergeReplacesOnlyTrailingDays() {
        let then = day(2031, 6, 10, hour: 9)
        let old = sample(days: 10, ending: then) { Double(100 + $0) }
        let now = day(2031, 6, 12, hour: 9)
        var fresh = sample(days: 3, ending: now) { Double(900 + $0) }
        fresh.hourlyStart = day(2031, 6, 1)
        fresh.hourly = [1, 2, 3]
        let m = old.merged(with: fresh)
        XCTAssertEqual(m.firstDay, old.firstDay)
        XCTAssertEqual(m.daily.count, 12)
        XCTAssertEqual(Array(m.daily.prefix(9)), (0..<9).map { Double(100 + $0) })
        XCTAssertEqual(Array(m.daily.suffix(3)), [900, 901, 902])
        XCTAssertEqual(m.hourly, [1, 2, 3])
    }

    func testMergeFillsAGapWithNothing() {
        let old = sample(days: 2, ending: day(2031, 6, 2)) { Double($0 + 1) }
        let fresh = sample(days: 1, ending: day(2031, 6, 6)) { _ in 50 }
        let m = old.merged(with: fresh)
        XCTAssertEqual(m.daily, [1, 2, nil, nil, nil, 50])
    }

    func testMergeWithAnotherTimeZoneStartsOver() {
        let old = sample(days: 5, ending: day(2031, 6, 2)) { Double($0) }
        var fresh = sample(days: 2, ending: day(2031, 6, 3)) { _ in 7 }
        fresh.timeZone = "Asia/Tokyo"
        XCTAssertEqual(old.merged(with: fresh).daily, [7, 7])
    }

    func testTrimDropsLeadingGapsAndOldDays() {
        let h = sample(days: 6, ending: day(2031, 6, 6)) { $0 < 2 ? nil : Double($0) }
        let t = h.trimmed()
        XCTAssertEqual(t.daily, [2, 3, 4, 5])
        XCTAssertEqual(t.firstDay, "2031-06-03")
        let long = sample(days: MetricHistory.dayLimit + 40, ending: day(2031, 6, 6)) { Double($0) }
        XCTAssertEqual(long.trimmed().daily.count, MetricHistory.dayLimit)
        XCTAssertEqual(long.trimmed().daily.last ?? nil, Double(MetricHistory.dayLimit + 39))
    }

    func testWeekAndMonthBuckets() {
        let now = day(2031, 6, 30, hour: 18)
        let h = sample(days: 60, ending: now) { Double($0) }
        let week = HistoryMath.buckets(h, range: .week, now: now)
        XCTAssertEqual(week.count, 7)
        XCTAssertEqual(week.map(\.value), (53...59).map { Double($0) })
        XCTAssertEqual(week.last?.start, day(2031, 6, 30))
        XCTAssertEqual(HistoryMath.buckets(h, range: .month, now: now).count, 30)
    }

    func testDayBucketsReadTheHourlySeries() {
        let now = day(2031, 6, 30, hour: 10)
        var h = sample(days: 3, ending: now) { _ in 100 }
        h.hourlyStart = day(2031, 6, 29)
        h.hourly = (0..<35).map { Double($0) }
        let hours = HistoryMath.buckets(h, range: .day, now: now)
        XCTAssertEqual(hours.count, 24)
        XCTAssertEqual(hours[0].value, 24)
        XCTAssertEqual(hours[10].value, 34)
        XCTAssertNil(hours[11].value)
        XCTAssertEqual(hours[10].span, .hour)
    }

    func testYearBucketsAreDailyAveragesPerMonth() {
        let now = day(2031, 6, 15, hour: 12)
        let h = sample(days: 800, ending: now) { i in i % 2 == 0 ? 1000 : 3000 }
        let months = HistoryMath.buckets(h, range: .year, now: now)
        XCTAssertEqual(months.count, 12)
        XCTAssertEqual(months.first?.start, day(2030, 7, 1))
        XCTAssertEqual(months.last?.start, day(2031, 6, 1))
        XCTAssertEqual(months.last?.days, 15)
        XCTAssertEqual(months[5].value ?? 0, 2000, accuracy: 40)
    }

    func testAllUsesMonthsWhenShortAndYearsWhenLong() {
        let now = day(2031, 6, 15, hour: 12)
        let short = sample(days: 100, ending: now) { _ in 10 }
        XCTAssertEqual(HistoryMath.buckets(short, range: .all, now: now).first?.span, .month)
        XCTAssertEqual(HistoryMath.buckets(short, range: .all, now: now).count, 4)
        let long = sample(days: 365 * 5, ending: now) { _ in 10 }
        let years = HistoryMath.buckets(long, range: .all, now: now)
        XCTAssertEqual(years.first?.span, .year)
        XCTAssertEqual(years.count, 6)
        XCTAssertEqual(years.last?.value, 10)
        XCTAssertTrue(HistoryMath.buckets(sample(days: 4, ending: now) { _ in nil }, range: .all, now: now).isEmpty)
    }

    func testStatsTotalsChangeAndBestDay() {
        let now = day(2031, 6, 30, hour: 20)
        let h = sample(days: 30, ending: now) { i in i >= 23 ? 2000 : (i >= 16 ? 1000 : 500) }
        var boosted = h
        boosted.daily[26] = 9000
        let s = HistoryMath.stats(boosted, range: .week, now: now)
        XCTAssertEqual(s.kind, .total)
        XCTAssertEqual(s.headline, 21000)
        XCTAssertEqual(s.previous, 7000)
        XCTAssertEqual(s.change ?? 0, 2, accuracy: 0.001)
        XCTAssertEqual(s.bestValue, 9000)
        XCTAssertEqual(s.bestStart, day(2031, 6, 27))
        XCTAssertEqual(s.daysWithData, 7)
    }

    func testStatsForYearIsADailyAverageAndAllHasNoPrevious() {
        let now = day(2031, 6, 30, hour: 20)
        let h = sample(days: 900, ending: now) { _ in 4000 }
        let y = HistoryMath.stats(h, range: .year, now: now)
        XCTAssertEqual(y.kind, .dailyAverage)
        XCTAssertEqual(y.headline, 4000)
        XCTAssertEqual(y.change, 0)
        XCTAssertNil(HistoryMath.stats(h, range: .all, now: now).previous)
    }

    func testStatsForARangeMetricAverage() {
        let now = day(2031, 6, 30, hour: 20)
        var h = sample(days: 10, ending: now) { i in Double(60 + i) }
        h.style = .range
        h.dailyLow = (0..<10).map { Double(50 + $0) }
        h.dailyHigh = (0..<10).map { Double(120 + $0) }
        let s = HistoryMath.stats(h, range: .week, now: now, goal: 100)
        XCTAssertEqual(s.kind, .average)
        XCTAssertEqual(s.headline, 66)
        XCTAssertNil(s.streak)
        let b = HistoryMath.buckets(h, range: .week, now: now)
        XCTAssertEqual(b.last?.low, 59)
        XCTAssertEqual(b.last?.high, 129)
    }

    func testDayStatsFallBackToHoursAndFindTheBestHour() {
        let now = day(2031, 6, 30, hour: 10)
        var h = sample(days: 2, ending: now) { $0 == 0 ? 500 : nil }
        h.hourlyStart = day(2031, 6, 30)
        h.hourly = [0, 10, 90, 20]
        let s = HistoryMath.stats(h, range: .day, now: now)
        XCTAssertEqual(s.headline, 120)
        XCTAssertEqual(s.previous, 500)
        XCTAssertEqual(s.bestValue, 90)
        XCTAssertEqual(s.bestSpan, .hour)
        XCTAssertEqual(s.bestStart, day(2031, 6, 30, hour: 2))
    }

    func testStreakCountsBackAndForgivesAnUnfinishedToday() {
        let now = day(2031, 6, 30, hour: 9)
        let h = sample(days: 10, ending: now) { i in [0, 9000, 100, 8000, 8000, 8500, 9000, 8200, 8100, 300][i] }
        XCTAssertEqual(HistoryMath.streak(h, goal: 8000, now: now), 6)
        var met = h
        met.daily[9] = 8000
        XCTAssertEqual(HistoryMath.streak(met, goal: 8000, now: now), 7)
        XCTAssertEqual(HistoryMath.streak(h, goal: 0, now: now), 0)
        XCTAssertEqual(HistoryMath.stats(h, range: .week, now: now, goal: 8000).streak, 6)
    }

    func testStaleHistoryStillAnswers() {
        let then = day(2031, 6, 1, hour: 9)
        let h = sample(days: 5, ending: then) { _ in 10 }
        let now = day(2031, 6, 20, hour: 9)
        let week = HistoryMath.buckets(h, range: .week, now: now)
        XCTAssertEqual(week.count, 7)
        XCTAssertTrue(week.allSatisfy { $0.value == nil })
        XCTAssertNil(HistoryMath.stats(h, range: .week, now: now).headline)
    }

    func testPlanIsFullFirstThenTrailing() {
        let now = day(2031, 6, 30, hour: 9)
        XCTAssertNil(HistoryPlan.plan(cached: nil, earliest: nil, now: now, calendar: calendar))
        let full = HistoryPlan.plan(cached: nil, earliest: day(2001, 1, 1), now: now, calendar: calendar)
        XCTAssertEqual(full, HistoryPlan(from: day(2021, 6, 30), full: true))
        let cached = sample(days: 40, ending: day(2031, 6, 29, hour: 9)) { _ in 5 }
        XCTAssertEqual(HistoryPlan.plan(cached: cached, earliest: nil, now: now, calendar: calendar), HistoryPlan(from: day(2031, 6, 28), full: false))
        let stale = sample(days: 40, ending: day(2031, 6, 10, hour: 9)) { _ in 5 }
        XCTAssertEqual(HistoryPlan.plan(cached: stale, earliest: nil, now: now, calendar: calendar)?.from, day(2031, 6, 10))
    }

    func testBuildLaysValuesOnDaysAndHours() {
        let now = day(2031, 6, 30, hour: 2)
        let h = HistoryBuild.series(metric: "heart", style: .range, unit: "bpm", from: day(2031, 6, 28), now: now, calendar: calendar,
                                    daily: [day(2031, 6, 28): 60, day(2031, 6, 30): 64], low: [day(2031, 6, 28): 50], high: [day(2031, 6, 28): 99],
                                    hourlyStart: day(2031, 6, 30), hourly: [day(2031, 6, 30, hour: 1): 58])
        XCTAssertEqual(h.daily, [60, nil, 64])
        XCTAssertEqual(h.dailyLow, [50, nil, nil])
        XCTAssertEqual(h.dailyHigh, [99, nil, nil])
        XCTAssertEqual(h.hourly, [nil, 58, nil])
        XCTAssertEqual(h.firstDay, "2031-06-28")
    }

    func testSleepNightsBelongToTheMorningTheyEndOn() {
        let nights = HistoryBuild.sleepNights([
            DateInterval(start: day(2031, 6, 29, hour: 23), end: day(2031, 6, 30, hour: 3)),
            DateInterval(start: day(2031, 6, 30, hour: 2), end: day(2031, 6, 30, hour: 7)),
            DateInterval(start: day(2031, 6, 30, hour: 23), end: day(2031, 7, 1, hour: 6)),
        ], calendar: calendar)
        XCTAssertEqual(nights[day(2031, 6, 30)], 480)
        XCTAssertEqual(nights[day(2031, 7, 1)], 420)
        XCTAssertEqual(nights.count, 2)
    }

    func testDisplayUnits() {
        let us = Locale(identifier: "en_US")
        let pt = Locale(identifier: "pt_PT")
        XCTAssertEqual(HistoryDisplay.of(metric: "distance", unit: "m", locale: pt).unit, "km")
        XCTAssertEqual(HistoryDisplay.of(metric: "distance", unit: "m", locale: us).unit, "mi")
        XCTAssertEqual(HistoryDisplay.of(metric: "sleep", unit: "min", locale: pt).text(450, locale: us), "7.5")
        XCTAssertEqual(HistoryDisplay.of(metric: "steps", unit: "steps", locale: us).text(12345, locale: us), "12,345")
        XCTAssertEqual(HistoryDisplay.of(metric: "cpu", unit: "%", locale: us).unit, "%")
    }

    func testMemoryStoreSavesLoadsAndDeletes() async throws {
        let store = MemoryHistoryStore()
        let h = sample(days: 5, ending: day(2031, 6, 30)) { Double($0) }
        try await store.save(h)
        var other = h
        other.metric = "water"
        try await store.save(other)
        let got = try await store.load(["steps", "water", "sleep"])
        XCTAssertEqual(got.map(\.metric), ["steps", "water"])
        try await store.delete(["steps"])
        let left = await store.stored()
        XCTAssertEqual(left, ["water"])
    }

    func testCloudNamesAreStable() {
        XCTAssertEqual(HistoryCloud.recordName("steps"), "history-steps")
        XCTAssertFalse(HistoryCloud.metrics.contains("battery"))
        XCTAssertTrue(HistoryCloud.metrics.contains("sleep"))
    }
}
