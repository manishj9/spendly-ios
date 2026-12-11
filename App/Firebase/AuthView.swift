import SwiftUI
import AuthenticationServices

struct AuthView: View {
    @Environment(AuthService.self) private var auth
    @State private var email = ""
    @State private var password = ""
    @State private var isSignUp = false
    @State private var isWorking = false
    @State private var errorMessage: String?

    private var canSubmit: Bool { email.contains("@") && password.count >= 6 && !isWorking }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    SignInWithAppleButton(.signIn, onRequest: { request in
                        request.requestedScopes = []
                        request.nonce = auth.makeAppleRequestNonce()
                    }, onCompletion: handleAppleCompletion)
                    .signInWithAppleButtonStyle(.black)
                    .frame(height: 44)
                    .listRowInsets(EdgeInsets())
                    .disabled(isWorking)
                }
                Section {
                    TextField("Email", text: $email)
                        .textContentType(.emailAddress)
                        .keyboardType(.emailAddress)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    SecureField("Password (6+ characters)", text: $password)
                        .textContentType(isSignUp ? .newPassword : .password)
                }
                if let errorMessage { Text(errorMessage).foregroundStyle(.red).font(.footnote) }
                Section {
                    Button(isSignUp ? "Create account" : "Sign in", action: submit).disabled(!canSubmit)
                    Button(isSignUp ? "I already have an account" : "Create a new account") { isSignUp.toggle() }
                        .font(.footnote)
                }
            }
            .navigationTitle("Spendly")
        }
    }

    private func submit() {
        isWorking = true
        errorMessage = nil
        Task {
            do {
                if isSignUp { try await auth.signUp(email: email, password: password) }
                else { try await auth.signIn(email: email, password: password) }
            } catch { errorMessage = error.localizedDescription }
            isWorking = false
        }
    }

    private func handleAppleCompletion(_ result: Result<ASAuthorization, Error>) {
        switch result {
        case .failure(let error):
            errorMessage = error.localizedDescription
        case .success(let authorization):
            isWorking = true
            errorMessage = nil
            Task {
                do { try await auth.signInWithApple(authorization) }
                catch { errorMessage = error.localizedDescription }
                isWorking = false
            }
        }
    }
}
