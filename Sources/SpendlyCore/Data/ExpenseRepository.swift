import Foundation
import SwiftData

public typealias NowProvider = @Sendable () -> Date

public enum ExpenseError: Error, Equatable {
    case invalidAmount
    case invalidDayOfMonth
}

public enum SpendlyStore {
    public static func makeContainer(inMemory: Bool = false) throws -> ModelContainer {
        try ModelContainer(for: Expense.self, Budget.self, RecurringExpense.self,
                           configurations: ModelConfiguration(isStoredInMemoryOnly: inMemory))
    }
}

/// All local reads/writes go through here. Every mutation bumps `updatedAt` and marks the row pending.
@MainActor
public final class ExpenseRepository {
    private let context: ModelContext
    private let now: NowProvider

    public init(context: ModelContext, now: @escaping NowProvider = { Date() }) {
        self.context = context
        self.now = now
    }

    /// Millisecond precision so timestamps survive a round-trip through Firestore unchanged.
    private func stamp() -> Date {
        Date(timeIntervalSince1970: (now().timeIntervalSince1970 * 1000).rounded() / 1000)
    }

    @discardableResult
    public func add(amountMinor: Int, category: ExpenseCategory, note: String = "",
                    date: Date? = nil) throws -> Expense {
        guard amountMinor > 0 else { throw ExpenseError.invalidAmount }
        let t = stamp()
        let expense = Expense(amountMinor: amountMinor, category: category, note: note,
                              date: date ?? t, createdAt: t, updatedAt: t)
        context.insert(expense)
        try context.save()
        return expense
    }

    public func update(_ expense: Expense, amountMinor: Int, category: ExpenseCategory,
                       note: String, date: Date) throws {
        guard amountMinor > 0 else { throw ExpenseError.invalidAmount }
        expense.amountMinor = amountMinor
        expense.category = category
        expense.note = note
        expense.date = date
        touch(expense)
        try context.save()
    }

    /// Soft delete: keeps a tombstone so the deletion can reach other devices.
    public func delete(_ expense: Expense) throws {
        expense.isDeleted = true
        touch(expense)
        try context.save()
    }

    public func activeExpenses() throws -> [Expense] {
        let descriptor = FetchDescriptor<Expense>(
            predicate: #Predicate { $0.isDeleted == false },
            sortBy: [SortDescriptor(\.date, order: .reverse)])
        return try context.fetch(descriptor)
    }

    public func pendingCount() throws -> Int {
        let pending = SyncState.pending.rawValue
        return try context.fetchCount(FetchDescriptor<Expense>(
            predicate: #Predicate { $0.syncStateRaw == pending }))
    }

    private func touch(_ expense: Expense) {
        expense.updatedAt = stamp()
        expense.syncState = .pending
    }
}
