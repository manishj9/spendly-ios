import SwiftUI
import SwiftData
import SpendlyCore

struct RecurringExpenseListView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \RecurringExpense.dayOfMonth) private var rules: [RecurringExpense]

    @State private var editing: RecurringExpense?
    @State private var showingNew = false
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            List {
                if rules.isEmpty {
                    ContentUnavailableView("No recurring expenses", systemImage: "repeat",
                                           description: Text("Tap + to add one, like rent or a subscription."))
                } else {
                    ForEach(rules) { rule in
                        Button { editing = rule } label: { RecurringExpenseRow(rule: rule) }
                            .buttonStyle(.plain)
                            .swipeActions {
                                Button("Delete", role: .destructive) { delete(rule) }
                                Button(rule.isActive ? "Pause" : "Resume") { toggleActive(rule) }
                                    .tint(.orange)
                            }
                    }
                }
            }
            .navigationTitle("Recurring expenses")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Done") { dismiss() } }
                ToolbarItem(placement: .primaryAction) {
                    Button { showingNew = true } label: { Label("Add", systemImage: "plus") }
                }
            }
            .sheet(isPresented: $showingNew) { RecurringExpenseEditView(rule: nil) }
            .sheet(item: $editing) { RecurringExpenseEditView(rule: $0) }
            .alert("Something went wrong", isPresented: .constant(errorMessage != nil)) {
                Button("OK") { errorMessage = nil }
            } message: { Text(errorMessage ?? "") }
        }
    }

    private func toggleActive(_ rule: RecurringExpense) {
        do { try RecurringExpenseRepository(context: context).setActive(rule, isActive: !rule.isActive) }
        catch { errorMessage = error.localizedDescription }
    }

    private func delete(_ rule: RecurringExpense) {
        do { try RecurringExpenseRepository(context: context).delete(rule) }
        catch { errorMessage = error.localizedDescription }
    }
}

private struct RecurringExpenseRow: View {
    let rule: RecurringExpense

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: rule.category.symbol)
                .frame(width: 36, height: 36)
                .background(.tint.opacity(0.15), in: Circle())
            VStack(alignment: .leading, spacing: 2) {
                Text(rule.note.isEmpty ? rule.category.title : rule.note).font(.body)
                Text("Day \(rule.dayOfMonth) of every month").font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            if !rule.isActive {
                Text("Paused").font(.caption).foregroundStyle(.secondary)
            }
            Text(Money.format(minor: rule.amountMinor)).font(.body.monospacedDigit())
                .foregroundStyle(rule.isActive ? .primary : .secondary)
        }
        .contentShape(Rectangle())
    }
}
