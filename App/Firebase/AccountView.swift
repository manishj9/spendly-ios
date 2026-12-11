import SwiftUI
import SwiftData
import AuthenticationServices
import SpendlyCore

/// Account tab: sign out, and permanently delete the account. Lives in the app target rather
/// than SpendlyUI because it talks to Firebase directly.
struct AccountView: View {
    let userID: String
    @Environment(AuthService.self) private var auth
    @Environment(\.modelContext) private var context
    @State private var isDeleting = false
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Button("Sign out", action: signOut)
                }
                Section {
                    SignInWithAppleButton(.continue, onRequest: { request in
                        request.requestedScopes = []
                        request.nonce = auth.makeAppleRequestNonce()
                    }, onCompletion: handleReauthorization)
                    .frame(height: 44)
                    .listRowInsets(EdgeInsets())
                } header: {
                    Text("Delete account")
                } footer: {
                    Text("Confirming with Apple permanently deletes your account and every expense you've recorded. This can't be undone.")
                }
                if let errorMessage { Text(errorMessage).foregroundStyle(.red).font(.footnote) }
            }
            .navigationTitle("Account")
            .disabled(isDeleting)
            .overlay { if isDeleting { ProgressView() } }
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
            deleteAccount(reauthorizing: authorization)
        }
    }

    /// Order matters: reauthenticate, wipe the cloud copy, revoke the Apple token, delete the
    /// Firebase user, then clear the local cache last so a failure midway never strands a
    /// signed-out device holding data for an account that still exists.
    private func deleteAccount(reauthorizing authorization: ASAuthorization) {
        isDeleting = true
        errorMessage = nil
        Task {
            do {
                try await auth.reauthenticateWithApple(authorization)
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
        }
    }
}
