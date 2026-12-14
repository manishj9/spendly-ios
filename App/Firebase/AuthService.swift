import Foundation
import Observation
import FirebaseAuth
import AuthenticationServices
import CryptoKit

enum AuthServiceError: Error {
    /// The Apple authorization didn't carry an identity token and a matching nonce, so no
    /// Firebase credential could be built from it.
    case invalidAppleCredential
}

@MainActor
@Observable
final class AuthService {
    private(set) var userID: String?
    private(set) var isLoading = true
    @ObservationIgnored private var handle: AuthStateDidChangeListenerHandle?
    @ObservationIgnored private var currentAppleNonce: String?

    /// Call after `FirebaseApp.configure()`.
    func start() {
        guard handle == nil else { return }
        handle = Auth.auth().addStateDidChangeListener { [weak self] _, user in
            Task { @MainActor in
                self?.userID = user?.uid
                self?.isLoading = false
            }
        }
    }

    func signIn(email: String, password: String) async throws {
        try await Auth.auth().signIn(withEmail: email, password: password)
    }

    func signUp(email: String, password: String) async throws {
        try await Auth.auth().createUser(withEmail: email, password: password)
    }

    func signOut() throws { try Auth.auth().signOut() }

    func sendPasswordReset(email: String) async throws {
        try await Auth.auth().sendPasswordReset(withEmail: email)
    }

    // MARK: - Sign in with Apple

    /// Call while building the `ASAuthorizationAppleIDRequest` and set its `nonce` to the
    /// returned value. Keeps the raw nonce to verify the ID token Apple hands back against,
    /// so a captured token can't be replayed against us.
    func makeAppleRequestNonce() -> String {
        let nonce = Self.randomNonceString()
        currentAppleNonce = nonce
        return Self.sha256(nonce)
    }

    func signInWithApple(_ authorization: ASAuthorization) async throws {
        let credential = try Self.firebaseCredential(from: authorization, rawNonce: currentAppleNonce)
        currentAppleNonce = nil
        try await Auth.auth().signIn(with: credential)
    }

    /// Firebase requires a recent sign-in before sensitive operations like deleting the account.
    func reauthenticateWithApple(_ authorization: ASAuthorization) async throws {
        guard let user = Auth.auth().currentUser else { return }
        let credential = try Self.firebaseCredential(from: authorization, rawNonce: currentAppleNonce)
        currentAppleNonce = nil
        try await user.reauthenticate(with: credential)
    }

    /// Tells Apple this app no longer has standing permission to sign this person in. Only
    /// meaningful right before deleting the account.
    func revokeAppleToken(from authorization: ASAuthorization) async throws {
        guard let appleCredential = authorization.credential as? ASAuthorizationAppleIDCredential,
              let codeData = appleCredential.authorizationCode,
              let code = String(data: codeData, encoding: .utf8)
        else { return }
        try await Auth.auth().revokeToken(withAuthorizationCode: code)
    }

    func deleteCurrentUser() async throws {
        try await Auth.auth().currentUser?.delete()
    }

    private static func firebaseCredential(from authorization: ASAuthorization, rawNonce: String?) throws -> AuthCredential {
        guard let rawNonce,
              let appleCredential = authorization.credential as? ASAuthorizationAppleIDCredential,
              let tokenData = appleCredential.identityToken,
              let idToken = String(data: tokenData, encoding: .utf8)
        else { throw AuthServiceError.invalidAppleCredential }
        return OAuthProvider.credential(withProviderID: "apple.com", idToken: idToken, rawNonce: rawNonce)
    }

    /// Apple's recommended recipe: ASCII characters drawn from a secure random byte stream.
    private static func randomNonceString(length: Int = 32) -> String {
        precondition(length > 0)
        let charset: [Character] = Array("0123456789ABCDEFGHIJKLMNOPQRSTUVXYZabcdefghijklmnopqrstuvwxyz-._")
        var result = ""
        var remainingLength = length
        while remainingLength > 0 {
            var randoms = [UInt8](repeating: 0, count: 16)
            let status = SecRandomCopyBytes(kSecRandomDefault, randoms.count, &randoms)
            precondition(status == errSecSuccess, "Unable to generate a secure nonce.")
            for random in randoms where remainingLength > 0 {
                if random < charset.count {
                    result.append(charset[Int(random)])
                    remainingLength -= 1
                }
            }
        }
        return result
    }

    private static func sha256(_ input: String) -> String {
        SHA256.hash(data: Data(input.utf8)).compactMap { String(format: "%02x", $0) }.joined()
    }
}
