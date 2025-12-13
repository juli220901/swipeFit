import SwiftUI

struct ContentView: View {
    @StateObject private var viewModel = FeedViewModel()
    
    var body: some View {
        TabView {
            VerticalFeedView(viewModel: viewModel)
                .tabItem {
                    Image(systemName: "rectangle.stack")
                    Text("Feed")
                }
            
            FavoritesView(viewModel: viewModel)
                .tabItem {
                    Image(systemName: "heart.fill")
                    Text("Favorites")
                }
            
            SettingsView(viewModel: viewModel)
                .tabItem {
                    Image(systemName: "gear")
                    Text("Settings")
                }
        }
        .accentColor(.black) // Or your brand color
        .preferredColorScheme(.light) // Force light mode
    }
}
