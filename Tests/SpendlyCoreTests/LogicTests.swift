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
}
