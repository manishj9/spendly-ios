import SwiftUI
import SwiftData
import SpendlyCore

public struct ExpenseListView: View {
    @Environment(\.modelContext) private var context
    @Environment(SyncCoordinator.self) private var sync
    @Query(filter: #Predicate<Expense> { $0.isDeleted == false },
           sort: \Expense.date, order: .reverse)
    private var expenses: [Expense]

    @State private var editing: Expense?
    @State private var showingNew = false
    @State private var showingRecurring = false
    @State private var errorMessage: String?
    @State private var searchText = ""
    @State private var selectedCategory: ExpenseCategory?

    public init() {}

    private var filteredExpenses: [Expense] {
        expenses.filter { expense in
            (selectedCategory == nil || expense.category == selectedCategory)
                && (searchText.isEmpty
                    || expense.note.localizedCaseInsensitiveContains(searchText)
                    || expense.category.title.localizedCaseInsensitiveContains(searchText))
        }
    }

    private var isFiltering: Bool { selectedCategory != nil || !searchText.isEmpty }

    public var body: some View {
        NavigationStack {
            List {
                ForEach(filteredExpenses) { expense in
                    Button { editing = expense } label: { ExpenseRow(expense: expense) }
                        .buttonStyle(.plain)
                }
                .onDelete(perform: delete)
            }
            .overlay {
                if expenses.isEmpty {
                    ContentUnavailableView("No expenses yet", systemImage: "indianrupeesign.circle",
                                           description: Text("Tap + to add your first expense. It works offline."))
                } else if filteredExpenses.isEmpty {
                    ContentUnavailableView.search(text: searchText)
                }
            }
            .searchable(text: $searchText, prompt: "Search expenses")
            .safeAreaInset(edge: .top, spacing: 0) {
                VStack(spacing: 0) {
                    SyncBannerView()
                    if !expenses.isEmpty { categoryFilterBar }
                }
            }
            .navigationTitle("Expenses")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button { showingRecurring = true } label: { Label("Recurring", systemImage: "repeat") }
                }
                ToolbarItem(placement: .primaryAction) {
                    Button { showingNew = true } label: { Label("Add expense", systemImage: "plus") }
                }
            }
            .sheet(isPresented: $showingNew) { ExpenseEditView(expense: nil) }
            .sheet(isPresented: $showingRecurring) { RecurringExpenseListView() }
            .sheet(item: $editing) { ExpenseEditView(expense: $0) }
            .alert("Something went wrong", isPresented: .constant(errorMessage != nil)) {
                Button("OK") { errorMessage = nil }
            } message: { Text(errorMessage ?? "") }
            .refreshable { await sync.syncNow() }
        }
    }

    private var categoryFilterBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                FilterChip(title: "All", symbol: nil, isSelected: selectedCategory == nil) {
                    selectedCategory = nil
                }
                ForEach(ExpenseCategory.allCases) { category in
                    FilterChip(title: category.title, symbol: category.symbol,
                               isSelected: selectedCategory == category) {
                        selectedCategory = selectedCategory == category ? nil : category
                    }
                }
            }
            .padding(.horizontal)
            .padding(.vertical, 8)
        }
    }

    private func delete(at offsets: IndexSet) {
        let repo = ExpenseRepository(context: context)
        do {
            for index in offsets { try repo.delete(filteredExpenses[index]) }
            sync.refreshPending()
            Task { await sync.syncNow() }
        } catch { errorMessage = error.localizedDescription }
    }
}

private struct FilterChip: View {
    let title: String
    let symbol: String?
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label {
                Text(title)
            } icon: {
                if let symbol { Image(systemName: symbol) }
            }
            .font(.footnote.weight(.medium))
            .padding(.horizontal, 12).padding(.vertical, 6)
            .foregroundStyle(isSelected ? Color.white : Color.primary)
            .background(isSelected ? Color.accentColor : Color(white: 0.5).opacity(0.15), in: Capsule())
        }
        .buttonStyle(.plain)
    }
}

private struct ExpenseRow: View {
    let expense: Expense

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: expense.category.symbol)
                .frame(width: 36, height: 36)
                .background(.tint.opacity(0.15), in: Circle())
            VStack(alignment: .leading, spacing: 2) {
                Text(expense.note.isEmpty ? expense.category.title : expense.note).font(.body)
                Text(expense.date, format: .dateTime.day().month().year())
                    .font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            if expense.syncState == .pending {
                Image(systemName: "clock").font(.caption).foregroundStyle(.secondary)
                    .accessibilityLabel("Waiting to sync")
            }
            Text(Money.format(minor: expense.amountMinor)).font(.body.monospacedDigit())
        }
        .contentShape(Rectangle())
    }
}
