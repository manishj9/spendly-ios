import Foundation
import SwiftData

/// A rule that auto-adds a regular `Expense` on a given day of every month, starting the month
/// the rule was created. Not synced to the backend (yet) — like `Budget`, this is a local,
/// per-device setting; only the `Expense` rows it generates sync normally.
@Model
public final class RecurringExpense {
    @Attribute(.unique) public var id: UUID
    public var amountMinor: Int
    public var categoryRaw: String
    public var note: String
    public var currencyCode: String = Money.homeCurrency
    /// 1...31. Clamped to the actual month length when generating (e.g. 31 becomes Feb's 28/29).
    public var dayOfMonth: Int
    public var isActive: Bool
    /// First-of-month marker for the month this rule starts generating from.
    public var startMonth: Date
    /// First-of-month marker for the most recent month an `Expense` has been generated for.
    /// `nil` means nothing has been generated yet.
    public var lastGeneratedMonth: Date?

    public init(id: UUID = UUID(), amountMinor: Int, category: ExpenseCategory, note: String = "",
               dayOfMonth: Int, startMonth: Date, isActive: Bool = true,
               currencyCode: String = Money.homeCurrency) {
        self.id = id
        self.amountMinor = amountMinor
        self.categoryRaw = category.rawValue
        self.note = note
        self.currencyCode = currencyCode
        self.dayOfMonth = dayOfMonth
        self.startMonth = startMonth
        self.isActive = isActive
        self.lastGeneratedMonth = nil
    }

    public var category: ExpenseCategory {
        get { ExpenseCategory(rawValue: categoryRaw) ?? .other }
        set { categoryRaw = newValue.rawValue }
    }
}
