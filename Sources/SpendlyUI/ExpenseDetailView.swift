import SwiftUI
import SwiftData
import SpendlyCore

/// Read-only view of a single expense, reached by tapping a row in `ExpenseListView`. The pencil
/// icon opens `ExpenseEditView` for editing; `Delete` acts immediately and dismisses.
///
/// Drawn as our own bottom-anchored panel inside a `.fullScreenCover`, not a system `.sheet`: on
/// iOS 26 a sheet with any detent other than `.large`/`.medium` renders as a floating, inset "form"
/// card with the system background showing around every edge, and no presentation modifier
/// (`.presentationSizing(.page)`, `.presentationCornerRadius(0)`) removes that margin. A full-screen
/// cover has no built-in chrome of its own, so the panel we draw reaches the true screen edges.
struct ExpenseDetailView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Environment(SyncCoordinator.self) private var sync

    let expense: Expense
    @State private var showingEdit = false
    @State private var errorMessage: String?

    var body: some View {
        ZStack(alignment: .bottom) {
            Color.black.opacity(0.35)
                .ignoresSafeArea()
                .onTapGesture { dismiss() }

            panel
                .ignoresSafeArea(edges: .bottom)
        }
        .presentationBackground(.clear)
        // A full-screen cover, not a sheet — ExpenseEditView draws its own bottom panel; see the
        // matching note on this type.
        #if os(iOS)
        .fullScreenCover(isPresented: $showingEdit) {
            ExpenseEditView(expense: expense)
        }
        #else
        .sheet(isPresented: $showingEdit) {
            ExpenseEditView(expense: expense)
        }
        #endif
    }

    private var panel: some View {
        VStack(spacing: 0) {
            Capsule()
                .fill(Color.secondary.opacity(0.35))
                .frame(width: 36, height: 5)
                .padding(.top, 8)

            HStack {
                Button("Done") { dismiss() }
                    .buttonStyle(PillButtonStyle())
                Spacer()
                Text("Expense details")
                    .font(Typography.headline)
                Spacer()
                Button("Delete", action: delete)
                    .buttonStyle(OutlinePillButtonStyle())
            }
            .padding(.horizontal, Metrics.pageMargin)
            .padding(.top, 12)
            .padding(.bottom, 4)

            detailContent

            // Breathing room above the home indicator, since the panel's own height is now
            // content-driven rather than a fixed detent height.
            Color.clear.frame(height: 40)
        }
        .frame(maxWidth: .infinity)
        .background(Color.appBackground)
        .clipShape(.rect(topLeadingRadius: 20, topTrailingRadius: 20))
    }

    private var detailContent: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 8) {
                Text(expense.category.title)
                    .font(Typography.footnoteMedium)
                    .foregroundStyle(expense.category.color)
                Text(expense.note.isEmpty ? expense.category.title : expense.note)
                    .font(Typography.headline)
                    .foregroundStyle(.primary)
                Text(Money.format(minor: expense.amountMinor, currencyCode: expense.currencyCode))
                    .font(Typography.budgetNumber)
                    .monospacedDigit()
                Text(expense.date.formatted(date: .abbreviated, time: .omitted))
                    .font(Typography.footnote)
                    .foregroundStyle(.secondary)
                if let errorMessage {
                    ErrorBanner(errorMessage)
                        .padding(.top, 8)
                }
            }
            .frame(maxWidth: .infinity, alignment: .topLeading)

            Button { showingEdit = true } label: { Image(systemName: "pencil") }
                .buttonStyle(IconButtonStyle())
                .accessibilityLabel("Edit expense")
        }
        .padding(.horizontal, Metrics.pageMargin)
        .padding(.top, 20)
        .padding(.bottom, 8)
    }

    private func delete() {
        let repo = ExpenseRepository(context: context)
        do {
            try repo.delete(expense)
            sync.refreshPending()
            Task { await sync.syncNow() }
            dismiss()
        } catch { errorMessage = error.localizedDescription }
    }
}


private struct OutlinePillButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Typography.footnoteMedium)
            .foregroundStyle(Color.brand)
            .padding(.horizontal, 16)
            .padding(.vertical, 6)
            .background(Color.cardSurface, in: Capsule())
            .overlay { Capsule().strokeBorder(Color.hairline, lineWidth: 1) }
            .opacity(configuration.isPressed ? 0.6 : 1)
    }
}
