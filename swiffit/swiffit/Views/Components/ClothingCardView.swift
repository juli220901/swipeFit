import SwiftUI

struct ClothingCardView: View {
    let item: Product
    let toggleFavoriteAction: () -> Void
    var onUndo: (() -> Void)? = nil
    
    var body: some View {
        ZStack(alignment: .bottom) {
            // Background Image
            GeometryReader { geo in
                AsyncImage(url: item.imageLink) { phase in
                    switch phase {
                    case .empty:
                        Color.gray
                            .overlay(ProgressView().tint(.white))
                    case .success(let image):
                        image
                            .resizable()
                            .aspectRatio(contentMode: .fit)
                            .padding(10) // Reduced breathing room to minimize white space
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                            .background(Color.white)
                    case .failure:
                        Color.gray
                            .overlay(
                                Image(systemName: "wifi.slash")
                                    .foregroundColor(.white.opacity(0.3))
                            )
                    @unknown default:
                        EmptyView()
                    }
                }
                .frame(width: geo.size.width, height: geo.size.height)
                .clipped()
            }
            
            // Overlay Information
            VStack(alignment: .leading) {
                Spacer()
                
                HStack(alignment: .bottom) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(item.title)
                            .font(.title2)
                            .fontWeight(.bold)
                            .foregroundColor(.black)
                            .lineLimit(2)
                        
                        Text(item.formattedPrice)
                            .font(.title3)
                            .fontWeight(.semibold)
                            .foregroundColor(.black)
                    }
                    
                    Spacer()
                    
                    // Action Buttons (Share, etc)
                    VStack(spacing: 20) {
                        // Return Button
                        if let onUndo = onUndo {
                            Button(action: onUndo) {
                                Image(systemName: "arrow.uturn.backward")
                                    .resizable()
                                    .aspectRatio(contentMode: .fit)
                                    .frame(width: 24, height: 24)
                                    .foregroundColor(.black)
                                    .padding(8)
                                    .background(Color.white)
                                    .clipShape(Circle())
                                    .shadow(radius: 5)
                            }
                        }
                        
                        // Placeholder for other actions like Share
                        Button(action: {}) {
                            Image(systemName: "arrowshape.turn.up.right.fill")
                                .resizable()
                                .aspectRatio(contentMode: .fit)
                                .frame(width: 30, height: 30)
                                .foregroundColor(.black)
                                .shadow(radius: 5)
                        }
                    }
                }
                .padding(.horizontal)
                .padding(.bottom, 30) // Add bottom padding for tab bar safe area if needed
            }
        }
        .edgesIgnoringSafeArea(.all)
    }
}

struct ClothingCardView_Previews: PreviewProvider {
    static var previews: some View {
        // Load real data from products.json for the preview
        let items = DataService.shared.loadProducts()
        
        // Use the first item from your data, or a fallback if the file is empty/missing
        let item = items.first.map { Product(from: $0) } ?? Product(
            id: "preview_fallback",
            title: "Fallback Item",
            brand: "Brand",
            price: 99.99,
            category: "Category",
            color: "Color",
            material: "Material",
            description: "Could not load products.json in Preview.",
            imageLink: "",
            gender: "Unisex"
        )
        
        ClothingCardView(
            item: item,
            toggleFavoriteAction: {}
        )
    }
}
