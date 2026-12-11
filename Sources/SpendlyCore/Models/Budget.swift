import Foundation
import SwiftData

/// A spending limit the dashboard tracks against. `category == nil` is the overall monthly
/// budget; otherwise it's the limit for just that category. Not synced to the backend (yet) —
/// budgets are a local, per-device setting for now.
@Model
public final class Budget {
    @Attribute(.unique) public var id: String
    public var amountMinor: Int
    public var categoryRaw: String?

    public init(category: ExpenseCategory?, amountMinor: Int) {
        self.id = category.map(\.rawValue) ?? Budget.overallID
        self.amountMinor = amountMinor
        self.categoryRaw = category?.rawValue
    }

    static let overallID = "overall"

    public var category: ExpenseCategory? {
        get { categoryRaw.flatMap(ExpenseCategory.init(rawValue:)) }
        set { categoryRaw = newValue?.rawValue }
    }
}
