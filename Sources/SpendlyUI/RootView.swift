import SwiftUI

/// `AccountTab` is injected by the app target so this package never links Firebase directly.
public struct RootView<AccountTab: View>: View {
    private let accountTab: AccountTab

    public init(@ViewBuilder accountTab: () -> AccountTab) {
        self.accountTab = accountTab()
    }

    public var body: some View {
        TabView {
            ExpenseListView().tabItem { Label("Expenses", systemImage: "list.bullet") }
            DashboardView().tabItem { Label("Summary", systemImage: "chart.pie") }
            accountTab.tabItem { Label("Account", systemImage: "person.circle") }
        }
    }
}
