import XCTest
import SwiftData
@testable import SpendlyCore

@MainActor
final class RecurringExpenseRepositoryTests: XCTestCase {
    private let calendar: Calendar = {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "UTC")!
        return cal
    }()

    private nonisolated func date(_ year: Int, _ month: Int, _ day: Int) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12))!
    }

    private func makeRepos(now: @escaping NowProvider) throws -> (recurring: RecurringExpenseRepository, expense: ExpenseRepository) {
        let container = try SpendlyStore.makeContainer(inMemory: true)
        let context = ModelContext(container)
        return (RecurringExpenseRepository(context: context, now: now, calendar: calendar),
                ExpenseRepository(context: context, now: now))
    }

    func testGeneratesExpenseInStartingMonth() throws {
        let (recurring, expense) = try makeRepos(now: { self.date(2026, 3, 1) })
        try recurring.add(amountMinor: 1_500_00, category: .bills, note: "Rent", dayOfMonth: 5)

        XCTAssertEqual(try recurring.generateDueExpenses(), 1)

        let generated = try XCTUnwrap(try expense.activeExpenses().first)
        XCTAssertEqual(generated.note, "Rent")
        XCTAssertEqual(generated.amountMinor, 1_500_00)
        XCTAssertEqual(calendar.component(.day, from: generated.date), 5)
    }

    func testCallingTwiceInTheSameMonthDoesNotDuplicate() throws {
        let (recurring, expense) = try makeRepos(now: { self.date(2026, 3, 10) })
        try recurring.add(amountMinor: 500_00, category: .entertainment, dayOfMonth: 1)

        XCTAssertEqual(try recurring.generateDueExpenses(), 1)
        XCTAssertEqual(try recurring.generateDueExpenses(), 0)
        XCTAssertEqual(try expense.activeExpenses().count, 1)
    }

    func testBackfillsEveryMissedMonth() throws {
        let clock = Box(date(2026, 1, 1))
        let (recurring, expense) = try makeRepos(now: { clock.value })
        try recurring.add(amountMinor: 999_00, category: .bills, dayOfMonth: 15)

        clock.value = date(2026, 4, 20) // app not opened again until April
        XCTAssertEqual(try recurring.generateDueExpenses(), 4) // Jan, Feb, Mar, Apr
        XCTAssertEqual(try expense.activeExpenses().count, 4)
    }

    func testDayPastMonthEndClampsToLastDay() throws {
        let (recurring, expense) = try makeRepos(now: { self.date(2026, 2, 1) })
        try recurring.add(amountMinor: 200_00, category: .other, dayOfMonth: 31)
        try recurring.generateDueExpenses()

        let generated = try XCTUnwrap(try expense.activeExpenses().first)
        XCTAssertEqual(calendar.component(.day, from: generated.date), 28) // 2026 isn't a leap year
    }

    func testPausedRuleDoesNotGenerate() throws {
        let (recurring, expense) = try makeRepos(now: { self.date(2026, 3, 1) })
        let rule = try recurring.add(amountMinor: 300_00, category: .other, dayOfMonth: 1)
        try recurring.setActive(rule, isActive: false)

        XCTAssertEqual(try recurring.generateDueExpenses(), 0)
        XCTAssertEqual(try expense.activeExpenses().count, 0)
    }

    func testGeneratedExpenseIsPendingLikeAnyOtherEdit() throws {
        let (recurring, expense) = try makeRepos(now: { self.date(2026, 3, 1) })
        try recurring.add(amountMinor: 400_00, category: .other, dayOfMonth: 1)
        try recurring.generateDueExpenses()

        XCTAssertEqual(try expense.pendingCount(), 1)
    }

    func testRejectsInvalidDayOfMonth() throws {
        let (recurring, _) = try makeRepos(now: { self.date(2026, 3, 1) })
        XCTAssertThrowsError(try recurring.add(amountMinor: 100_00, category: .other, dayOfMonth: 0))
        XCTAssertThrowsError(try recurring.add(amountMinor: 100_00, category: .other, dayOfMonth: 32))
    }

    func testDeletingRuleStopsFutureGenerationButKeepsPastExpenses() throws {
        let clock = Box(date(2026, 1, 1))
        let (recurring, expense) = try makeRepos(now: { clock.value })
        let rule = try recurring.add(amountMinor: 100_00, category: .other, dayOfMonth: 1)
        try recurring.generateDueExpenses()
        try recurring.delete(rule)

        clock.value = date(2026, 2, 1)
        XCTAssertEqual(try recurring.generateDueExpenses(), 0)
        XCTAssertEqual(try expense.activeExpenses().count, 1) // January's row stays
    }
}

/// A mutable, class-boxed value a `@Sendable` closure can read after this test method mutates it.
private final class Box<Value>: @unchecked Sendable {
    var value: Value
    init(_ value: Value) { self.value = value }
}
