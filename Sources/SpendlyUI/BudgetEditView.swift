import SwiftUI
import SwiftData
import SpendlyCore

/// Sheet for setting a monthly spending limit per category.
/// Leaving a field blank removes that category's budget.
struct BudgetEditView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query private var budgets: [Budget]

    @State private var categoryText: [ExpenseCategory: String] = [:]
    @State private var errorMessage: String?
    @State private var hasLoaded = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: Metrics.sectionSpacing) {
                    categoryCard
                    if let errorMessage {
                        ErrorBanner(errorMessage)
                    }
                    Text("You'll see a warning at 80% of a limit, and an alert when you go over.")
                        .font(Typography.caption).foregroundStyle(.secondary)
                    Button("Save", action: save).buttonStyle(PrimaryButtonStyle())
                }
                .padding(.horizontal, Metrics.pageMargin)
                .padding(.vertical, 16)
            }
            .background(Color.appBackground)
            .navigationTitle("Budget")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            }
            .onAppear(perform: load)
        }
        // Fixed-height form, not a scrolling list — see the matching note in ExpenseEditView.
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    private func load() {
        guard !hasLoaded else { return }
        hasLoaded = true
        for budget in budgets { categoryText[budget.category] = Self.text(for: budget.limitMinor) }
    }

    private static func text(for limitMinor: Int) -> String {
        String(format: "%.2f", Double(limitMinor) / 100)
    }

    private var categoryCard: some View {
        VStack(spacing: 0) {
            ForEach(Array(ExpenseCategory.allCases.enumerated()), id: \.element) { index, category in
                if index > 0 { Divider().padding(.leading, 52) }
                HStack(spacing: 12) {
                    CategoryIcon(category: category, size: 32)
                    Text(category.title).font(Typography.body)
                    Spacer()
                    TextField("None", text: binding(for: category))
                        #if os(iOS)
                        .keyboardType(.decimalPad)
                        #endif
                        .font(Typography.bodyMedium)
                        .multilineTextAlignment(.trailing)
                        .frame(width: 90)
                }
                .padding(.vertical, 8)
            }
        }
        .cardStyle()
    }

    private func binding(for category: ExpenseCategory) -> Binding<String> {
        Binding(get: { categoryText[category] ?? "" }, set: { categoryText[category] = $0 })
    }

    private func save() {
        let repo = BudgetRepository(context: context)
        do {
            for category in ExpenseCategory.allCases {
                try repo.set(limitMinor: Money.minorUnits(from: categoryText[category] ?? ""), for: category)
            }
            dismiss()
        } catch { errorMessage = error.localizedDescription }
    }
}
