import SwiftUI
import SwiftData
import SpendlyCore

struct ExpenseEditView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(SyncCoordinator.self) private var sync

    let expense: Expense?
    @State private var amountText: String
    @State private var category: ExpenseCategory
    @State private var note: String
    @State private var date: Date
    @State private var errorMessage: String?

    init(expense: Expense?) {
        self.expense = expense
        _amountText = State(initialValue: expense.map { String(format: "%.2f", Double($0.amountMinor) / 100) } ?? "")
        _category = State(initialValue: expense?.category ?? .food)
        _note = State(initialValue: expense?.note ?? "")
        _date = State(initialValue: expense?.date ?? Date())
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
                    DatePicker("Date", selection: $date, displayedComponents: .date)
                    TextField("Note (optional)", text: $note)
                }
                if let errorMessage { Text(errorMessage).foregroundStyle(.red) }
            }
            .navigationTitle(expense == nil ? "New expense" : "Edit expense")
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
        let repo = ExpenseRepository(context: context)
        do {
            if let expense {
                try repo.update(expense, amountMinor: amount, category: category, note: note, date: date)
            } else {
                try repo.add(amountMinor: amount, category: category, note: note, date: date)
            }
            sync.refreshPending()
            Task { await sync.syncNow() }
            dismiss()
        } catch { errorMessage = error.localizedDescription }
    }
}
