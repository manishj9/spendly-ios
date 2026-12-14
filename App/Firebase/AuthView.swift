import SwiftUI
import AuthenticationServices
import FirebaseAuth
import SpendlyUI

struct AuthView: View {
    @Environment(AuthService.self) private var auth
    @State private var email = ""
    @State private var password = ""
    @State private var isSignUp = false
    @State private var isPasswordVisible = false
    @State private var isWorking = false
    @State private var errorMessage: String?
    @State private var isShowingForgotPassword = false

    private var canSubmit: Bool { email.contains("@") && password.count >= 6 && !isWorking }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: Metrics.sectionSpacing) {
                    header
                    SignInWithAppleButton(.signIn, onRequest: { request in
                        request.requestedScopes = []
                        request.nonce = auth.makeAppleRequestNonce()
                    }, onCompletion: handleAppleCompletion)
                    .signInWithAppleButtonStyle(.black)
                    .frame(height: 44)
                    .clipShape(RoundedRectangle(cornerRadius: Metrics.chipCorner, style: .continuous))
                    .disabled(isWorking)

                    orDivider

                    credentialsCard

                    if !isSignUp {
                        Button("Forgot password?") { isShowingForgotPassword = true }
                            .buttonStyle(PressableStyle())
                            .font(Typography.footnoteMedium)
                            .foregroundStyle(Color.brand)
                            .frame(maxWidth: .infinity, alignment: .trailing)
                    } else {
                        Label("Use at least 6 characters", systemImage: "circle.fill")
                            .font(Typography.footnote)
                            .foregroundStyle(.secondary)
                            .imageScale(.small)
                    }

                    if let errorMessage {
                        Text(errorMessage).font(Typography.footnote).foregroundStyle(Color.dangerColor)
                    }

                    VStack(spacing: 12) {
                        Button(isSignUp ? "Create account" : "Sign in", action: submit)
                            .buttonStyle(PrimaryButtonStyle())
                            .disabled(!canSubmit)
                        HStack(spacing: 4) {
                            Text(isSignUp ? "Registered?" : "New to Spendly?").foregroundStyle(.secondary)
                            Button(isSignUp ? "I already have an account" : "Create a new account") {
                                withAnimation(.easeOut(duration: 0.2)) { isSignUp.toggle() }
                            }
                            .foregroundStyle(Color.brand)
                        }
                        .buttonStyle(PressableStyle())
                        .font(Typography.footnoteMedium)
                    }
                }
                .padding(.horizontal, Metrics.pageMargin)
                .padding(.vertical, 16)
            }
            .background(Color.appBackground)
        }
        .sheet(isPresented: $isShowingForgotPassword) {
            ForgotPasswordView(email: email)
        }
    }

    private var header: some View {
        VStack(spacing: 8) {
            Image(systemName: "creditcard.fill")
                .font(.system(size: 28, weight: .medium))
                .foregroundStyle(.white)
                .frame(width: 64, height: 64)
                .background(Color.brand, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            Text("Spendly").font(Typography.largeTitle)
            Text(isSignUp ? "Create your account to sync expenses across devices."
                          : "Track daily expenses and stay on budget, effortlessly.")
                .font(Typography.subheadline).foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(.top, 24)
    }

    private var orDivider: some View {
        HStack(spacing: 12) {
            Rectangle().fill(Color.hairline).frame(height: 1)
            Text(isSignUp ? "or create with email" : "or with email")
                .font(Typography.footnote).foregroundStyle(.secondary)
                .fixedSize()
            Rectangle().fill(Color.hairline).frame(height: 1)
        }
    }

    private var credentialsCard: some View {
        VStack(spacing: 0) {
            TextField("Email", text: $email)
                .font(Typography.body)
                .textContentType(.emailAddress)
                .keyboardType(.emailAddress)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            Divider().padding(.vertical, 10)
            HStack(spacing: 8) {
                Group {
                    if isPasswordVisible {
                        TextField("Password (6+ characters)", text: $password)
                            .textContentType(isSignUp ? .newPassword : .password)
                    } else {
                        SecureField("Password (6+ characters)", text: $password)
                            .textContentType(isSignUp ? .newPassword : .password)
                    }
                }
                .font(Typography.body)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                if !password.isEmpty {
                    Button { isPasswordVisible.toggle() } label: {
                        Image(systemName: isPasswordVisible ? "eye.slash" : "eye")
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .cardStyle()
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

/// Sends a Firebase password-reset email. Firebase's API doesn't reveal whether the address
/// has an account, so a plausible-looking email always shows the same "check your inbox"
/// confirmation rather than leaking which emails are registered.
private struct ForgotPasswordView: View {
    @Environment(AuthService.self) private var auth
    @Environment(\.dismiss) private var dismiss
    @State var email: String
    @State private var isWorking = false
    @State private var errorMessage: String?
    @State private var didSend = false

    private var canSubmit: Bool { email.contains("@") && email.contains(".") && !isWorking }

    var body: some View {
        NavigationStack {
            VStack(spacing: Metrics.sectionSpacing) {
                VStack(spacing: 8) {
                    Image(systemName: "envelope.badge")
                        .font(.system(size: 28, weight: .medium))
                        .foregroundStyle(.white)
                        .frame(width: 64, height: 64)
                        .background(Color.brand, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    Text("Reset your password").font(Typography.headline)
                    Text("Enter your account's email and we'll send you a link to reset your password.")
                        .font(Typography.footnote)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .padding(.top, 24)

                if didSend {
                    VStack(spacing: 8) {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 28))
                            .foregroundStyle(Color.success)
                        Text("If an account exists for \(email), a reset link is on its way.")
                            .font(Typography.subheadline)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                    }
                    .cardStyle()
                } else {
                    TextField("Email", text: $email)
                        .font(Typography.body)
                        .textContentType(.emailAddress)
                        .keyboardType(.emailAddress)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .cardStyle()

                    if let errorMessage {
                        Text(errorMessage).font(Typography.footnote).foregroundStyle(Color.dangerColor)
                    }

                    Button("Send reset link", action: submit)
                        .buttonStyle(PrimaryButtonStyle())
                        .disabled(!canSubmit)
                }

                Spacer()
            }
            .padding(.horizontal, Metrics.pageMargin)
            .padding(.vertical, 16)
            .background(Color.appBackground)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(didSend ? "Done" : "Cancel") { dismiss() }
                }
            }
        }
    }

    private func submit() {
        isWorking = true
        errorMessage = nil
        Task {
            do {
                try await auth.sendPasswordReset(email: email)
                didSend = true
            } catch {
                // Firebase returns "no user" for unregistered emails; folding that into the
                // same success state avoids confirming which addresses have accounts.
                let nsError = error as NSError
                if nsError.domain == AuthErrorDomain, nsError.code == AuthErrorCode.userNotFound.rawValue {
                    didSend = true
                } else {
                    errorMessage = error.localizedDescription
                }
            }
            isWorking = false
        }
    }
}
