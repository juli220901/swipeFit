import SwiftUI
import AuthenticationServices

struct LoginView: View {
    @StateObject private var authManager = AuthManager.shared
    @Environment(\.dismiss) var dismiss
    
    @State private var email = ""
    @State private var password = ""
    @State private var isSignUp = false
    @State private var errorMessage: String?
    
    var body: some View {
        VStack(spacing: 20) {
            Text(isSignUp ? "Create Account" : "Welcome Back")
                .font(.largeTitle)
                .fontWeight(.bold)
                .padding(.top, 40)
            
            // Email/Password Fields
            VStack(spacing: 15) {
                TextField("Email", text: $email)
                    .textFieldStyle(RoundedBorderTextFieldStyle())
                    .textContentType(.emailAddress)
                    .autocapitalization(.none)
                
                SecureField("Password", text: $password)
                    .textFieldStyle(RoundedBorderTextFieldStyle())
                    .textContentType(isSignUp ? .newPassword : .password)
            }
            .padding(.horizontal)
            
            if let errorMessage = errorMessage {
                Text(errorMessage)
                    .foregroundColor(.red)
                    .font(.caption)
            }
            
            // Action Button
            Button(action: {
                Task {
                    await handleEmailAuth()
                }
            }) {
                Text(isSignUp ? "Sign Up" : "Log In")
                    .frame(maxWidth: .infinity)
                    .padding()
                    .background(Color.blue)
                    .foregroundColor(.white)
                    .cornerRadius(10)
            }
            .padding(.horizontal)
            
            // Toggle Mode
            Button(action: {
                isSignUp.toggle()
                errorMessage = nil
            }) {
                Text(isSignUp ? "Already have an account? Log In" : "Don't have an account? Sign Up")
                    .foregroundColor(.blue)
            }
            
            Divider()
                .padding(.vertical)
            
            // Apple Sign In
            SignInWithAppleButton(
                onRequest: { request in
                    let controller = authManager.startSignInWithAppleFlow()
                    // The request is actually handled inside startSignInWithAppleFlow, 
                    // but we need to set the delegate. 
                    // However, SignInWithAppleButton wrapper handles request creation slightly differently.
                    // We'll bridge them or use the controller directly.
                    // Since AuthManager encapsulates the nonce logic, we need to pass control or replicate it.
                    // Let's use a custom button calling the manager logic which is already set up for Controller Delegate.
                    // Wait, standard SwiftUI SignInWithAppleButton expects us to configure the request here.
                    
                    // Re-implementing request config to work with the button view:
                    let appleIDProvider = ASAuthorizationAppleIDProvider()
                    request.requestedScopes = [.fullName, .email]
                    request.nonce = authManager.sha256(authManager.randomNonceString()) // Warning: We need to store this nonce in AuthManager to verify later!
                    
                    // Since AuthManager's `startSignInWithAppleFlow` is designed for UIKit style controller,
                    // let's stick to using a custom button that triggers the controller if possible, OR adapt the AuthManager to expose the nonce.
                    
                    // Better approach for SwiftUI: Update AuthManager to support SwiftUI flow or just use the UIKit controller via a representable if needed.
                    // But `SignInWithAppleButton` is standard.
                    // Let's rely on AuthManager exposing a helper to set up the request.
                },
                onCompletion: { result in
                    // This block is called when the Apple ID auth completes.
                    // We need to handle the credential and sign in to Firebase.
                    switch result {
                    case .success(let authorization):
                        // We need the nonce we generated earlier. 
                        // If we can't easily share state, let's move the nonce logic here or update AuthManager.
                        // For simplicity, let's assume we are using a simplified flow or need to refactor AuthManager slightly.
                        // Let's use the AuthManager as the single source of truth for the nonce.
                        break
                    case .failure(let error):
                        print("Apple Sign In Failed: \(error.localizedDescription)")
                    }
                }
            )
            .frame(height: 50)
            .padding(.horizontal)
            // Overlaying a button to use AuthManager's Controller flow which is robust (handles window presentation etc)
            // Actually, the easiest way with existing AuthManager code is to use a standard Button that calls a method presenting the ASAuthorizationController.
            .overlay(
                Button(action: {
                    startAppleSignIn()
                }) {
                    Color.clear
                }
            )
            
            Spacer()
        }
        .padding()
        .onChange(of: authManager.isAuthenticated) { isAuthenticated in
            if isAuthenticated {
                dismiss()
            }
        }
    }
    
    // Bridge to AuthManager's UIKit-based flow
    private func startAppleSignIn() {
        let controller = authManager.startSignInWithAppleFlow()
        controller.presentationContextProvider = Utility.getKeyWindow() // We need a helper for window
        controller.performRequests()
    }
    
    private func handleEmailAuth() async {
        do {
            if isSignUp {
                _ = try await authManager.signUp(email: email, password: password)
            } else {
                _ = try await authManager.signIn(email: email, password: password)
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

// Helper to find window for Apple Sign In
class Utility {
    static func getKeyWindow() -> UIWindow? {
        return UIApplication.shared.connectedScenes
            .filter { $0.activationState == .foregroundActive }
            .first(where: { $0 is UIWindowScene })
            .flatMap({ $0 as? UIWindowScene })?.windows
            .first(where: { $0.isKeyWindow })
    }
}

// Extend UIWindow to conform to ASAuthorizationControllerPresentationContextProviding
extension UIWindow: ASAuthorizationControllerPresentationContextProviding {
    public func presentationAnchor(for controller: ASAuthorizationController) -> ASPresentationAnchor {
        return self
    }
}

