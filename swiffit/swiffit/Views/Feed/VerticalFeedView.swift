import SwiftUI

struct VerticalFeedView: View {
    @ObservedObject var viewModel: FeedViewModel
    @State private var stackItems: [ClothingItem] = []
    @State private var history: [ClothingItem] = []
    
    var body: some View {
        GeometryReader { geometry in
            ZStack {
                if stackItems.isEmpty {
                    VStack {
                        Image(systemName: "checkmark.circle")
                            .font(.system(size: 50))
                            .padding()
                        Text("You're all caught up!")
                            .font(.headline)
                        
                        Button("Reset") {
                            stackItems = viewModel.items
                            history.removeAll()
                        }
                        .padding()
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    // Show only top 2 items for performance and correct stacking order
                    // We use prefix(2) so we show the first two items (Index 0 and 1).
                    // We reverse them so Index 1 is drawn first (Bottom), and Index 0 is drawn last (Top).
                    ForEach(Array(stackItems.prefix(2).reversed()), id: \.id) { item in
                        ScrollableCardView(item: item,
                                           geometry: geometry,
                                           onSwipeRight: {
                                               viewModel.swipeRight(item: item)
                                               removeItem(item)
                                           },
                                           onSwipeLeft: {
                                               viewModel.swipeLeft(item: item)
                                               removeItem(item)
                                           },
                                           onUndo: history.isEmpty ? nil : {
                                               undoSwipe()
                                           })
                            .id(item.id) // Force distinct identity to prevent state reuse issues
                    }
                }
            }
        }
        .onAppear {
            if stackItems.isEmpty {
                stackItems = viewModel.items
            }
            // Retry load if empty
            if stackItems.isEmpty && viewModel.items.isEmpty {
                viewModel.loadData()
            }
        }
        .onReceive(viewModel.$items) { newItems in
            // Update stack when data arrives from API
            if stackItems.isEmpty {
                stackItems = newItems
            }
        }
    }
    
    private func removeItem(_ item: ClothingItem) {
        withAnimation {
            history.append(item)
            stackItems.removeAll { $0.id == item.id }
        }
    }
    
    private func undoSwipe() {
        guard let lastItem = history.popLast() else { return }
        withAnimation {
            stackItems.insert(lastItem, at: 0)
        }
    }
}

struct ScrollableCardView: View {
    let item: ClothingItem
    let geometry: GeometryProxy
    let onSwipeRight: () -> Void
    let onSwipeLeft: () -> Void
    let onUndo: (() -> Void)?
    
    @State private var offset = CGSize.zero
    
    var body: some View {
        // The Card itself is a ScrollView
        ScrollView(.vertical, showsIndicators: false) {
            VStack(spacing: 0) {
                // Top Part: The Image Card (Full Screen Height minus padding)
                ZStack {
                    ClothingCardView(item: item, toggleFavoriteAction: {}, onUndo: onUndo)
                        // .disabled(true) // We need buttons to work now
                }
                // Make the card fill the safe area properly
                .frame(height: geometry.size.height - 40)
                .cornerRadius(20)
                .shadow(radius: 5)
                .padding(.vertical, 20)
                
                // Bottom Part: Details
                VStack(alignment: .leading, spacing: 20) {
                    Text(item.brand.uppercased())
                        .font(.subheadline)
                        .fontWeight(.bold)
                        .foregroundColor(.secondary)
                    
                    Text(item.description)
                        .font(.body)
                        .foregroundColor(.primary)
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
                    
                    Button(action: {
                        if let url = URL(string: item.link) {
                            UIApplication.shared.open(url)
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
                    .padding(.top, 20)
                    
                    Spacer(minLength: 100) // Extra scroll space
                }
                .padding(24)
                .frame(maxWidth: .infinity)
                .background(Color.white)
                // Rounded top corners for the details sheet effect
                .clipShape(RoundedRectangle(cornerRadius: 20))
                .shadow(radius: 5)
                // Overlap the card slightly
                .offset(y: -20)
            }
            .padding(.horizontal, 10)
        }
        .frame(width: geometry.size.width)
        // Important: The background of the ScrollView must be clear so swipes outside content don't register?
        // Actually we want to catch swipes.
        .background(Color.clear)
        
        // Overlay Swipe Indicators
        .overlay(
            ZStack {
                if offset.width > 0 {
                    Rectangle()
                        .fill(Color.green.opacity(0.3))
                        .ignoresSafeArea()
                        .allowsHitTesting(false)
                } else if offset.width < 0 {
                    Rectangle()
                        .fill(Color.red.opacity(0.3))
                        .ignoresSafeArea()
                        .allowsHitTesting(false)
                }
            }
        )
        
        // Swipe Logic
        .offset(x: offset.width)
        .rotationEffect(.degrees(Double(offset.width / 20)))
        .simultaneousGesture(
            DragGesture()
                .onChanged { value in
                    // Only move card if horizontal drag is significant
                    // This allows vertical scrolling to happen naturally via ScrollView
                    if abs(value.translation.width) > abs(value.translation.height) {
                         self.offset.width = value.translation.width
                    }
                }
                .onEnded { value in
                    if offset.width > 100 {
                        withAnimation { offset.width = 1000 }
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1, execute: onSwipeRight)
                    } else if offset.width < -100 {
                        withAnimation { offset.width = -1000 }
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1, execute: onSwipeLeft)
                    } else {
                        withAnimation(.spring()) { offset = .zero }
                    }
                }
        )
    }
}
