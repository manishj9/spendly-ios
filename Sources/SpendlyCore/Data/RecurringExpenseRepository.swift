import Foundation
import SwiftData

/// All recurring-expense reads/writes go through here, mirroring `BudgetRepository`.
@MainActor
public final class RecurringExpenseRepository {
    private let context: ModelContext
    private let now: NowProvider
    private let calendar: Calendar

    public init(context: ModelContext, now: @escaping NowProvider = { Date() }, calendar: Calendar = .current) {
        self.context = context
        self.now = now
        self.calendar = calendar
    }

    @discardableResult
    public func add(amountMinor: Int, category: ExpenseCategory, note: String = "",
                    dayOfMonth: Int, currencyCode: String = Money.homeCurrency) throws -> RecurringExpense {
        guard amountMinor > 0 else { throw ExpenseError.invalidAmount }
        guard (1...31).contains(dayOfMonth) else { throw ExpenseError.invalidDayOfMonth }
        let rule = RecurringExpense(amountMinor: amountMinor, category: category, note: note,
                                    dayOfMonth: dayOfMonth, startMonth: startOfMonth(now()),
                                    currencyCode: currencyCode)
        context.insert(rule)
        try context.save()
        return rule
    }

    /// `currencyCode: nil` (the default) leaves the rule's currency as it was.
    public func update(_ rule: RecurringExpense, amountMinor: Int, category: ExpenseCategory,
                       note: String, dayOfMonth: Int, currencyCode: String? = nil) throws {
        guard amountMinor > 0 else { throw ExpenseError.invalidAmount }
        guard (1...31).contains(dayOfMonth) else { throw ExpenseError.invalidDayOfMonth }
        rule.amountMinor = amountMinor
        rule.category = category
        rule.note = note
        rule.dayOfMonth = dayOfMonth
        if let currencyCode { rule.currencyCode = currencyCode }
        try context.save()
    }

    public func setActive(_ rule: RecurringExpense, isActive: Bool) throws {
        rule.isActive = isActive
        try context.save()
    }

    public func delete(_ rule: RecurringExpense) throws {
        context.delete(rule)
        try context.save()
    }

    public func all() throws -> [RecurringExpense] {
        try context.fetch(FetchDescriptor<RecurringExpense>(
            sortBy: [SortDescriptor(\.dayOfMonth)]))
    }

    /// Creates a regular, normally-syncing `Expense` for every month from each active rule's
    /// start month through the current one that hasn't been generated yet. Safe to call on every
    /// launch: a month already generated is skipped, so it never creates duplicates, and a rule
    /// left untouched for a while backfills every month it missed.
    @discardableResult
    public func generateDueExpenses() throws -> Int {
        let expenseRepo = ExpenseRepository(context: context, now: now)
        let currentMonth = startOfMonth(now())
        var created = 0

        for rule in try all() where rule.isActive {
            var month = rule.lastGeneratedMonth.map { nextMonth($0) } ?? rule.startMonth
            while month <= currentMonth {
                try expenseRepo.add(amountMinor: rule.amountMinor, category: rule.category,
                                    note: rule.note, date: dateClamped(day: rule.dayOfMonth, inMonth: month),
                                    currencyCode: rule.currencyCode)
                rule.lastGeneratedMonth = month
                created += 1
                month = nextMonth(month)
            }
        }
        if created > 0 { try context.save() }
        return created
    }

    private func startOfMonth(_ date: Date) -> Date {
        calendar.date(from: calendar.dateComponents([.year, .month], from: date))!
    }

    private func nextMonth(_ month: Date) -> Date {
        calendar.date(byAdding: .month, value: 1, to: month)!
    }

    private func dateClamped(day: Int, inMonth month: Date) -> Date {
        let daysInMonth = calendar.range(of: .day, in: .month, for: month)!.count
        var components = calendar.dateComponents([.year, .month], from: month)
        components.day = min(day, daysInMonth)
        return calendar.date(from: components)!
    }
}
