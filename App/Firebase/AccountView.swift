import SwiftUI
import SwiftData
import AuthenticationServices
import SpendlyCore
import SpendlyUI

/// Account tab: sign out, and permanently delete the account. Lives in the app target rather
/// than SpendlyUI because it talks to Firebase directly.
struct AccountView: View {
    let userID: String
    @Environment(AuthService.self) private var auth
    @Environment(\.modelContext) private var context
    @State private var isDeleting = false
    @State private var errorMessage: String?
    @State private var pendingDeleteAuthorization: ASAuthorization?
    @State private var isConfirmingDelete = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: Metrics.sectionSpacing) {
                    profileCard
                    preferencesCard

                    Button("Sign out", role: .destructive, action: signOut)
                        .buttonStyle(SecondaryButtonStyle())

                    VStack(alignment: .leading, spacing: 12) {
                        Text("Delete account").font(Typography.headline)
                        Text("Confirming with Apple permanently deletes your account and every expense you've recorded. This can't be undone.")
                            .font(Typography.footnote).foregroundStyle(.secondary)
                        SignInWithAppleButton(.continue, onRequest: { request in
                            request.requestedScopes = []
                            request.nonce = auth.makeAppleRequestNonce()
                        }, onCompletion: handleReauthorization)
                        .frame(height: 44)
                        .clipShape(RoundedRectangle(cornerRadius: Metrics.chipCorner, style: .continuous))
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .cardStyle()

                    if let errorMessage {
                        ErrorBanner(errorMessage)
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
            .navigationTitle("Account")
            .navigationBarTitleDisplayMode(.inline)
            .disabled(isDeleting)
            .overlay { if isDeleting { ProgressView() } }
            .alert("Delete your account?", isPresented: $isConfirmingDelete) {
                Button("Delete Account", role: .destructive) {
                    if let pendingDeleteAuthorization { deleteAccount(reauthorizing: pendingDeleteAuthorization) }
                }
                Button("Cancel", role: .cancel) { pendingDeleteAuthorization = nil }
            } message: {
                Text("This permanently deletes your account and every expense you've recorded. This can't be undone.")
            }
            #if os(iOS)
            .toolbar(.hidden, for: .tabBar)
            #endif
        }
    }

    private var profileCard: some View {
        HStack(spacing: Metrics.rowSpacing) {
            Image(systemName: "person.fill")
                .font(.system(size: 20, weight: .medium))
                .foregroundStyle(.white)
                .frame(width: 48, height: 48)
                .background(Color.brand, in: Circle())
            VStack(alignment: .leading, spacing: 2) {
                Text("Signed in").font(Typography.bodyMedium)
                Text("Expenses sync automatically across your devices")
                    .font(Typography.footnote).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .cardStyle()
    }

    private var preferencesCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Preferences").font(Typography.footnoteMedium).foregroundStyle(.secondary)
                .padding(.horizontal, 4)
            HStack(spacing: Metrics.rowSpacing) {
                Image(systemName: "indianrupeesign.circle.fill")
                    .font(.system(size: 20))
                    .foregroundStyle(Color.brand)
                    .frame(width: 32, height: 32)
                    .background(Color.brand.opacity(0.12), in: Circle())
                Text("Currency").font(Typography.body)
                Spacer()
                Text(Money.homeCurrency).font(Typography.bodyMedium).foregroundStyle(.secondary)
            }
            .cardStyle()
        }
    }

    private func signOut() {
        do { try auth.signOut() } catch { errorMessage = error.localizedDescription }
    }

    private func handleReauthorization(_ result: Result<ASAuthorization, Error>) {
        switch result {
        case .failure(let error):
            errorMessage = error.localizedDescription
        case .success(let authorization):
            isDeleting = true
            errorMessage = nil
            Task {
                do {
                    try await auth.reauthenticateWithApple(authorization)
                    isDeleting = false
                    pendingDeleteAuthorization = authorization
                    isConfirmingDelete = true
                } catch {
                    errorMessage = error.localizedDescription
                    isDeleting = false
                }
            }
        }
    }

    /// Order matters: reauthenticate (already done before the confirmation alert above), wipe the
    /// cloud copy, revoke the Apple token, delete the Firebase user, then clear the local cache
    /// last so a failure midway never strands a signed-out device holding data for an account that
    /// still exists.
    private func deleteAccount(reauthorizing authorization: ASAuthorization) {
        isDeleting = true
        errorMessage = nil
        Task {
            do {
                try await FirestoreRemoteStore(userID: userID).deleteAllRemoteExpenses()
                try await auth.revokeAppleToken(from: authorization)
                try await auth.deleteCurrentUser()
                try context.delete(model: Expense.self)
                try context.delete(model: Budget.self)
                try context.delete(model: RecurringExpense.self)
                try context.save()
            } catch {
                errorMessage = error.localizedDescription
                isDeleting = false
            }
            pendingDeleteAuthorization = nil
        }
    }
}
