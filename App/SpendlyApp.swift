import SwiftUI
import SwiftData
import FirebaseCore
import FirebaseFirestore
import SpendlyCore
import SpendlyUI

@main
struct SpendlyApp: App {
    @State private var auth = AuthService()
    // Firebase restores a cached session near-instantly, which would otherwise cut the splash's
    // entrance-then-zoom-out sequence off before it can finish playing. Matches SplashView's own
    // timing (zoom-out ends at ~1.4s) with a little headroom, without noticeably delaying launch.
    @State private var minimumSplashElapsed = false
    private let container: ModelContainer

    init() {
        Typography.configureGlobalAppearance()
        FirebaseApp.configure()
        // SwiftData is our offline cache. Firestore's own disk cache is off so a queued write
        // can't hang our sync engine while the device is offline.
        let settings = FirestoreSettings()
        settings.cacheSettings = MemoryCacheSettings()
        Firestore.firestore().settings = settings

        do { container = try SpendlyStore.makeContainer() }
        catch { fatalError("Could not create the local database: \(error)") }
    }

    var body: some Scene {
        WindowGroup {
            Group {
                if auth.isLoading || !minimumSplashElapsed {
                    SplashView().transition(.opacity)
                } else if let userID = auth.userID {
                    SignedInRoot(userID: userID).id(userID)
                } else {
                    AuthView()
                }
            }
            .animation(.easeInOut(duration: 0.18), value: auth.isLoading)
            .animation(.easeInOut(duration: 0.18), value: minimumSplashElapsed)
            .environment(auth)
            .tint(Color.brand)
            .task { auth.start() }
            .task {
                try? await Task.sleep(for: .milliseconds(1450))
                minimumSplashElapsed = true
            }
        }
        .modelContainer(container)
    }
}

/// Builds the sync stack for the signed-in user.
struct SignedInRoot: View {
    let userID: String
    @Environment(\.modelContext) private var context
    @State private var coordinator: SyncCoordinator?

    var body: some View {
        Group {
            if let coordinator {
                RootView { AccountView(userID: userID) }.environment(coordinator)
            } else {
                ProgressView()
            }
        }
        .task {
            guard coordinator == nil else { return }
            wipeLocalDataIfDifferentUser()
            _ = try? RecurringExpenseRepository(context: context).generateDueExpenses()
            let engine = SyncEngine(context: context,
                                    remote: FirestoreRemoteStore(userID: userID),
                                    checkpoints: UserDefaultsCheckpointStore(userID: userID))
            let new = SyncCoordinator(engine: engine, repository: ExpenseRepository(context: context))
            coordinator = new
            new.start()
            if await NotificationService.shared.requestAuthorization() {
                let rules = (try? RecurringExpenseRepository(context: context).all()) ?? []
                await NotificationService.shared.rescheduleRecurringReminders(rules)
            }
        }
    }

    /// A different account on the same device must never see (or upload) the previous user's rows.
    private func wipeLocalDataIfDifferentUser() {
        let key = "spendly.activeUserID"
        let previous = UserDefaults.standard.string(forKey: key)
        if let previous, previous != userID {
            try? context.delete(model: Expense.self)
            try? context.delete(model: Budget.self)
            try? context.delete(model: RecurringExpense.self)
            try? context.save()
        }
        UserDefaults.standard.set(userID, forKey: key)
    }
}
