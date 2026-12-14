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
    /// Expenses this month logged in a currency other than `Money.homeCurrency` — excluded from
    /// every total above (there's no conversion rate to combine them with), but counted here so
    /// the UI can say they exist rather than silently dropping them.
    public let otherCurrencyCount: Int

    public init(entries: [(date: Date, category: ExpenseCategory, amountMinor: Int)],
                month: Date, calendar: Calendar = .current, otherCurrencyCount: Int = 0) {
        let inMonth = entries.filter { calendar.isDate($0.date, equalTo: month, toGranularity: .month) }
        totalMinor = inMonth.reduce(0) { $0 + $1.amountMinor }

        byCategory = Dictionary(grouping: inMonth, by: \.category)
            .map { CategoryTotal(category: $0.key, totalMinor: $0.value.reduce(0) { $0 + $1.amountMinor }) }
            .sorted { $0.totalMinor > $1.totalMinor }

        byDay = Dictionary(grouping: inMonth, by: { calendar.startOfDay(for: $0.date) })
            .map { DayTotal(day: $0.key, totalMinor: $0.value.reduce(0) { $0 + $1.amountMinor }) }
            .sorted { $0.day < $1.day }

        self.otherCurrencyCount = otherCurrencyCount
    }

    public init(expenses: [Expense], month: Date, calendar: Calendar = .current) {
        let active = expenses.filter { !$0.isDeleted }
        let home = active.filter { $0.currencyCode == Money.homeCurrency }
        let otherInMonth = active
            .filter { $0.currencyCode != Money.homeCurrency }
            .filter { calendar.isDate($0.date, equalTo: month, toGranularity: .month) }
            .count
        self.init(entries: home.map { ($0.date, $0.category, $0.amountMinor) },
                  month: month, calendar: calendar, otherCurrencyCount: otherInMonth)
    }

    public static func == (lhs: MonthlySummary, rhs: MonthlySummary) -> Bool {
        lhs.totalMinor == rhs.totalMinor && lhs.byCategory == rhs.byCategory && lhs.byDay == rhs.byDay
            && lhs.otherCurrencyCount == rhs.otherCurrencyCount
    }


    /// Total spend per month for the `count` months ending at `month` (inclusive), oldest first.
    /// A month with no spending still appears with a zero total, so a trend chart has no gaps.
    public static func trend(entries: [(date: Date, category: ExpenseCategory, amountMinor: Int)],
                             endingAt month: Date, months count: Int,
                             calendar: Calendar = .current) -> [MonthlyTrend] {
        let endMonth = calendar.date(from: calendar.dateComponents([.year, .month], from: month))!
        return (0..<count).reversed().map { offset in
            let bucket = calendar.date(byAdding: .month, value: -offset, to: endMonth)!
            let total = entries
                .filter { calendar.isDate($0.date, equalTo: bucket, toGranularity: .month) }
                .reduce(0) { $0 + $1.amountMinor }
            return MonthlyTrend(month: bucket, totalMinor: total)
        }
    }

    public static func trend(expenses: [Expense], endingAt month: Date, months count: Int,
                             calendar: Calendar = .current) -> [MonthlyTrend] {
        trend(entries: expenses.filter { !$0.isDeleted && $0.currencyCode == Money.homeCurrency }
                .map { ($0.date, $0.category, $0.amountMinor) },
              endingAt: month, months: count, calendar: calendar)
    }
}

/// One point on the spending-trend chart: a month and what was spent in it.
public struct MonthlyTrend: Equatable, Sendable, Identifiable {
    /// First-of-month marker.
    public var month: Date
    public var totalMinor: Int
    public var id: Date { month }
}
