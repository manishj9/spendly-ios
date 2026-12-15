import SwiftUI
import SwiftData
import SpendlyCore

/// Drawn as our own bottom-anchored panel inside a `.fullScreenCover`, not a system `.sheet` — see
/// the matching note on `ExpenseDetailView` for why.
struct ExpenseEditView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(SyncCoordinator.self) private var sync

    let expense: Expense?
    @State private var amountText: String
    @State private var category: ExpenseCategory
    @State private var note: String
    @State private var date: Date
    @State private var currencyCode: String
    @State private var errorMessage: String?
    @FocusState private var amountFocused: Bool

    init(expense: Expense?) {
        self.expense = expense
        _amountText = State(initialValue: expense.map { String(format: "%.2f", Double($0.amountMinor) / 100) } ?? "")
        _category = State(initialValue: expense?.category ?? .food)
        _note = State(initialValue: expense?.note ?? "")
        _date = State(initialValue: expense?.date ?? Date())
        _currencyCode = State(initialValue: expense?.currencyCode ?? Money.homeCurrency)
    }

    private var parsedAmount: Int? { Money.minorUnits(from: amountText) }

    var body: some View {
        ZStack(alignment: .bottom) {
            Color.black.opacity(0.35)
                .ignoresSafeArea()
                .onTapGesture { dismiss() }

            panel
                .ignoresSafeArea(edges: .bottom)
        }
        .presentationBackground(.clear)
        .onAppear { amountFocused = expense == nil }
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
                Text(expense == nil ? "New expense" : "Edit expense")
                    .font(Typography.headline)
            }
            .padding(.horizontal, Metrics.pageMargin)
            .padding(.top, 12)
            .padding(.bottom, 4)

            ScrollView {
                VStack(spacing: Metrics.sectionSpacing) {
                    amountEntry
                    categoryPicker
                    detailsCard
                    if let errorMessage {
                        ErrorBanner(errorMessage)
                    }
                    Button("Save", action: save)
                        .buttonStyle(PrimaryButtonStyle())
                        .disabled(parsedAmount == nil)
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

    private var amountEntry: some View {
        VStack(spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(currencySymbol).font(Typography.currencyPrefix).foregroundStyle(.secondary)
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
            if currencyCode != Money.homeCurrency {
                Text("Monthly totals and budgets only track \(Money.homeCurrency) spending.")
                    .font(Typography.caption2).foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 32)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 24)
    }

    private var currencySymbol: String { currencyCode == Money.homeCurrency ? "₹" : currencyCode }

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
            DatePicker("Date", selection: $date, displayedComponents: .date)
            Divider().padding(.vertical, 10)
            TextField("Note (optional)", text: $note)
        }
        .cardStyle()
    }

    private func save() {
        guard let amount = parsedAmount else { return }
        let repo = ExpenseRepository(context: context)
        let wasOver = budgetStatus(for: category, month: date)?.level == .over
        do {
            if let expense {
                try repo.update(expense, amountMinor: amount, category: category, note: note,
                                date: date, currencyCode: currencyCode)
            } else {
                try repo.add(amountMinor: amount, category: category, note: note, date: date,
                             currencyCode: currencyCode)
            }
            sync.refreshPending()
            Task { await sync.syncNow() }
            if let status = budgetStatus(for: category, month: date) {
                NotificationService.shared.notifyIfNewlyOverBudget(status, wasOver: wasOver)
            }
            dismiss()
        } catch { errorMessage = error.localizedDescription }
    }

    /// `nil` when the category has no budget set. Re-fetched fresh before and after the save so
    /// `save()` can tell whether this save is what just pushed the category over.
    private func budgetStatus(for category: ExpenseCategory, month: Date) -> BudgetStatus? {
        guard let limitMinor = try? context.fetch(FetchDescriptor<Budget>(
            predicate: #Predicate { $0.categoryRaw == category.rawValue })).first?.limitMinor,
            limitMinor > 0
        else { return nil }
        let expenses = (try? context.fetch(FetchDescriptor<Expense>())) ?? []
        let spent = MonthlySummary(expenses: expenses, month: month)
            .byCategory.first { $0.category == category }?.totalMinor ?? 0
        return BudgetStatus(category: category, limitMinor: limitMinor, spentMinor: spent)
    }
}
