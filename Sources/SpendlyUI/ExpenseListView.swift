import SwiftUI
import SwiftData
import SpendlyCore

public struct ExpenseListView: View {
    @Environment(\.modelContext) private var context
    @Environment(SyncCoordinator.self) private var sync
    // Filtered in Swift, not in the query predicate: see ExpenseRepository.activeExpenses().
    @Query(sort: \Expense.date, order: .reverse) private var allExpenses: [Expense]
    private var expenses: [Expense] { allExpenses.filter { !$0.isDeleted } }

    @State private var viewing: Expense?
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

    private var filteredTotalMinor: Int { filteredExpenses.reduce(0) { $0 + $1.amountMinor } }

    /// Newest day first; each day's own expenses keep the query's newest-first order.
    private var groupedByDay: [(day: Date, expenses: [Expense])] {
        let calendar = Calendar.current
        let groups = Dictionary(grouping: filteredExpenses) { calendar.startOfDay(for: $0.date) }
        return groups.keys.sorted(by: >).map { ($0, groups[$0] ?? []) }
    }

    public var body: some View {
        NavigationStack {
            List {
                // Day labels are plain rows, not `Section` headers: a `Section` carries its own
                // fixed structural spacing above it that `listRowInsets` can't override, which is
                // what made the gap above "Wednesday, 16 December" so much larger than intended.
                ForEach(groupedByDay, id: \.day) { group in
                    Text(dayLabel(group.day))
                        .font(Typography.subheadlineSemibold)
                        .foregroundStyle(.secondary)
                        .listRowInsets(EdgeInsets(top: 12, leading: Metrics.pageMargin, bottom: 4, trailing: Metrics.pageMargin))
                        .listRowSeparator(.hidden)
                        .listRowBackground(Color.clear)
                    ForEach(group.expenses) { expense in
                        Button { viewing = expense } label: { ExpenseRow(expense: expense) }
                            .buttonStyle(PressableStyle())
                            .listRowInsets(EdgeInsets(top: 4, leading: Metrics.pageMargin, bottom: 4, trailing: Metrics.pageMargin))
                            .listRowSeparator(.hidden)
                            .listRowBackground(Color.clear)
                            .swipeActions(edge: .trailing) {
                                Button("Delete", role: .destructive) { delete(expense) }
                            }
                    }
                }
                // Literal row content, not a `.safeAreaInset`: `TabView` doesn't forward an
                // ancestor inset down into this `NavigationStack`'s own List, so the only
                // reliable way to keep the last real row clear of the floating tab bar is to
                // reserve the space inside the List's own content. See `AnimatedTabBar`.
                Color.clear
                    .frame(height: Metrics.floatingTabBarClearance)
                    .listRowInsets(EdgeInsets())
                    .listRowSeparator(.hidden)
                    .listRowBackground(Color.clear)
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .background(Color.appBackground)
            .overlay {
                if expenses.isEmpty {
                    EmptyStateCard(symbol: "creditcard", title: "No expenses yet",
                                   description: "Tap + to add your first expense. It works offline.")
                        .padding(.horizontal, Metrics.pageMargin)
                } else if filteredExpenses.isEmpty {
                    EmptyStateCard(symbol: "magnifyingglass", title: "No Results",
                                   description: "Check the spelling or try a new search.",
                                   actionTitle: selectedCategory != nil || !searchText.isEmpty ? "Clear filter" : nil) {
                        withAnimation(.easeOut(duration: 0.15)) {
                            searchText = ""
                            selectedCategory = nil
                        }
                    }
                    .padding(.horizontal, Metrics.pageMargin)
                }
            }
            #if os(iOS)
            .searchable(text: $searchText, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search expenses")
            #else
            .searchable(text: $searchText, prompt: "Search expenses")
            #endif
            .safeAreaInset(edge: .top, spacing: 0) {
                VStack(spacing: 0) {
                    SyncBannerView()
                    if let errorMessage {
                        ErrorBanner(errorMessage) { self.errorMessage = nil }
                            .padding(.horizontal, Metrics.pageMargin)
                            .padding(.top, 8)
                    }
                    if !expenses.isEmpty { categoryFilterBar }
                    // Pinned to the top chrome, not scrolled with the list, so the running total
                    // stays in view (and up to date against the active filter) while scrolling.
                    if !filteredExpenses.isEmpty {
                        HStack {
                            Text("\(filteredExpenses.count) expense\(filteredExpenses.count == 1 ? "" : "s")")
                                .font(Typography.subheadline)
                                .foregroundStyle(.secondary)
                            Spacer()
                            Text(Money.format(minor: filteredTotalMinor))
                                .font(Typography.bodySemibold.monospacedDigit())
                                .foregroundStyle(.primary)
                        }
                        .padding(.horizontal, Metrics.pageMargin)
                        .padding(.top, 8)
                        .padding(.bottom, 8)
                    }
                }
                .background(Color.appBackground)
                .animation(.easeOut(duration: 0.15), value: errorMessage)
            }
            .navigationTitle("Expenses")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button { showingRecurring = true } label: { Label("Recurring", systemImage: "repeat") }
                }
                ToolbarItem(placement: .primaryAction) {
                    Button { showingNew = true } label: { Label("Add expense", systemImage: "plus") }
                }
            }
            .sheet(isPresented: $showingRecurring) { RecurringExpenseListView() }
            // A full-screen cover, not a sheet: ExpenseDetailView and ExpenseEditView each draw
            // their own bottom panel that reaches the screen edges, which a system sheet's
            // floating "form" card can't do.
            #if os(iOS)
            .fullScreenCover(isPresented: $showingNew) { ExpenseEditView(expense: nil) }
            .fullScreenCover(item: $viewing) { ExpenseDetailView(expense: $0) }
            #else
            .sheet(isPresented: $showingNew) { ExpenseEditView(expense: nil) }
            .sheet(item: $viewing) { ExpenseDetailView(expense: $0) }
            #endif
            .refreshable { await sync.syncNow() }
            #if os(iOS)
            .toolbar(.hidden, for: .tabBar)
            #endif
        }
    }

