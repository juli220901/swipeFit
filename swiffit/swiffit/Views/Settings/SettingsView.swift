import SwiftUI
import Charts
import FirebaseAuth

struct SettingsView: View {
    @ObservedObject var viewModel: FeedViewModel
    @StateObject private var authManager = AuthManager.shared
    @State private var showResetAlert = false
    @State private var showLoginView = false
    
    var body: some View {
        NavigationView {
            List {
                Section(header: Text("Account")) {
                    if authManager.isAuthenticated {
                        if let user = authManager.currentUser {
                            HStack {
                                Text("Logged in as:")
                                Spacer()
                                Text(user.email ?? "Apple User")
                                    .foregroundColor(.gray)
                            }
                            
                            Button(role: .destructive, action: {
                                try? authManager.signOut()
                            }) {
                                Text("Sign Out")
                            }
                        }
                    } else {
                        Button(action: {
                            showLoginView = true
                        }) {
                            Label("Log In / Sign Up", systemImage: "person.circle")
                        }
                    }
                }
                
                Section(header: Text("Algorithmus Steuerung")) {
                    Button(role: .destructive, action: {
                        showResetAlert = true
                    }) {
                        Label("Feed zurücksetzen", systemImage: "arrow.counterclockwise")
                            .foregroundColor(.red)
                    }
                    .alert("Feed zurücksetzen?", isPresented: $showResetAlert) {
                        Button("Abbrechen", role: .cancel) { }
                        Button("Zurücksetzen", role: .destructive) {
                            withAnimation {
                                viewModel.resetAlgorithm()
                            }
                        }
                    } message: {
                        Text("Dies mischt den Feed neu und beginnt von vorne.")
                    }
                    
                    Button(action: {
                        viewModel.loadData()
                    }) {
                        Label("Feed neu laden", systemImage: "arrow.clockwise")
                    }
                }
                
                Section(header: Text("Algorithmus Status")) {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Label("Modus:", systemImage: "gearshape.2")
                                .font(.caption)
                            Spacer()
                            Text("Hybrid (Embedding + Rules)")
                                .font(.caption.bold())
                        }
                        
                        Divider()
                        
                        HStack {
                            Label("Letzte Aktion:", systemImage: "bolt.fill")
                                .font(.caption)
                            Spacer()
                            Text(viewModel.debugLastAction)
                                .font(.caption.bold())
                                .lineLimit(1)
                        }
                        
                        if !viewModel.userEmbedding.isEmpty {
                            Divider()
                            HStack {
                                Label("Profil Vektor:", systemImage: "chart.bar.fill")
                                    .font(.caption)
                                Spacer()
                                Text("Aktiv (\(viewModel.userEmbedding.count) dims)")
                                    .font(.caption.bold())
                                    .foregroundColor(.green)
                            }
                        }
                    }
                    .padding(.vertical, 4)
                }
                
                Section(header: Text("App Info")) {
                    HStack {
                        Text("Version")
                        Spacer()
                        Text("1.0.0 (Beta)")
                            .foregroundColor(.gray)
                    }
                }
            }
            .navigationTitle("Einstellungen")
            .sheet(isPresented: $showLoginView) {
                LoginView()
            }
        }
    }
}
