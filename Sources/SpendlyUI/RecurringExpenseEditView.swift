import SwiftUI
import SwiftData
import SpendlyCore

struct RecurringExpenseEditView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(SyncCoordinator.self) private var sync

    let rule: RecurringExpense?
    @State private var amountText: String
    @State private var category: ExpenseCategory
    @State private var note: String
    @State private var dayOfMonth: Int
    @State private var errorMessage: String?

    init(rule: RecurringExpense?) {
        self.rule = rule
        _amountText = State(initialValue: rule.map { String(format: "%.2f", Double($0.amountMinor) / 100) } ?? "")
        _category = State(initialValue: rule?.category ?? .bills)
        _note = State(initialValue: rule?.note ?? "")
        _dayOfMonth = State(initialValue: rule?.dayOfMonth ?? 1)
    }

    private var parsedAmount: Int? { Money.minorUnits(from: amountText) }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Amount", text: $amountText)
                        #if os(iOS)
                        .keyboardType(.decimalPad)
                        #endif
                    if !amountText.isEmpty && parsedAmount == nil {
                        Text("Enter a positive amount with up to 2 decimals.")
                            .font(.footnote).foregroundStyle(.red)
                    }
                }
                Section {
                    Picker("Category", selection: $category) {
                        ForEach(ExpenseCategory.allCases) { Label($0.title, systemImage: $0.symbol).tag($0) }
                    }
                    Picker("Day of month", selection: $dayOfMonth) {
                        ForEach(1...31, id: \.self) { Text("\($0)").tag($0) }
                    }
                    TextField("Note (optional)", text: $note)
                } footer: {
                    Text("Added automatically on this day every month. A day past the end of a shorter month lands on its last day.")
                }
                if let errorMessage { Text(errorMessage).foregroundStyle(.red) }
            }
            .navigationTitle(rule == nil ? "New recurring expense" : "Edit recurring expense")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save).disabled(parsedAmount == nil)
                }
            }
        }
    }

    private func save() {
        guard let amount = parsedAmount else { return }
        let repo = RecurringExpenseRepository(context: context)
        do {
            if let rule {
                try repo.update(rule, amountMinor: amount, category: category, note: note, dayOfMonth: dayOfMonth)
            } else {
                try repo.add(amountMinor: amount, category: category, note: note, dayOfMonth: dayOfMonth)
            }
            // So this month's expense appears right away if the day has already passed, rather
            // than waiting for the next app launch.
            if try repo.generateDueExpenses() > 0 {
                sync.refreshPending()
                Task { await sync.syncNow() }
            }
            dismiss()
        } catch { errorMessage = error.localizedDescription }
    }
}
