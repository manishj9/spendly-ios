import SwiftUI
import SwiftData
import SpendlyCore

/// Sheet for setting a monthly spending limit per category.
/// Leaving a field blank removes that category's budget.
///
/// Drawn as our own bottom-anchored panel inside a `.fullScreenCover`, not a system `.sheet` — see
/// the matching note on `ExpenseDetailView` for why.
struct BudgetEditView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query private var budgets: [Budget]

    @State private var categoryText: [ExpenseCategory: String] = [:]
    @State private var errorMessage: String?
    @State private var hasLoaded = false

    var body: some View {
        ZStack(alignment: .bottom) {
            Color.black.opacity(0.35)
                .ignoresSafeArea()
                .onTapGesture { dismiss() }

            panel
                .ignoresSafeArea(edges: .bottom)
        }
        .presentationBackground(.clear)
        .onAppear(perform: load)
    }

    private var panel: some View {
        VStack(spacing: 0) {
            Capsule()
                .fill(Color.secondary.opacity(0.35))
                .frame(width: 36, height: 5)
                .padding(.top, 8)

            HStack {
                Button("Cancel") { dismiss() }
                    .buttonStyle(PillButtonStyle(filled: false))
                Spacer()
            }
            .overlay {
                Text("Budget").font(Typography.headline)
            }
            .padding(.horizontal, Metrics.pageMargin)
            .padding(.top, 12)
            .padding(.bottom, 4)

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
                .padding(.top, 16)
            }

            // Breathing room above the home indicator, since the panel's own height is now
            // content-driven rather than a fixed detent height.
            Color.clear.frame(height: 40)
        }
        .frame(maxWidth: .infinity)
        .background(Color.appBackground)
        .clipShape(.rect(topLeadingRadius: 20, topTrailingRadius: 20))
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
