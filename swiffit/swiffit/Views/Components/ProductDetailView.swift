import SwiftUI

struct ProductDetailView: View {
    let item: Product
    let onClose: () -> Void
    var namespace: Namespace.ID
    
    var body: some View {
        ScrollView {
            VStack(alignment: .leading) {
                // Image Header
                // We use matchedGeometryEffect here to match the card's image
                ZStack(alignment: .topTrailing) {
                    Color.gray // Placeholder matching card
                        .frame(height: 450)
                        .overlay(
                             Image(systemName: "tshirt")
                                .resizable()
                                .aspectRatio(contentMode: .fit)
                                .padding(50)
                                .foregroundColor(.white.opacity(0.3))
                        )
                        .matchedGeometryEffect(id: "image\(item.id)", in: namespace)
                    
                    Button(action: onClose) {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 30))
                            .foregroundColor(.white)
                            .padding()
                            .shadow(radius: 2)
                    }
                    .padding(.top, 50)
                }
                
                VStack(alignment: .leading, spacing: 16) {
                    Text(item.brand.uppercased())
                        .font(.subheadline)
                        .fontWeight(.semibold)
                        .foregroundColor(.secondary)
                        .matchedGeometryEffect(id: "brand\(item.id)", in: namespace)
                    
                    Text(item.title)
                        .font(.largeTitle)
                        .fontWeight(.bold)
                        .matchedGeometryEffect(id: "title\(item.id)", in: namespace)
                    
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
                        .lineSpacing(4)
                    
                    // Details Grid
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], alignment: .leading, spacing: 20) {
                        if !item.category.isEmpty {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Kategorie")
                                    .font(.headline)
                                    .foregroundColor(.primary)
                                Text(item.category)
                                    .font(.subheadline)
                                    .foregroundColor(.secondary)
                            }
                        }
                        
                        if !item.gender.isEmpty {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Geschlecht")
                                    .font(.headline)
                                    .foregroundColor(.primary)
                                Text(item.gender)
                                    .font(.subheadline)
                                    .foregroundColor(.secondary)
                            }
                        }
                        
                        if !item.color.isEmpty {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Farbe")
                                    .font(.headline)
                                    .foregroundColor(.primary)
                                Text(item.color)
                                    .font(.subheadline)
                                    .foregroundColor(.secondary)
                            }
                        }
                        
                        if !item.material.isEmpty {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Material")
                                    .font(.headline)
                                    .foregroundColor(.primary)
                                Text(item.material)
                                    .font(.subheadline)
                                    .foregroundColor(.secondary)
                            }
                        }
                    }
                    .padding(.top, 10)
                        
                    Spacer(minLength: 50)
                    
                    Button(action: {
                        // Link handling
                        if let url = URL(string: item.link), !item.link.isEmpty {
                            UIApplication.shared.open(url)
                        } else if let imageURL = item.imageLink {
                            // Fallback to image link
                            UIApplication.shared.open(imageURL)
                        }
                    }) {
                        VStack(spacing: 4) {
                            Text("Buy Now")
                                .font(.headline)
                            Text("Affiliate-Link – wir erhalten eine Provision.")
                                .font(.caption2)
                                .opacity(0.8)
                        }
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
        .edgesIgnoringSafeArea(.top)
        .background(Color.white)
        // Transition for the whole view
        .transition(.move(edge: .bottom)) 
    }
}
