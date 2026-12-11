import Foundation
import SwiftData

/// All budget reads/writes go through here, mirroring `ExpenseRepository`.
@MainActor
public final class BudgetRepository {
    private let context: ModelContext

    public init(context: ModelContext) {
        self.context = context
    }

    /// `amountMinor: nil` removes the budget; otherwise sets or replaces it.
    public func setBudget(for category: ExpenseCategory?, amountMinor: Int?) throws {
        let id = category.map(\.rawValue) ?? Budget.overallID
        let existing = try context.fetch(FetchDescriptor<Budget>(
            predicate: #Predicate { $0.id == id })).first

        guard let amountMinor, amountMinor > 0 else {
            if let existing { context.delete(existing) }
            try context.save()
            return
        }

        if let existing {
            existing.amountMinor = amountMinor
        } else {
            context.insert(Budget(category: category, amountMinor: amountMinor))
        }
        try context.save()
    }

    public func overallBudget() throws -> Budget? {
        let id = Budget.overallID
        return try context.fetch(FetchDescriptor<Budget>(predicate: #Predicate { $0.id == id })).first
    }

    public func allBudgets() throws -> [Budget] {
        try context.fetch(FetchDescriptor<Budget>())
    }
}
