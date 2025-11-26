import SwiftUI

struct ClothingDetailView: View {
    let item: ClothingItem
    let onToggleFavorite: () -> Void
    
    // We track local state to update the UI immediately
    @State private var isFavorite: Bool
    
    init(item: ClothingItem, onToggleFavorite: @escaping () -> Void) {
        self.item = item
        self.onToggleFavorite = onToggleFavorite
        // Initialize state with the item's current status
        _isFavorite = State(initialValue: item.isFavorite)
    }
    
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                // Image Header
                ZStack {
                    AsyncImage(url: URL(string: item.image)) { phase in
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
                    
                    // Details
                    HStack {
                        VStack(alignment: .leading) {
                            Text("Material")
                                .font(.caption)
                                .foregroundColor(.gray)
                            Text("100% Cotton")
                                .font(.headline)
                        }
                        Spacer()
                        VStack(alignment: .leading) {
                            Text("Fit")
                                .font(.caption)
                                .foregroundColor(.gray)
                            Text("Regular Fit")
                                .font(.headline)
                        }
                    }
                    .padding(.top)
                    
                    Spacer(minLength: 50)
                    
                    Button(action: {}) {
                        Text("Add to Cart")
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
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button(action: {
                    isFavorite.toggle()
                    onToggleFavorite()
                }) {
                    Image(systemName: isFavorite ? "heart.fill" : "heart")
                        .foregroundColor(isFavorite ? .red : .gray)
                }
            }
        }
    }
}
