import SwiftUI

/// The three root tabs, in display order. `RootView` switches `TabView` content on this value;
/// `AnimatedTabBar` drives it from taps.
enum AppTab: CaseIterable, Identifiable, Hashable {
    case expenses, summary, account
    var id: Self { self }

    var title: String {
        switch self {
        case .expenses: "Expenses"
        case .summary: "Summary"
        case .account: "Account"
        }
    }

    var symbol: String {
        switch self {
        case .expenses: "list.bullet"
        case .summary: "chart.pie"
        case .account: "person.circle"
        }
    }
}

/// A floating replacement for the system tab bar: the selected tab is a filled pill that glides
/// between positions via `matchedGeometryEffect` instead of a plain highlight swap, expanding to
/// show its label while every other tab stays an icon-only circle — the same "morphing pill"
/// motion as the reference capture. `RootView` hides the system bar and places this in its stead
/// via `.safeAreaInset`, so every tab's own scroll content already reserves the right amount of
/// space for it — no manual bottom padding per screen.
struct AnimatedTabBar: View {
    @Binding var selection: AppTab
    @Namespace private var pill

    var body: some View {
        HStack(spacing: 4) {
            ForEach(AppTab.allCases) { tab in
                button(for: tab)
            }
        }
        .padding(6)
        .background(Color.cardSurface, in: Capsule())
        .overlay { Capsule().strokeBorder(Color.hairline, lineWidth: 1) }
        // On the static outer shell, not the pill that moves every frame during the animation —
        // a shadow that has to be recomputed on an animating layer is what makes this kind of
        // bar feel laggy; here it costs nothing beyond the one idle composite.
        .shadow(color: .black.opacity(0.1), radius: 14, y: 6)
    }

    private func button(for tab: AppTab) -> some View {
        let isSelected = tab == selection
        return Button {
            select(tab)
        } label: {
            HStack(spacing: 6) {
                Image(systemName: tab.symbol)
                    .font(.system(size: 17, weight: .semibold))
                if isSelected {
                    Text(tab.title)
                        .font(Typography.footnoteSemibold)
                        .fixedSize()
                        .transition(.opacity.combined(with: .scale(scale: 0.85, anchor: .leading)))
                }
            }
            .foregroundStyle(isSelected ? Color.white : Color.secondary)
            .padding(.vertical, 11)
            .padding(.leading, isSelected ? 16 : 12)
            .padding(.trailing, isSelected ? 18 : 12)
            .background {
                if isSelected {
                    Capsule().fill(Color.brand).matchedGeometryEffect(id: "pill", in: pill)
                }
            }
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(tab.title)
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
    }

    private func select(_ tab: AppTab) {
        guard tab != selection else { return }
        // Quick and slightly springy, with almost no overshoot — matches the reference's fast,
        // controlled glide rather than a bouncy one. `response` sets the pace; the high damping
        // keeps it from visibly overshooting the target width/position.
        withAnimation(.spring(response: 0.3, dampingFraction: 0.82)) {
            selection = tab
        }
    }
}
