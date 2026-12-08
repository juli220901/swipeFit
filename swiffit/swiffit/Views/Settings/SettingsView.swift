import SwiftUI
import Charts
import FirebaseAuth

struct SettingsView: View {
    @ObservedObject var viewModel: FeedViewModel
    @StateObject private var authManager = AuthManager.shared
    @State private var showResetAlert = false
    // Removed showLoginView state
    
    var body: some View {
        NavigationView {
            List {
                Section(header: Text("Account")) {
                    if authManager.isDemoMode {
                        HStack {
                            Text("Demo-Modus")
                            Spacer()
                            Text("Daten nur auf diesem Gerät")
                                .foregroundColor(.gray)
                        }
                        if authManager.isFirebaseAvailable {
                            Button(role: .destructive, action: {
                                try? authManager.signOut()
                            }) {
                                Text("Demo beenden")
                            }
                        }
                    } else if authManager.isAuthenticated {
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
                        // Should rarely happen due to App logic, but failsafe
                        Text("Not Logged In")
                            .foregroundColor(.red)
                    }
                }
                
                Section(header: Text("Präferenzen")) {
                    // Gender Selection (Multi-select)
                    Menu {
                        Button(action: {
                            viewModel.selectedGenders.removeAll()
                        }) {
                            HStack {
                                Text("Alle")
                                if viewModel.selectedGenders.isEmpty {
                                    Spacer()
                                    Image(systemName: "checkmark")
                                }
                            }
                        }
                        
                        ForEach(viewModel.availableGenders, id: \.self) { gender in
                            Button(action: {
                                viewModel.toggleGender(gender)
                            }) {
                                HStack {
                                    Text(gender)
                                    if viewModel.selectedGenders.contains(gender) {
                                        Spacer()
                                        Image(systemName: "checkmark")
                                    }
                                }
                            }
                        }
                    } label: {
                        HStack {
                            Text("Bevorzugtes Geschlecht")
                            Spacer()
                            if viewModel.selectedGenders.isEmpty {
                                Text("Alle")
                                    .foregroundColor(.gray)
                            } else {
                                Text(viewModel.selectedGenders.joined(separator: ", "))
                                    .foregroundColor(.gray)
                                    .lineLimit(1)
                            }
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
            // Removed sheet modifier for LoginView
        }
    }
}
