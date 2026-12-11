import SwiftUI
import SwiftData
import Charts
import SpendlyCore

public struct DashboardView: View {
    @Query(filter: #Predicate<Expense> { $0.isDeleted == false }) private var expenses: [Expense]
    @Query private var budgets: [Budget]
    @State private var month = Date()
    @State private var editingBudget = false

    public init() {}

    private var summary: MonthlySummary { MonthlySummary(expenses: expenses, month: month) }
    private var isCurrentMonth: Bool { Calendar.current.isDate(month, equalTo: Date(), toGranularity: .month) }

    public var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    monthPicker
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Spent this month").font(.subheadline).foregroundStyle(.secondary)
                        Text(Money.format(minor: summary.totalMinor)).font(.largeTitle.bold().monospacedDigit())
                    }
                    if !budgets.isEmpty { budgetSection }
                    if summary.totalMinor == 0 {
                        ContentUnavailableView("Nothing spent", systemImage: "chart.pie",
                                               description: Text("Add expenses to see your breakdown."))
                    } else {
                        categoryChart
                        dailyChart
                    }
                }
                .padding()
            }
            .navigationTitle("Summary")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button { editingBudget = true } label: { Label("Budget", systemImage: "target") }
                }
            }
            .sheet(isPresented: $editingBudget) { BudgetEditView(budgets: budgets) }
        }
    }

    private var budgetSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Budget").font(.headline)
            ForEach(summary.budgetProgress(budgets: budgets)) { progress in
                BudgetProgressRow(progress: progress, isCurrentMonth: isCurrentMonth)
            }
        }
    }

    private var monthPicker: some View {
        HStack {
            Button { shift(-1) } label: { Image(systemName: "chevron.left") }
                .accessibilityLabel("Previous month")
            Spacer()
            Text(month, format: .dateTime.month(.wide).year()).font(.headline)
            Spacer()
            Button { shift(1) } label: { Image(systemName: "chevron.right") }
                .accessibilityLabel("Next month")
        }
    }

    private var categoryChart: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("By category").font(.headline)
            Chart(summary.byCategory) { item in
                SectorMark(angle: .value("Spent", item.totalMinor), innerRadius: .ratio(0.6), angularInset: 2)
                    .foregroundStyle(by: .value("Category", item.category.title))
            }
            .frame(height: 220)
        }
    }

    private var dailyChart: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Daily spending").font(.headline)
            Chart(summary.byDay) { item in
                BarMark(x: .value("Day", item.day, unit: .day), y: .value("Spent", Double(item.totalMinor) / 100))
            }
            .frame(height: 200)
        }
    }

    private func shift(_ months: Int) {
        month = Calendar.current.date(byAdding: .month, value: months, to: month) ?? month
    }
}

private struct BudgetProgressRow: View {
    let progress: BudgetProgress
    /// Past months are history, not something to act on, so they don't get the alert color.
    let isCurrentMonth: Bool

    private var tint: Color {
        guard isCurrentMonth, progress.isOverBudget else { return .accentColor }
        return .red
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Label(progress.category?.title ?? "Overall", systemImage: progress.category?.symbol ?? "target")
                    .font(.subheadline)
                Spacer()
                Text("\(Money.format(minor: progress.spentMinor)) / \(Money.format(minor: progress.budgetMinor))")
                    .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
            }
            ProgressView(value: min(progress.fraction, 1))
                .tint(tint)
            if isCurrentMonth, progress.isOverBudget {
                Text("Over budget").font(.caption2).foregroundStyle(.red)
            }
        }
    }
}
