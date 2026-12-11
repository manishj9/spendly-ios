import XCTest
import SwiftData
@testable import SpendlyCore

@MainActor
final class BudgetRepositoryTests: XCTestCase {
    private func makeRepo() throws -> BudgetRepository {
        let container = try SpendlyStore.makeContainer(inMemory: true)
        return BudgetRepository(context: ModelContext(container))
    }

    func testSetAndReadOverallBudget() throws {
        let repo = try makeRepo()
        try repo.setBudget(for: nil, amountMinor: 20_000_00)

        XCTAssertEqual(try repo.overallBudget()?.amountMinor, 20_000_00)
        XCTAssertEqual(try repo.allBudgets().count, 1)
    }

    func testSettingBudgetTwiceUpdatesInPlace() throws {
        let repo = try makeRepo()
        try repo.setBudget(for: .food, amountMinor: 5_000_00)
        try repo.setBudget(for: .food, amountMinor: 7_500_00)

        let all = try repo.allBudgets()
        XCTAssertEqual(all.count, 1)
        XCTAssertEqual(all.first?.amountMinor, 7_500_00)
    }

    func testNilOrZeroAmountRemovesBudget() throws {
        let repo = try makeRepo()
        try repo.setBudget(for: .transport, amountMinor: 1_000_00)
        XCTAssertEqual(try repo.allBudgets().count, 1)

        try repo.setBudget(for: .transport, amountMinor: nil)
        XCTAssertEqual(try repo.allBudgets().count, 0)
    }

    func testOverallAndCategoryBudgetsCoexist() throws {
        let repo = try makeRepo()
        try repo.setBudget(for: nil, amountMinor: 20_000_00)
        try repo.setBudget(for: .food, amountMinor: 5_000_00)
        try repo.setBudget(for: .transport, amountMinor: 2_000_00)

        XCTAssertEqual(try repo.allBudgets().count, 3)
        XCTAssertEqual(try repo.overallBudget()?.amountMinor, 20_000_00)
    }
}

final class BudgetProgressTests: XCTestCase {
    private func day(_ d: Int) -> Date {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "UTC")!
        return cal.date(from: DateComponents(year: 2026, month: 6, day: d, hour: 12))!
    }

    func testOverallAndPerCategoryFractions() {
        let summary = MonthlySummary(entries: [
            (day(1), .food, 4_000_00),
            (day(2), .transport, 1_000_00),
        ], month: day(15))

        let progress = summary.budgetProgress(budgets: [
            Budget(category: nil, amountMinor: 10_000_00),
            Budget(category: .food, amountMinor: 5_000_00),
            Budget(category: .transport, amountMinor: 500_00),
        ])

        let overall = progress.first { $0.category == nil }
        XCTAssertEqual(overall?.spentMinor, 5_000_00)
        XCTAssertEqual(overall?.fraction, 0.5)
        XCTAssertFalse(overall?.isOverBudget ?? true)

        let food = progress.first { $0.category == .food }
        XCTAssertEqual(food?.spentMinor, 4_000_00)
        XCTAssertFalse(food?.isOverBudget ?? true)

        let transport = progress.first { $0.category == .transport }
        XCTAssertEqual(transport?.spentMinor, 1_000_00)
        XCTAssertTrue(transport?.isOverBudget ?? false)
        XCTAssertEqual(transport?.fraction, 2.0)
    }

    func testCategoryWithNoSpendingIsZeroNotMissing() {
        let summary = MonthlySummary(entries: [(day(1), .food, 1_000_00)], month: day(15))
        let progress = summary.budgetProgress(budgets: [Budget(category: .bills, amountMinor: 1_000_00)])

        XCTAssertEqual(progress.first?.spentMinor, 0)
        XCTAssertEqual(progress.first?.fraction, 0)
    }

    func testZeroBudgetDoesNotDivideByZero() {
        let summary = MonthlySummary(entries: [(day(1), .food, 1_000_00)], month: day(15))
        let progress = summary.budgetProgress(budgets: [Budget(category: .food, amountMinor: 0)])

        XCTAssertEqual(progress.first?.fraction, 0)
    }

    func testSortedByMostOverspentFirst() {
        let summary = MonthlySummary(entries: [
            (day(1), .food, 1_000_00),
            (day(1), .transport, 900_00),
        ], month: day(15))

        let progress = summary.budgetProgress(budgets: [
            Budget(category: .food, amountMinor: 2_000_00),   // 50%
            Budget(category: .transport, amountMinor: 500_00), // 180%
        ])

        XCTAssertEqual(progress.map(\.category), [.transport, .food])
    }
}
