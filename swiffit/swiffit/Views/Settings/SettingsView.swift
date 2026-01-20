import SwiftUI
import Charts
import FirebaseAuth

struct SettingsView: View {
    @ObservedObject var viewModel: FeedViewModel
    @StateObject private var authManager = AuthManager.shared
    @State private var showResetAlert = false
    @State private var showDeleteDataAlert = false
    @State private var showDeleteAccountAlert = false
    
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
                            
                            Button(role: .destructive, action: {
                                showDeleteAccountAlert = true
                            }) {
                                HStack {
                                    Text("Account dauerhaft löschen")
                                    Spacer()
                                    Image(systemName: "exclamationmark.triangle")
                                }
                            }
                            .alert("Account endgültig löschen?", isPresented: $showDeleteAccountAlert) {
                                Button("Abbrechen", role: .cancel) { }
                                Button("Löschen", role: .destructive) {
                                    viewModel.deleteAccount()
                                }
                            } message: {
                                Text("Dies löscht deinen Account, alle Likes, Gruppen und dein Stilprofil unwiderruflich. Dieser Vorgang kann nicht rückgängig gemacht werden.")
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
                
                Section(header: Text("Datenschutz & Algorithmus")) {
                    VStack(alignment: .leading, spacing: 8) {
                        Toggle(isOn: Binding(
                            get: { viewModel.preferences.isAlgorithmConsentGiven },
                            set: { viewModel.toggleAlgorithmConsent(to: $0) }
                        )) {
                            Text("Personalisierung erlauben")
                                .font(.body)
                        }
                        
                        Text("Wir nutzen Algorithmen, um dir Kleidung vorzuschlagen, die deinem Stil entspricht. Wenn du dies deaktivierst, erhältst du stattdessen zufällige Vorschläge.")
                            .font(.caption)
                            .foregroundColor(.secondary)
                        
                        Divider()
                            .padding(.vertical, 4)
                        
                        Button(role: .destructive, action: {
                            showDeleteDataAlert = true
                        }) {
                            Label("Profiling-Daten löschen", systemImage: "trash")
                                .font(.subheadline)
                        }
                        .alert("Alle Profiling-Daten löschen?", isPresented: $showDeleteDataAlert) {
                            Button("Abbrechen", role: .cancel) { }
                            Button("Löschen", role: .destructive) {
                                withAnimation {
                                    viewModel.clearProfilingData()
                                }
                            }
                        } message: {
                            Text("Dies löscht dein Stilprofil, alle gelernten Gewichte und deine Swipe-Historie unwiderruflich.")
                        }
                    }
                    .padding(.vertical, 4)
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
                    
                    Link(destination: URL(string: "https://swipefit.tech/datenschutz.html")!) {
                        HStack {
                            Text("Datenschutzerklärung")
                            Spacer()
                            Image(systemName: "safari")
                        }
                    }
                    
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Finanzierung")
                            .font(.subheadline)
                            .fontWeight(.medium)
                        Text("Diese App finanziert sich über Affiliate-Links. Wenn du über diese Links etwas kaufst, erhalten wir eine kleine Provision. Für dich entstehen dabei keine Nachteile oder Mehrkosten.")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                    .padding(.vertical, 4)
                }
            }
            .navigationTitle("Einstellungen")
            .sheet(isPresented: $viewModel.showReauthDialog) {
                VStack(spacing: 20) {
                    Text("Sicherheits-Check")
                        .font(.headline)
                        .padding(.top)
                    
                    Text("Um deinen Account endgültig zu löschen, bestätige bitte dein Passwort.")
                        .font(.subheadline)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal)

                    SecureField("Passwort", text: $viewModel.reauthPassword)
                        .textFieldStyle(RoundedBorderTextFieldStyle())
                        .padding(.horizontal)

                    Button(role: .destructive) {
                        viewModel.deleteAccount(password: viewModel.reauthPassword)
                    } label: {
                        Text("Bestätigen & Endgültig Löschen")
                            .frame(maxWidth: .infinity)
                            .padding()
                            .background(viewModel.reauthPassword.isEmpty ? Color.gray : Color.red)
                            .foregroundColor(.white)
                            .cornerRadius(10)
                    }
                    .disabled(viewModel.reauthPassword.isEmpty)

                    Button("Abbrechen") {
                        viewModel.showReauthDialog = false
                        viewModel.reauthPassword = ""
                    }
                    .foregroundColor(.secondary)
                    .padding(.bottom)
                }
                .padding()
                .presentationDetents([.medium])
            }
            // Removed sheet modifier for LoginView
        }
    }
}
