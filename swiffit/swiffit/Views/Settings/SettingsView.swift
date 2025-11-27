import SwiftUI
import Charts

struct SettingsView: View {
    @ObservedObject var viewModel: FeedViewModel
    @State private var showResetAlert = false
    
    var body: some View {
        NavigationView {
            List {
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
                            Text("Statisch (Zufall)")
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
        }
    }
}

// Extracted and enhanced version of AlgoDebugView specifically for the settings page
// REMOVED: AlgorithmDetailView and related structs (StatCard) as algorithm is now static.

