import XCTest
import SwiftData
@testable import SpendlyCore

final class BudgetTests: XCTestCase {
    private func summary(_ entries: [(ExpenseCategory, Int)]) -> MonthlySummary {
        let now = Date()
        return MonthlySummary(entries: entries.map { (now, $0.0, $0.1) }, month: now)
    }

    func testLevelsAtThresholds() {
        XCTAssertEqual(BudgetStatus(category: .food, limitMinor: 10_000, spentMinor: 7_999).level, .ok)
        XCTAssertEqual(BudgetStatus(category: .food, limitMinor: 10_000, spentMinor: 8_000).level, .warning)
        XCTAssertEqual(BudgetStatus(category: .food, limitMinor: 10_000, spentMinor: 10_000).level, .warning)
        XCTAssertEqual(BudgetStatus(category: .food, limitMinor: 10_000, spentMinor: 10_001).level, .over)
    }

    func testFractionIsCappedAndRemainingCanGoNegative() {
        let over = BudgetStatus(category: .bills, limitMinor: 10_000, spentMinor: 15_000)
        XCTAssertEqual(over.fraction, 1)
        XCTAssertEqual(over.remainingMinor, -5_000)
    }

    func testEvaluateOrdersMostUrgentFirstAndIgnoresZeroLimits() {
        let result = BudgetStatus.evaluate(
            limits: [.food: 10_000, .transport: 10_000, .bills: 10_000, .health: 0],
            summary: summary([(.food, 12_000), (.transport, 8_500), (.bills, 100)]))
        XCTAssertEqual(result.map(\.category), [.food, .transport, .bills])
        XCTAssertEqual(result.map(\.level), [.over, .warning, .ok])
    }

    func testUnspentCategoryShowsZeroSpent() {
        let result = BudgetStatus.evaluate(limits: [.health: 5_000], summary: summary([]))
        XCTAssertEqual(result.first?.spentMinor, 0)
        XCTAssertEqual(result.first?.level, .ok)
    }

    @MainActor
    func testRepositoryUpsertsAndRemoves() throws {
        let context = ModelContext(try SpendlyStore.makeContainer(inMemory: true))
        let repo = BudgetRepository(context: context)

        try repo.set(limitMinor: 10_000, for: .food)
        try repo.set(limitMinor: 20_000, for: .food)          // update, not a duplicate
        var all = try context.fetch(FetchDescriptor<Budget>())
        XCTAssertEqual(all.count, 1)
        XCTAssertEqual(all.first?.limitMinor, 20_000)

        try repo.set(limitMinor: nil, for: .food)             // remove
        all = try context.fetch(FetchDescriptor<Budget>())
        XCTAssertTrue(all.isEmpty)
    }
}
