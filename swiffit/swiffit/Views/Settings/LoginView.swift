import SwiftUI
import AuthenticationServices

struct LoginView: View {
    @StateObject private var authManager = AuthManager.shared
    // Removed dismiss logic as this is now the root view
    
    @State private var email = ""
    @State private var password = ""
    @State private var isSignUp = false
    @State private var errorMessage: String?
    @State private var algorithmConsent = false
    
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
                
                if isSignUp {
                    VStack(alignment: .leading, spacing: 10) {
                        Toggle(isOn: $algorithmConsent) {
                            Text("Personalisierung aktivieren")
                                .font(.subheadline)
                                .fontWeight(.medium)
                        }
                        .toggleStyle(SwitchToggleStyle(tint: .blue))
                        
                        Text("Durch die Aktivierung erlaubst du uns, deine Interaktionen (Swipes & Favoriten) lokal zu analysieren, um ein Stilprofil (Vektor) für personalisierte Empfehlungen zu erstellen. Du kannst dies jederzeit in den Einstellungen widerrufen.")
                            .font(.caption2)
                            .foregroundColor(.secondary)
                    }
                    .padding(.top, 5)
                }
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
                // Save algorithm consent to UserDefaults so FeedViewModel can pick it up
                var initialPreferences = UserPreferences()
                initialPreferences.isAlgorithmConsentGiven = algorithmConsent
                if let encoded = try? JSONEncoder().encode(initialPreferences) {
                    UserDefaults.standard.set(encoded, forKey: "user_preferences_v2")
                }
                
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
