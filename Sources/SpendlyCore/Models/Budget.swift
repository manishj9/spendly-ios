import Foundation
import SwiftData

/// A monthly spending limit for one category. Local to this device for now (not synced).
@Model
public final class Budget {
    @Attribute(.unique) public var categoryRaw: String
    /// Limit in minor units (paise / cents).
    public var limitMinor: Int

    public init(category: ExpenseCategory, limitMinor: Int) {
        self.categoryRaw = category.rawValue
        self.limitMinor = limitMinor
    }

    public var category: ExpenseCategory { ExpenseCategory(rawValue: categoryRaw) ?? .other }
}
