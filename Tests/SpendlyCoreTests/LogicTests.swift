import XCTest
@testable import SpendlyCore

final class LogicTests: XCTestCase {
    func testMinorUnitsParsing() {
        XCTAssertEqual(Money.minorUnits(from: "250"), 25_000)
        XCTAssertEqual(Money.minorUnits(from: "1,250.50"), 125_050)
        XCTAssertEqual(Money.minorUnits(from: "0.5"), 50)
        XCTAssertNil(Money.minorUnits(from: "12abc"))
        XCTAssertNil(Money.minorUnits(from: "-5"))
        XCTAssertNil(Money.minorUnits(from: "0"))
        XCTAssertNil(Money.minorUnits(from: "1.234"))
        XCTAssertNil(Money.minorUnits(from: ""))
    }

    func testBackoffDoublesAndCaps() {
        let backoff = Backoff(base: 1, factor: 2, cap: 30)
        XCTAssertEqual(backoff.delay(forAttempt: 0), 1)
        XCTAssertEqual(backoff.delay(forAttempt: 3), 8)
        XCTAssertEqual(backoff.delay(forAttempt: 10), 30)
    }

    func testMonthlySummaryTotalsAndOrdering() {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "UTC")!
        func day(_ m: Int, _ d: Int) -> Date { cal.date(from: DateComponents(year: 2026, month: m, day: d, hour: 12))! }

        let summary = MonthlySummary(entries: [
            (day(12, 1), .food, 10_000),
            (day(12, 1), .transport, 5_000),
            (day(12, 5), .food, 20_000),
            (day(11, 30), .bills, 99_999),   // other month: ignored
        ], month: day(12, 15), calendar: cal)

        XCTAssertEqual(summary.totalMinor, 35_000)
        XCTAssertEqual(summary.byCategory.map(\.category), [.food, .transport])
        XCTAssertEqual(summary.byCategory.first?.totalMinor, 30_000)
        XCTAssertEqual(summary.byDay.count, 2)
        XCTAssertEqual(summary.byDay.first?.totalMinor, 15_000)
    }

    func testEmptyMonth() {
        let summary = MonthlySummary(entries: [], month: Date())
        XCTAssertEqual(summary.totalMinor, 0)
        XCTAssertTrue(summary.byCategory.isEmpty)
    }

    private var utc: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "UTC")!
        return cal
    }

    private func day(_ y: Int, _ m: Int, _ d: Int) -> Date {
        utc.date(from: DateComponents(year: y, month: m, day: d, hour: 12))!
    }

    func testTrendCoversExactlyTheRequestedMonthsOldestFirst() {
        let trend = MonthlySummary.trend(entries: [], endingAt: day(2026, 6, 15), months: 3, calendar: utc)

        XCTAssertEqual(trend.count, 3)
        XCTAssertEqual(trend.map { utc.component(.month, from: $0.month) }, [4, 5, 6])
        XCTAssertTrue(trend.allSatisfy { $0.totalMinor == 0 })
    }

    func testTrendSumsEachMonthAndLeavesSpendingMonthsAtZero() {
        let trend = MonthlySummary.trend(entries: [
            (day(2026, 4, 1), .food, 1_000),
            (day(2026, 4, 20), .transport, 500),
            (day(2026, 6, 1), .bills, 2_000),
        ], endingAt: day(2026, 6, 15), months: 3, calendar: utc)

        XCTAssertEqual(trend.map(\.totalMinor), [1_500, 0, 2_000]) // Apr, May, Jun
    }

    func testTrendAcrossAYearBoundary() {
        let trend = MonthlySummary.trend(entries: [(day(2025, 12, 10), .other, 999)],
                                         endingAt: day(2026, 1, 5), months: 2, calendar: utc)

        XCTAssertEqual(trend.map { utc.component(.year, from: $0.month) }, [2025, 2026])
        XCTAssertEqual(trend.map { utc.component(.month, from: $0.month) }, [12, 1])
        XCTAssertEqual(trend.map(\.totalMinor), [999, 0])
    }
}
