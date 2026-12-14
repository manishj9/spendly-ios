import Foundation
import SwiftData

/// Reads and writes budgets. At most one budget per category.
@MainActor
public final class BudgetRepository {
    private let context: ModelContext

    public init(context: ModelContext) { self.context = context }

    /// Sets the limit for a category, or removes the budget when `limitMinor` is nil.
    public func set(limitMinor: Int?, for category: ExpenseCategory) throws {
        let raw = category.rawValue
        let existing = try context.fetch(FetchDescriptor<Budget>(predicate: #Predicate { $0.categoryRaw == raw })).first
        switch (existing, limitMinor) {
        case let (existing?, limit?): existing.limitMinor = limit
        case let (existing?, nil): context.delete(existing)
        case let (nil, limit?): context.insert(Budget(category: category, limitMinor: limit))
        case (nil, nil): break
        }
        try context.save()
    }
}
