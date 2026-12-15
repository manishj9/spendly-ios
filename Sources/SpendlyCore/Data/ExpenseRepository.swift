import Foundation
import SwiftData

public typealias NowProvider = @Sendable () -> Date

public enum ExpenseError: Error, Equatable {
    case invalidAmount
    case invalidDayOfMonth
}

public enum SpendlyStore {
    /// Lives in the shared App Group container, not the app's own sandbox, so the Home Screen
    /// widget extension (a separate process and bundle) can open the same store read-only.
    public static let appGroupID = "group.com.manishjawale.spendly"

    public static func makeContainer(inMemory: Bool = false) throws -> ModelContainer {
        try ModelContainer(for: Expense.self, Budget.self, RecurringExpense.self,
                           configurations: ModelConfiguration(isStoredInMemoryOnly: inMemory,
                                                              groupContainer: .identifier(appGroupID)))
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
                    date: Date? = nil, currencyCode: String = Money.homeCurrency) throws -> Expense {
        guard amountMinor > 0 else { throw ExpenseError.invalidAmount }
        let t = stamp()
        let expense = Expense(amountMinor: amountMinor, category: category, note: note,
                              date: date ?? t, createdAt: t, updatedAt: t, currencyCode: currencyCode)
        context.insert(expense)
        try context.save()
        return expense
    }

    /// `currencyCode: nil` (the default) leaves the expense's currency as it was — every existing
    /// caller that doesn't deal in currencies at all should never silently reset one to `homeCurrency`.
    public func update(_ expense: Expense, amountMinor: Int, category: ExpenseCategory,
                       note: String, date: Date, currencyCode: String? = nil) throws {
        guard amountMinor > 0 else { throw ExpenseError.invalidAmount }
        expense.amountMinor = amountMinor
        expense.category = category
        expense.note = note
        expense.date = date
        if let currencyCode { expense.currencyCode = currencyCode }
        touch(expense)
        try context.save()
    }

    /// Soft delete: keeps a tombstone so the deletion can reach other devices.
    public func delete(_ expense: Expense) throws {
        expense.isDeleted = true
        touch(expense)
        try context.save()
    }

    /// Filters `isDeleted` in Swift rather than in the fetch predicate: some SwiftData versions
    /// mis-evaluate `#Predicate { $0.isDeleted == false }` for a row whose Bool was flipped to
    /// `true` after insert (as opposed to one created that way), wrongly still including it.
    public func activeExpenses() throws -> [Expense] {
        try context.fetch(FetchDescriptor<Expense>(sortBy: [SortDescriptor(\.date, order: .reverse)]))
            .filter { !$0.isDeleted }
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
