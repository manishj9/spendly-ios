import SwiftUI
import SwiftData
import SpendlyCore

/// Sheet for setting the overall monthly budget and an optional limit per category.
/// Leaving a field blank removes that budget.
struct BudgetEditView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    @State private var overallText: String
    @State private var categoryText: [ExpenseCategory: String]
    @State private var errorMessage: String?

    init(budgets: [Budget]) {
        let overall = budgets.first { $0.category == nil }
        _overallText = State(initialValue: overall.map { Self.text(for: $0.amountMinor) } ?? "")

        var byCategory: [ExpenseCategory: String] = [:]
        for budget in budgets {
            if let category = budget.category { byCategory[category] = Self.text(for: budget.amountMinor) }
        }
        _categoryText = State(initialValue: byCategory)
    }

    private static func text(for amountMinor: Int) -> String {
        String(format: "%.2f", Double(amountMinor) / 100)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Overall budget", text: $overallText)
                        #if os(iOS)
                        .keyboardType(.decimalPad)
                        #endif
                } footer: {
                    Text("Leave a field blank to remove that budget.")
                }
                Section("By category") {
                    ForEach(ExpenseCategory.allCases) { category in
                        LabeledContent {
                            TextField("None", text: binding(for: category))
                                #if os(iOS)
                                .keyboardType(.decimalPad)
                                #endif
                                .multilineTextAlignment(.trailing)
                        } label: {
                            Label(category.title, systemImage: category.symbol)
                        }
                    }
                }
                if let errorMessage { Text(errorMessage).foregroundStyle(.red) }
            }
            .navigationTitle("Budget")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Save", action: save) }
            }
        }
    }

    private func binding(for category: ExpenseCategory) -> Binding<String> {
        Binding(get: { categoryText[category] ?? "" }, set: { categoryText[category] = $0 })
    }

    private func save() {
        let repo = BudgetRepository(context: context)
        do {
            try repo.setBudget(for: nil, amountMinor: Money.minorUnits(from: overallText))
            for category in ExpenseCategory.allCases {
                try repo.setBudget(for: category, amountMinor: Money.minorUnits(from: categoryText[category] ?? ""))
            }
            dismiss()
        } catch { errorMessage = error.localizedDescription }
    }
}
