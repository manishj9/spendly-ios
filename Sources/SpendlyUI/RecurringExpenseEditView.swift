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
    @State private var currencyCode: String
    @State private var errorMessage: String?
    @FocusState private var amountFocused: Bool

    init(rule: RecurringExpense?) {
        self.rule = rule
        _amountText = State(initialValue: rule.map { String(format: "%.2f", Double($0.amountMinor) / 100) } ?? "")
        _category = State(initialValue: rule?.category ?? .bills)
        _note = State(initialValue: rule?.note ?? "")
        _dayOfMonth = State(initialValue: rule?.dayOfMonth ?? 1)
        _currencyCode = State(initialValue: rule?.currencyCode ?? Money.homeCurrency)
    }

    private var parsedAmount: Int? { Money.minorUnits(from: amountText) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: Metrics.sectionSpacing) {
                    amountEntry
                    categoryPicker
                    detailsCard
                    footerNote
                    if let errorMessage {
                        ErrorBanner(errorMessage)
                    }
                    Button("Save", action: save)
                        .buttonStyle(PrimaryButtonStyle())
                        .disabled(parsedAmount == nil)
                }
                .padding(.horizontal, Metrics.pageMargin)
                .padding(.vertical, 16)
            }
            .background(Color.appBackground)
            .navigationTitle(rule == nil ? "New recurring expense" : "Edit recurring expense")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            }
            .onAppear { amountFocused = rule == nil }
        }
        // Fixed-height form, not a scrolling list — see the matching note in ExpenseEditView.
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    private var amountEntry: some View {
        VStack(spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(currencyCode == Money.homeCurrency ? "₹" : currencyCode)
                    .font(Typography.currencyPrefix).foregroundStyle(.secondary)
                TextField("0.00", text: $amountText)
                    #if os(iOS)
                    .keyboardType(.decimalPad)
                    #endif
                    .focused($amountFocused)
                    .font(Typography.display)
                    .multilineTextAlignment(.center)
                    .fixedSize()
            }
            if !amountText.isEmpty && parsedAmount == nil {
                Text("Enter a positive amount with up to 2 decimals.")
                    .font(Typography.footnote).foregroundStyle(Color.dangerColor)
            }
            Menu {
                Picker("Currency", selection: $currencyCode) {
                    ForEach(Money.supportedCurrencyCodes, id: \.self) { Text($0).tag($0) }
                }
            } label: {
                Label(currencyCode, systemImage: "chevron.up.chevron.down")
                    .font(Typography.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 24)
    }

    private var categoryPicker: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                ForEach(ExpenseCategory.allCases) { option in
                    Button {
                        category = option
                    } label: {
                        VStack(spacing: 6) {
                            CategoryIcon(category: option, size: 48)
                                .overlay {
                                    if category == option {
                                        Circle().stroke(option.color, lineWidth: 2.5)
                                    }
                                }
                            Text(option.title).font(Typography.caption2).foregroundStyle(.secondary)
                        }
                    }
                    .buttonStyle(PressableStyle())
                }
            }
            .padding(.horizontal, 4)
        }
        .sensoryFeedback(.selection, trigger: category)
    }

    private var detailsCard: some View {
        VStack(spacing: 0) {
            Picker("Day of month", selection: $dayOfMonth) {
                ForEach(1...31, id: \.self) { Text("\($0)").tag($0) }
            }
            Divider().padding(.vertical, 10)
            TextField("Note (optional)", text: $note)
        }
        .cardStyle()
    }

    private var footerNote: some View {
        Text("Added automatically on this day every month. A day past the end of a shorter month lands on its last day.")
            .font(Typography.caption).foregroundStyle(.secondary)
    }

    private func save() {
        guard let amount = parsedAmount else { return }
        let repo = RecurringExpenseRepository(context: context)
        do {
            if let rule {
                try repo.update(rule, amountMinor: amount, category: category, note: note,
                                dayOfMonth: dayOfMonth, currencyCode: currencyCode)
            } else {
                try repo.add(amountMinor: amount, category: category, note: note,
                             dayOfMonth: dayOfMonth, currencyCode: currencyCode)
            }
            // So this month's expense appears right away if the day has already passed, rather
            // than waiting for the next app launch.
            if try repo.generateDueExpenses() > 0 {
                sync.refreshPending()
                Task { await sync.syncNow() }
            }
            let rules = try repo.all()
            Task { await NotificationService.shared.rescheduleRecurringReminders(rules) }
            dismiss()
        } catch { errorMessage = error.localizedDescription }
    }
}
