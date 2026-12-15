import SwiftUI
import SwiftData
import Charts
import SpendlyCore

public struct DashboardView: View {
    // Filtered in Swift, not in the query predicate: see ExpenseRepository.activeExpenses().
    @Query private var allExpenses: [Expense]
    private var expenses: [Expense] { allExpenses.filter { !$0.isDeleted } }
    @Query private var budgets: [Budget]
    @State private var month = Date()
    @State private var editingBudget = false

    public init() {}

    private var summary: MonthlySummary { MonthlySummary(expenses: expenses, month: month) }
    private var isCurrentMonth: Bool { Calendar.current.isDate(month, equalTo: Date(), toGranularity: .month) }
    private var trend: [MonthlyTrend] { MonthlySummary.trend(expenses: expenses, endingAt: month, months: 6) }

    public var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: Metrics.sectionSpacing) {
                    heroCard
                    if !budgetStatuses.isEmpty { budgetSection }
                    if trend.contains(where: { $0.totalMinor > 0 }) { trendChart }
                    if summary.totalMinor == 0 {
                        EmptyStateCard(symbol: "chart.pie", title: "Nothing spent",
                                       description: "Add expenses to see your breakdown.")
                    } else {
                        categoryChart
                        dailyChart
                    }
                    // Not a `.safeAreaInset`: `TabView` doesn't forward an ancestor inset down
                    // into this `NavigationStack`'s own ScrollView, so the floating tab bar's
                    // clearance is reserved as literal trailing content instead. See `AnimatedTabBar`.
                    Color.clear.frame(height: Metrics.floatingTabBarClearance)
                }
                .padding(.horizontal, Metrics.pageMargin)
                .padding(.top, 16)
            }
            .background(Color.appBackground)
            .navigationTitle("Summary")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button { editingBudget = true } label: { Label("Budget", systemImage: "target") }
                        .tint(Color.brand)
                }
            }
            // A full-screen cover, not a sheet — BudgetEditView draws its own bottom panel; see
            // the matching note on ExpenseDetailView.
            #if os(iOS)
            .fullScreenCover(isPresented: $editingBudget) { BudgetEditView() }
            #else
            .sheet(isPresented: $editingBudget) { BudgetEditView() }
            #endif
            #if os(iOS)
            .toolbar(.hidden, for: .tabBar)
            #endif
        }
    }

    private var budgetStatuses: [BudgetStatus] {
        let limits = Dictionary(uniqueKeysWithValues: budgets.map { ($0.category, $0.limitMinor) })
        return BudgetStatus.evaluate(limits: limits, summary: summary)
    }

    private var heroCard: some View {
        VStack(spacing: 16) {
            HStack {
                Button { shift(-1) } label: { Image(systemName: "chevron.left") }
                    .buttonStyle(IconButtonStyle())
                    .accessibilityLabel("Previous month")
                Spacer()
                Text(month, format: .dateTime.month(.wide).year()).font(Typography.headline)
                Spacer()
                Button { shift(1) } label: { Image(systemName: "chevron.right") }
                    .buttonStyle(IconButtonStyle())
                    .accessibilityLabel("Next month")
            }
            VStack(spacing: 4) {
                Text("Spent this month").font(Typography.subheadline).foregroundStyle(.secondary)
                Text(Money.format(minor: summary.totalMinor))
                    .font(Typography.heroNumber.monospacedDigit())
                    .contentTransition(.numericText())
                    .animation(.easeOut(duration: 0.2), value: summary.totalMinor)
                if summary.otherCurrencyCount > 0 {
                    Text("+ \(summary.otherCurrencyCount) expense\(summary.otherCurrencyCount == 1 ? "" : "s") in other currencies, not included above")
                        .font(Typography.caption).foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
            }
        }
        .frame(maxWidth: .infinity)
        .cardStyle(padding: 20)
    }

    private var budgetSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Budget").font(Typography.headline)
            VStack(spacing: 14) {
                ForEach(budgetStatuses) { status in
                    BudgetStatusRow(status: status, isCurrentMonth: isCurrentMonth)
                }
            }
            .cardStyle()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var trendChart: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Last 6 months").font(Typography.headline)
            Chart(trend) { item in
                BarMark(x: .value("Month", item.month, unit: .month), y: .value("Spent", Double(item.totalMinor) / 100))
                    .cornerRadius(4)
                    .foregroundStyle(Calendar.current.isDate(item.month, equalTo: month, toGranularity: .month)
                                    ? Color.brand : Color.brand.opacity(0.3))
            }
            .frame(height: 160)
            .animation(.easeOut(duration: 0.35), value: trend)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardStyle()
    }

    private var categoryChart: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("By category").font(Typography.headline)
            Chart(summary.byCategory) { item in
                SectorMark(angle: .value("Spent", item.totalMinor), innerRadius: .ratio(0.62), angularInset: 2)
                    .cornerRadius(4)
                    .foregroundStyle(item.category.color)
            }
            .frame(height: 200)
            .chartBackground { _ in
                VStack(spacing: 2) {
                    Text("Total").font(Typography.caption).foregroundStyle(.secondary)
                    Text(Money.format(minor: summary.totalMinor))
                        .font(Typography.bodySemibold.monospacedDigit())
                }
            }
            .animation(.easeOut(duration: 0.35), value: summary.byCategory)
            categoryLegend
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardStyle()
    }

    private var categoryLegend: some View {
        VStack(spacing: 8) {
            Divider().padding(.top, 4)
            ForEach(summary.byCategory) { item in
                HStack(spacing: 8) {
                    Circle().fill(item.category.color).frame(width: 8, height: 8)
                    Text(item.category.title).font(Typography.footnote)
                    Spacer()
                    Text(Money.format(minor: item.totalMinor))
                        .font(Typography.footnoteMedium.monospacedDigit()).foregroundStyle(.secondary)
                }
            }
        }
    }

    private var dailyPeak: MonthlySummary.DayTotal? { summary.byDay.max { $0.totalMinor < $1.totalMinor } }

    private var dailyChart: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Daily spending").font(Typography.headline)
                Spacer()
                if let dailyPeak {
                    Text("\(dailyPeak.day.formatted(.dateTime.day().month(.abbreviated))) · \(Money.format(minor: dailyPeak.totalMinor)) peak")
                        .font(Typography.caption).foregroundStyle(Color.brand)
                }
            }
            Chart(summary.byDay) { item in
                BarMark(x: .value("Day", item.day, unit: .day), y: .value("Spent", Double(item.totalMinor) / 100))
                    .cornerRadius(3)
                    .foregroundStyle(Color.brand)
            }
            .frame(height: 180)
            .animation(.easeOut(duration: 0.35), value: summary.byDay)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardStyle()
    }

    private func shift(_ months: Int) {
        withAnimation(.easeOut(duration: 0.2)) {
            month = Calendar.current.date(byAdding: .month, value: months, to: month) ?? month
        }
    }
}

private struct BudgetStatusRow: View {
    let status: BudgetStatus
    /// Past months are history, not something to act on, so they don't get the alert color.
    let isCurrentMonth: Bool

    private var tint: Color {
        guard isCurrentMonth else { return .brand }
        switch status.level {
        case .ok: return .brand
        case .warning: return .orange
        case .over: return .dangerColor
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Label(status.category.title, systemImage: status.category.symbol)
                    .font(Typography.subheadline)
                Spacer()
                Text("\(Money.format(minor: status.spentMinor)) / \(Money.format(minor: status.limitMinor))")
                    .font(Typography.caption.monospacedDigit()).foregroundStyle(.secondary)
            }
            ProgressView(value: status.fraction)
                .tint(tint)
                .animation(.easeOut(duration: 0.3), value: status.fraction)
            if isCurrentMonth, status.level != .ok {
                Text(status.level == .over ? "Over budget" : "Approaching limit")
                    .font(Typography.caption2).foregroundStyle(tint)
            }
        }
    }
}
