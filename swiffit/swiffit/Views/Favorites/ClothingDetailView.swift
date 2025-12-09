import SwiftUI

struct ClothingDetailView: View {
    let item: Product
    let onToggleFavorite: () -> Void
    
    // We track local state to update the UI immediately
    @State private var isFavorite: Bool
    
    init(item: Product, onToggleFavorite: @escaping () -> Void) {
        self.item = item
        self.onToggleFavorite = onToggleFavorite
        // Initialize state with the item's current status
        _isFavorite = State(initialValue: item.isFavorite)
    }
    
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                // Image Header
                ZStack(alignment: .topTrailing) {
                    AsyncImage(url: item.imageLink) { phase in
                        switch phase {
                        case .empty:
                            Color.gray
                                .aspectRatio(0.8, contentMode: .fit)
                                .overlay(ProgressView())
                        case .success(let image):
                            image
                                .resizable()
                                .aspectRatio(contentMode: .fit)
                        case .failure:
                            Color.gray
                                .aspectRatio(0.8, contentMode: .fit)
                                .overlay(
                                     Image(systemName: "wifi.slash")
                                        .resizable()
                                        .aspectRatio(contentMode: .fit)
                                        .padding(50)
                                        .foregroundColor(.white.opacity(0.3))
                                )
                        @unknown default:
                            EmptyView()
                        }
                    }
                    
                    // Favorite Button Overlay (instead of Toolbar to prevent duplication bug in TabView)
                    Button(action: {
                        isFavorite.toggle()
                        onToggleFavorite()
                    }) {
                        Image(systemName: isFavorite ? "heart.fill" : "heart")
                            .font(.system(size: 22))
                            .foregroundColor(isFavorite ? .red : .gray)
                            .padding(10)
                            .background(Color.white.opacity(0.8))
                            .clipShape(Circle())
                            .shadow(radius: 2)
                    }
                    .padding()
                }
                .frame(maxWidth: .infinity)
                .background(Color.gray.opacity(0.1))
                
                VStack(alignment: .leading, spacing: 20) {
                    Text(item.brand.uppercased())
                        .font(.subheadline)
                        .fontWeight(.bold)
                        .foregroundColor(.secondary)
                    
                    Text(item.title)
                        .font(.largeTitle)
                        .fontWeight(.bold)
                    
                    Text(item.formattedPrice)
                        .font(.title2)
                        .fontWeight(.medium)
                        .foregroundColor(.primary)
                    
                    Divider()
                    
                    Text("Description")
                        .font(.headline)
                    
                    Text(item.description)
                        .font(.body)
                        .foregroundColor(.secondary)
                        .lineSpacing(6)
                    
                    // Details Grid
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], alignment: .leading, spacing: 20) {
                        if !item.category.isEmpty {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Kategorie")
                                    .font(.caption)
                                    .foregroundColor(.gray)
                                Text(item.category)
                                    .font(.headline)
                            }
                        }
                        
                        if !item.gender.isEmpty {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Geschlecht")
                                    .font(.caption)
                                    .foregroundColor(.gray)
                                Text(item.gender)
                                    .font(.headline)
                            }
                        }
                        
                        if !item.color.isEmpty {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Farbe")
                                    .font(.caption)
                                    .foregroundColor(.gray)
                                Text(item.color)
                                    .font(.headline)
                            }
                        }
                        
                        if !item.material.isEmpty {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Material")
                                    .font(.caption)
                                    .foregroundColor(.gray)
                                Text(item.material)
                                    .font(.headline)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                    .padding(.top)
                    
                    Spacer(minLength: 50)
                    
                    Button(action: {
                        if let url = URL(string: item.link), !item.link.isEmpty {
                            UIApplication.shared.open(url)
                        } else if let imageURL = item.imageLink {
                            UIApplication.shared.open(imageURL)
                        }
                    }) {
                        Text("Buy Now")
                            .font(.headline)
                            .foregroundColor(.white)
                            .frame(maxWidth: .infinity)
                            .padding()
                            .background(Color.black)
                            .cornerRadius(12)
                    }
                }
                .padding()
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        // Removed ToolbarItem to prevent duplication bug in TabView
        // .toolbar { ... }
    }
}
