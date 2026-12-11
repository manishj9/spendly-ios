import Foundation

/// Pure calculation behind the dashboard charts, so it can be unit-tested without any UI.
public struct MonthlySummary: Equatable, Sendable {
    public struct CategoryTotal: Equatable, Sendable, Identifiable {
        public var category: ExpenseCategory
        public var totalMinor: Int
        public var id: ExpenseCategory { category }
    }

    public struct DayTotal: Equatable, Sendable, Identifiable {
        public var day: Date
        public var totalMinor: Int
        public var id: Date { day }
    }

    public let totalMinor: Int
    /// Largest spend first.
    public let byCategory: [CategoryTotal]
    /// Ascending by day; only days that have spending.
    public let byDay: [DayTotal]

    public init(entries: [(date: Date, category: ExpenseCategory, amountMinor: Int)],
                month: Date, calendar: Calendar = .current) {
        let inMonth = entries.filter { calendar.isDate($0.date, equalTo: month, toGranularity: .month) }
        totalMinor = inMonth.reduce(0) { $0 + $1.amountMinor }

        byCategory = Dictionary(grouping: inMonth, by: \.category)
            .map { CategoryTotal(category: $0.key, totalMinor: $0.value.reduce(0) { $0 + $1.amountMinor }) }
            .sorted { $0.totalMinor > $1.totalMinor }

        byDay = Dictionary(grouping: inMonth, by: { calendar.startOfDay(for: $0.date) })
            .map { DayTotal(day: $0.key, totalMinor: $0.value.reduce(0) { $0 + $1.amountMinor }) }
            .sorted { $0.day < $1.day }
    }

    public init(expenses: [Expense], month: Date, calendar: Calendar = .current) {
        self.init(entries: expenses.filter { !$0.isDeleted }
                    .map { ($0.date, $0.category, $0.amountMinor) },
                  month: month, calendar: calendar)
    }

    public static func == (lhs: MonthlySummary, rhs: MonthlySummary) -> Bool {
        lhs.totalMinor == rhs.totalMinor && lhs.byCategory == rhs.byCategory && lhs.byDay == rhs.byDay
    }

    /// How this month's spending looks against each budget: overall first, then by category,
    /// largest fraction of its budget first so the one most worth worrying about leads.
    public func budgetProgress(budgets: [Budget]) -> [BudgetProgress] {
        budgets.map { budget in
            let spent = budget.category
                .map { category in byCategory.first { $0.category == category }?.totalMinor ?? 0 }
                ?? totalMinor
            return BudgetProgress(category: budget.category, budgetMinor: budget.amountMinor, spentMinor: spent)
        }.sorted { $0.fraction > $1.fraction }
    }
}

/// One budget line on the dashboard: a limit and what's actually been spent against it.
public struct BudgetProgress: Equatable, Sendable, Identifiable {
    /// `nil` is the overall monthly budget; otherwise the limit for just that category.
    public var category: ExpenseCategory?
    public var budgetMinor: Int
    public var spentMinor: Int

    public var id: String { category?.rawValue ?? "overall" }
    /// 0...1+ ; can exceed 1 when over budget.
    public var fraction: Double { budgetMinor > 0 ? Double(spentMinor) / Double(budgetMinor) : 0 }
    public var isOverBudget: Bool { spentMinor > budgetMinor }
}
