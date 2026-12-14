import XCTest
import SwiftData
@testable import SpendlyCore

final class MoneyFormattingTests: XCTestCase {
    func testHomeCurrencyUsesIndianGrouping() {
        // 1,50,000.00 rupees — Indian lakh grouping differs from standard grouping above 99,999.
        XCTAssertTrue(Money.format(minor: 150_000_00).contains("1,50,000.00"))
    }

    func testNonHomeCurrencyUsesStandardGrouping() {
        let formatted = Money.format(minor: 150_000_00, currencyCode: "USD")
        XCTAssertTrue(formatted.contains("150,000.00"))
        XCTAssertFalse(formatted.contains("1,50,000.00"))
    }
}

final class ExpenseDTOCurrencyCodingTests: XCTestCase {
    private let legacyJSON = """
    {"id":"\(UUID().uuidString)","amountMinor":500,"category":"food","note":"",
     "date":0,"createdAt":0,"updatedAt":0,"isDeleted":false}
    """

    func testMissingCurrencyCodeDecodesAsHomeCurrency() throws {
        let dto = try JSONDecoder().decode(ExpenseDTO.self, from: Data(legacyJSON.utf8))
        XCTAssertEqual(dto.currencyCode, Money.homeCurrency)
    }

    func testExplicitCurrencyCodeRoundTrips() throws {
        let original = ExpenseDTO(id: UUID(), amountMinor: 500, category: "food", note: "",
                                  date: Date(), createdAt: Date(), updatedAt: Date(),
                                  isDeleted: false, currencyCode: "USD")
        let roundTripped = try JSONDecoder().decode(ExpenseDTO.self, from: JSONEncoder().encode(original))
        XCTAssertEqual(roundTripped.currencyCode, "USD")
    }
}

final class MonthlySummaryCurrencyScopingTests: XCTestCase {
    private var utc: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "UTC")!
        return cal
    }

    private func day(_ y: Int, _ m: Int, _ d: Int) -> Date {
        utc.date(from: DateComponents(year: y, month: m, day: d, hour: 12))!
    }

    func testForeignCurrencyExpensesAreExcludedFromTotalsButCounted() {
        let month = day(2026, 3, 15)
        let expenses = [
            Expense(amountMinor: 1_000, category: .food, date: day(2026, 3, 1),
                   createdAt: month, updatedAt: month),
            Expense(amountMinor: 2_000, category: .transport, date: day(2026, 3, 2),
                   createdAt: month, updatedAt: month),
            Expense(amountMinor: 99_999, category: .shopping, date: day(2026, 3, 3),
                   createdAt: month, updatedAt: month, currencyCode: "USD"),
        ]

        let summary = MonthlySummary(expenses: expenses, month: month, calendar: utc)

        XCTAssertEqual(summary.totalMinor, 3_000)
        XCTAssertEqual(summary.byCategory.map(\.category).sorted(by: { $0.rawValue < $1.rawValue }),
                       [.food, .transport].sorted(by: { $0.rawValue < $1.rawValue }))
        XCTAssertEqual(summary.otherCurrencyCount, 1)
    }

    func testForeignCurrencyExpenseInADifferentMonthIsNotCountedEither() {
        let march = day(2026, 3, 15)
        let expenses = [Expense(amountMinor: 500, category: .food, date: day(2026, 2, 1),
                                createdAt: march, updatedAt: march, currencyCode: "USD")]

        XCTAssertEqual(MonthlySummary(expenses: expenses, month: march, calendar: utc).otherCurrencyCount, 0)
    }

    func testTrendExcludesForeignCurrencyExpenses() {
        let expenses = [
            Expense(amountMinor: 1_000, category: .food, date: day(2026, 4, 1),
                   createdAt: day(2026, 4, 1), updatedAt: day(2026, 4, 1)),
            Expense(amountMinor: 50_000, category: .shopping, date: day(2026, 4, 2),
                   createdAt: day(2026, 4, 2), updatedAt: day(2026, 4, 2), currencyCode: "EUR"),
        ]

        let trend = MonthlySummary.trend(expenses: expenses, endingAt: day(2026, 4, 15),
                                         months: 1, calendar: utc)

        XCTAssertEqual(trend.map(\.totalMinor), [1_000])
    }
}

@MainActor
final class CurrencyRepositoryTests: XCTestCase {
    private func makeExpenseRepo() throws -> ExpenseRepository {
        ExpenseRepository(context: ModelContext(try SpendlyStore.makeContainer(inMemory: true)))
    }

    func testAddDefaultsToHomeCurrency() throws {
        let repo = try makeExpenseRepo()
        try repo.add(amountMinor: 1_000, category: .food)

        XCTAssertEqual(try repo.activeExpenses().first?.currencyCode, Money.homeCurrency)
    }

    func testAddPersistsAnExplicitCurrency() throws {
        let repo = try makeExpenseRepo()
        try repo.add(amountMinor: 1_000, category: .food, currencyCode: "JPY")

        XCTAssertEqual(try repo.activeExpenses().first?.currencyCode, "JPY")
    }

    func testUpdateWithoutCurrencyLeavesItUnchanged() throws {
        let repo = try makeExpenseRepo()
        let expense = try repo.add(amountMinor: 1_000, category: .food, currencyCode: "USD")

        try repo.update(expense, amountMinor: 2_000, category: .food, note: "edited", date: expense.date)

        XCTAssertEqual(expense.currencyCode, "USD")
    }

    func testUpdateWithCurrencyOverwritesIt() throws {
        let repo = try makeExpenseRepo()
        let expense = try repo.add(amountMinor: 1_000, category: .food, currencyCode: "USD")

        try repo.update(expense, amountMinor: 2_000, category: .food, note: "", date: expense.date,
                        currencyCode: "EUR")

        XCTAssertEqual(expense.currencyCode, "EUR")
    }

    func testRecurringRuleGeneratesExpensesInItsOwnCurrency() throws {
        let container = try SpendlyStore.makeContainer(inMemory: true)
        let context = ModelContext(container)
        let recurringRepo = RecurringExpenseRepository(context: context)
        try recurringRepo.add(amountMinor: 5_000, category: .bills, dayOfMonth: 1, currencyCode: "GBP")

        XCTAssertEqual(try recurringRepo.generateDueExpenses(), 1)
        XCTAssertEqual(try ExpenseRepository(context: context).activeExpenses().first?.currencyCode, "GBP")
    }

    func testRecurringRuleUpdateWithoutCurrencyLeavesItUnchanged() throws {
        let context = ModelContext(try SpendlyStore.makeContainer(inMemory: true))
        let recurringRepo = RecurringExpenseRepository(context: context)
        let rule = try recurringRepo.add(amountMinor: 5_000, category: .bills, dayOfMonth: 1, currencyCode: "GBP")

        try recurringRepo.update(rule, amountMinor: 6_000, category: .bills, note: "", dayOfMonth: 2)

        XCTAssertEqual(rule.currencyCode, "GBP")
    }
}
