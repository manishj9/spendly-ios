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
                    EmptyStateCard(symbol: "repeat", title: "No recurring expenses",
                                   description: "Tap + to add one, like rent or a subscription.",
                                   actionTitle: "Add recurring expense") { showingNew = true }
                        .listRowInsets(EdgeInsets(top: 16, leading: Metrics.pageMargin, bottom: 4, trailing: Metrics.pageMargin))
                        .listRowSeparator(.hidden)
                        .listRowBackground(Color.clear)
                } else {
                    ForEach(rules) { rule in
                        Button { editing = rule } label: { RecurringExpenseRow(rule: rule) }
                            .buttonStyle(PressableStyle())
                            .listRowInsets(EdgeInsets(top: 4, leading: Metrics.pageMargin, bottom: 4, trailing: Metrics.pageMargin))
                            .listRowSeparator(.hidden)
                            .listRowBackground(Color.clear)
                            .swipeActions {
                                Button("Delete", role: .destructive) { delete(rule) }
                                Button(rule.isActive ? "Pause" : "Resume") { toggleActive(rule) }
                                    .tint(.orange)
                            }
                    }
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .background(Color.appBackground)
            .safeAreaInset(edge: .top, spacing: 0) {
                if let errorMessage {
                    ErrorBanner(errorMessage) { self.errorMessage = nil }
                        .padding(.horizontal, Metrics.pageMargin)
                        .padding(.top, 8)
                        .background(Color.appBackground)
                }
            }
            .animation(.easeOut(duration: 0.15), value: errorMessage)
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
        }
    }

    private func toggleActive(_ rule: RecurringExpense) {
        do {
            try RecurringExpenseRepository(context: context).setActive(rule, isActive: !rule.isActive)
            rescheduleReminders()
        } catch { errorMessage = error.localizedDescription }
    }

    private func delete(_ rule: RecurringExpense) {
        do {
            try RecurringExpenseRepository(context: context).delete(rule)
            rescheduleReminders()
        } catch { errorMessage = error.localizedDescription }
    }

    /// Re-fetches from `context` rather than using the `@Query`-backed `rules` property, which
    /// may not have refreshed yet in the same run loop turn as the save that just happened.
    private func rescheduleReminders() {
        let current = (try? RecurringExpenseRepository(context: context).all()) ?? []
        Task { await NotificationService.shared.rescheduleRecurringReminders(current) }
    }
}

private struct RecurringExpenseRow: View {
    let rule: RecurringExpense

    var body: some View {
        HStack(spacing: Metrics.rowSpacing) {
            CategoryIcon(category: rule.category)
                .opacity(rule.isActive ? 1 : 0.4)
            VStack(alignment: .leading, spacing: 2) {
                Text(rule.note.isEmpty ? rule.category.title : rule.note).font(Typography.body)
                Text("Day \(rule.dayOfMonth) of every month").font(Typography.caption).foregroundStyle(.secondary)
            }
            Spacer()
            if !rule.isActive {
                Text("Paused").font(Typography.caption).foregroundStyle(.secondary)
                    .padding(.horizontal, 8).padding(.vertical, 3)
                    .background(.secondary.opacity(0.15), in: Capsule())
            }
            Text(Money.format(minor: rule.amountMinor, currencyCode: rule.currencyCode))
                .font(Typography.bodySemibold.monospacedDigit())
                .foregroundStyle(rule.isActive ? .primary : .secondary)
        }
        .cardStyle()
        .contentShape(Rectangle())
    }
}
