import SwiftUI

/// `AccountTab` is injected by the app target so this package never links Firebase directly.
public struct RootView<AccountTab: View>: View {
    private let accountTab: AccountTab
    @State private var selection: AppTab = .expenses

    public init(@ViewBuilder accountTab: () -> AccountTab) {
        self.accountTab = accountTab()
    }

    public var body: some View {
        TabView(selection: $selection) {
            ExpenseListView().tag(AppTab.expenses)
            DashboardView().tag(AppTab.summary)
            accountTab.tag(AppTab.account)
        }
        #if os(iOS)
        .toolbar(.hidden, for: .tabBar)
        #endif
        .safeAreaInset(edge: .bottom, spacing: 0) {
            AnimatedTabBar(selection: $selection)
                .padding(.horizontal, Metrics.pageMargin)
                .padding(.bottom, 8)
        }
    }
}