    private func dayLabel(_ day: Date) -> String {
        let calendar = Calendar.current
        if calendar.isDateInToday(day) { return "Today" }
        if calendar.isDateInYesterday(day) { return "Yesterday" }
        return day.formatted(.dateTime.weekday(.wide).day().month(.wide))
    }

    private var categoryFilterBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                FilterChip(title: "All", symbol: nil, color: .brand, isSelected: selectedCategory == nil) {
                    selectedCategory = nil
                }
                ForEach(ExpenseCategory.allCases) { category in
                    FilterChip(title: category.title, symbol: category.symbol, color: category.color,
                               isSelected: selectedCategory == category) {
                        selectedCategory = selectedCategory == category ? nil : category
                    }
                }
            }
            .padding(.horizontal, Metrics.pageMargin)
            .padding(.vertical, 8)
        }
    }

    private func delete(_ expense: Expense) {
        let repo = ExpenseRepository(context: context)
        do {
            try repo.delete(expense)
            sync.refreshPending()
            Task { await sync.syncNow() }
        } catch { errorMessage = error.localizedDescription }
    }
}

private struct FilterChip: View {
    let title: String
    let symbol: String?
    let color: Color
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label {
                Text(title)
            } icon: {
                if let symbol { Image(systemName: symbol) }
            }
            .font(Typography.footnoteMedium)
            .padding(.horizontal, 12).padding(.vertical, 6)
            .foregroundStyle(isSelected ? Color.white : Color.primary)
            .background(isSelected ? color : Color.cardSurface, in: Capsule())
            .overlay {
                if !isSelected { Capsule().strokeBorder(Color.hairline, lineWidth: 1) }
            }
        }
        .buttonStyle(PressableStyle())
        .sensoryFeedback(.selection, trigger: isSelected)
    }
}

private struct ExpenseRow: View {
    let expense: Expense

    var body: some View {
        HStack(spacing: Metrics.rowSpacing) {
            CategoryIcon(category: expense.category)
            VStack(alignment: .leading, spacing: 2) {
                Text(expense.note.isEmpty ? expense.category.title : expense.note).font(Typography.body)
                Text(expense.date.formatted(date: .abbreviated, time: .omitted))
                    .font(Typography.caption).foregroundStyle(.secondary)
            }
            Spacer()
            if expense.syncState == .pending {
                Image(systemName: "clock").font(Typography.caption).foregroundStyle(.secondary)
                    .accessibilityLabel("Waiting to sync")
            }
            Text(Money.format(minor: expense.amountMinor, currencyCode: expense.currencyCode))
                .font(Typography.bodySemibold.monospacedDigit())
            Image(systemName: "chevron.right")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.tertiary)
        }
        .cardStyle()
        .contentShape(Rectangle())
    }
}
