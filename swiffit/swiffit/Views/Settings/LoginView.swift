import SwiftUI
import AuthenticationServices

struct LoginView: View {
    @StateObject private var authManager = AuthManager.shared
    // Removed dismiss logic as this is now the root view
    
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
            // Note: Apple Auth logic is currently disabled in AuthManager until configured in Firebase
            SignInWithAppleButton(
                onRequest: { request in
                    // Just a placeholder as we use custom controller logic
                },
                onCompletion: { result in
                    // Placeholder
                }
            )
            .frame(height: 50)
            .padding(.horizontal)
            .overlay(
                Button(action: {
                    startAppleSignIn()
                }) {
                    Color.clear
                }
            )

            Button(action: {
                authManager.startDemo()
            }) {
                Text("Ohne Konto ausprobieren")
                    .foregroundColor(.secondary)
            }
            .padding(.top, 8)
            
            Spacer()
        }
        .padding()
        // Removed .onChange(of: authManager.isAuthenticated) logic 
        // swiffitApp will handle the view switch automatically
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
