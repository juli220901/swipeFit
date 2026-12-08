import Foundation
import FirebaseAuth
import FirebaseCore
import AuthenticationServices
import CryptoKit
import Combine

class AuthManager: NSObject, ObservableObject {
    static let shared = AuthManager()
    
    @Published var currentUser: User?
    @Published var isAuthenticated: Bool = false
    /// Demo-Modus: App ohne Konto nutzen. Daten bleiben nur auf dem Gerät.
    /// Aktiv per Knopf auf dem Login-Bildschirm, per Startargument `-demo`
    /// oder automatisch, wenn keine Firebase-Konfiguration vorhanden ist.
    @Published var isDemoMode: Bool = false

    /// Firebase ist nur eingerichtet, wenn eine GoogleService-Info.plist im Bundle liegt.
    var isFirebaseAvailable: Bool { FirebaseApp.app() != nil }

    override init() {
        super.init()
        guard FirebaseApp.app() != nil else {
            isDemoMode = true
            isAuthenticated = true
            return
        }
        isDemoMode = ProcessInfo.processInfo.arguments.contains("-demo")
        self.currentUser = Auth.auth().currentUser
        self.isAuthenticated = (Auth.auth().currentUser != nil) || isDemoMode

        // Listen for auth state changes
        Auth.auth().addStateDidChangeListener { [weak self] _, user in
            guard let self else { return }
            self.currentUser = user
            self.isAuthenticated = (user != nil) || self.isDemoMode
        }
    }

    func startDemo() {
        isDemoMode = true
        isAuthenticated = true
    }

    // MARK: - Email/Password Auth
    
    func signUp(email: String, password: String) async throws -> AuthDataResult {
        return try await Auth.auth().createUser(withEmail: email, password: password)
    }
    
    func signIn(email: String, password: String) async throws -> AuthDataResult {
        return try await Auth.auth().signIn(withEmail: email, password: password)
    }
    
    func signOut() throws {
        if isDemoMode {
            isDemoMode = false
            isAuthenticated = (currentUser != nil)
            return
        }
        try Auth.auth().signOut()
    }
    
    // MARK: - Apple Sign In Helpers
    // Implementation requires CryptoKit for nonce handling
    
    fileprivate var currentNonce: String?

    func startSignInWithAppleFlow() -> ASAuthorizationController {
        let nonce = randomNonceString()
        currentNonce = nonce
        let appleIDProvider = ASAuthorizationAppleIDProvider()
        let request = appleIDProvider.createRequest()
        request.requestedScopes = [.fullName, .email]
        request.nonce = sha256(nonce)

        let authorizationController = ASAuthorizationController(authorizationRequests: [request])
        authorizationController.delegate = self
        // Note: presentationContextProvider should be set by the View calling this
        return authorizationController
    }

    func randomNonceString(length: Int = 32) -> String {
        precondition(length > 0)
        var randomBytes = [UInt8](repeating: 0, count: length)
        let errorCode = SecRandomCopyBytes(kSecRandomDefault, randomBytes.count, &randomBytes)
        if errorCode != errSecSuccess {
            fatalError("Unable to generate nonce. SecRandomCopyBytes failed with OSStatus \(errorCode)")
        }

        let charset: [Character] = Array("0123456789ABCDEFGHIJKLMNOPQRSTUVXYZabcdefghijklmnopqrstuvwxyz-._")
        let nonce = randomBytes.map { byte in
            charset[Int(byte) % charset.count]
        }

        return String(nonce)
    }

    func sha256(_ input: String) -> String {
        let inputData = Data(input.utf8)
        let hashedData = SHA256.hash(data: inputData)
        let hashString = hashedData.compactMap {
            String(format: "%02x", $0)
        }.joined()

        return hashString
    }
}

extension AuthManager: ASAuthorizationControllerDelegate {
    func authorizationController(controller: ASAuthorizationController, didCompleteWithAuthorization authorization: ASAuthorization) {
        if let appleIDCredential = authorization.credential as? ASAuthorizationAppleIDCredential {
            guard let nonce = currentNonce else {
                fatalError("Invalid state: A login callback was received, but no login request was sent.")
            }
            guard let appleIDToken = appleIDCredential.identityToken else {
                print("Unable to fetch identity token")
                return
            }
            guard let idTokenString = String(data: appleIDToken, encoding: .utf8) else {
                print("Unable to serialize token string from data: \(appleIDToken.debugDescription)")
                return
            }
            
            // Fix for Swift Availability: Use initWithProviderID instead of static credential method if needed, or verify method signature.
            // The standard method is OAuthProvider.credential(...)
            // If unavailable in Swift, we can use the initializer:
            // Commented out until Apple Auth is enabled and verified
            /*
            let credential = OAuthProvider.credential(withProviderID: "apple.com",
                                                      idToken: idTokenString,
                                                      rawNonce: nonce)
            
            Task {
                do {
                    let result = try await Auth.auth().signIn(with: credential)
                    print("Apple Sign In Successful: \(result.user.uid)")
                } catch {
                    print("Error signing in with Apple: \(error)")
                }
            }
            */
            print("Apple Sign In token received but skipped in this version.")
        }
    }

    func authorizationController(controller: ASAuthorizationController, didCompleteWithError error: Error) {
        print("Sign in with Apple errored: \(error)")
    }
}

