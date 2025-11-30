import SwiftUI

struct VerticalFeedView: View {
    @ObservedObject var viewModel: FeedViewModel
    @State private var history: [Product] = []
    @State private var startTime: Date?
    
    var body: some View {
        GeometryReader { geometry in
            VStack(spacing: 0) {
                // Filter Bar
                HStack {
                    Menu {
                        Button(action: {
                            viewModel.selectedCategories.removeAll()
                        }) {
                            HStack {
                                Text("All")
                                if viewModel.selectedCategories.isEmpty {
                                    Spacer()
                                    Image(systemName: "checkmark")
                                        .foregroundColor(.black)
                                }
                            }
                        }
                        
                        ForEach(viewModel.availableCategories, id: \.self) { category in
                            Button(action: {
                                viewModel.toggleCategory(category)
                            }) {
                                HStack {
                                    Text(category)
                                    if viewModel.selectedCategories.contains(category) {
                                        Spacer()
                                        Image(systemName: "checkmark")
                                            .foregroundColor(.black)
                                    }
                                }
                            }
                        }
                    } label: {
                        HStack {
                            Text("Kategorie")
                            Image(systemName: "chevron.down")
                        }
                        .padding(8)
                        .background(Color.gray.opacity(0.1))
                        .cornerRadius(8)
                        .foregroundColor(.primary)
                    }
                    
                    Menu {
                        Button(action: {
                            viewModel.selectedColors.removeAll()
                        }) {
                            HStack {
                                Text("All")
                                if viewModel.selectedColors.isEmpty {
                                    Spacer()
                                    Image(systemName: "checkmark")
                                        .foregroundColor(.black)
                                }
                            }
                        }
                        
                        ForEach(viewModel.availableColors, id: \.self) { color in
                            Button(action: {
                                viewModel.toggleColor(color)
                            }) {
                                HStack {
                                    Text(color)
                                    if viewModel.selectedColors.contains(color) {
                                        Spacer()
                                        Image(systemName: "checkmark")
                                            .foregroundColor(.black)
                                    }
                                }
                            }
                        }
                    } label: {
                        HStack {
                            Text("Farbe")
                            Image(systemName: "chevron.down")
                        }
                        .padding(8)
                        .background(Color.gray.opacity(0.1))
                        .cornerRadius(8)
                        .foregroundColor(.primary)
                    }
                    
                    Menu {
                        Button(action: {
                            viewModel.selectedGenders.removeAll()
                        }) {
                            HStack {
                                Text("All")
                                if viewModel.selectedGenders.isEmpty {
                                    Spacer()
                                    Image(systemName: "checkmark")
                                        .foregroundColor(.black)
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
                                            .foregroundColor(.black)
                                    }
                                }
                            }
                        }
                    } label: {
                        HStack {
                            Text("Geschlecht")
                            Image(systemName: "chevron.down")
                        }
                        .padding(8)
                        .background(Color.gray.opacity(0.1))
                        .cornerRadius(8)
                        .foregroundColor(.primary)
                    }
                    
                    // Remove "Clear All" button to prevent layout issues
                    /*
                    if !viewModel.selectedCategories.isEmpty || !viewModel.selectedColors.isEmpty || !viewModel.selectedGenders.isEmpty {
                        Button(action: { viewModel.clearFilters() }) {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundColor(.gray)
                        }
                    }
                    */
                    
                    Spacer()
                }
                .padding(.horizontal)
                .padding(.top, 8)
                .padding(.bottom, 4)

                // Use GeometryReader to pass the available space for the card area
                GeometryReader { cardSpace in
            ZStack {
                if viewModel.items.isEmpty {
                    VStack {
                        Image(systemName: "checkmark.circle")
                            .font(.system(size: 50))
                            .padding()
                        Text("You're all caught up!")
                            .font(.headline)
                        
                        Button("Start Over") {
                            viewModel.loadData() // Reload
                            history.removeAll()
                        }
                        .padding()
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .background(Color.white) // Ensure background is white to prevent transparency issues
                } else {
                            // Show only top 2 items
                    ForEach(Array(viewModel.items.prefix(2).reversed()), id: \.id) { item in
                        ScrollableCardView(item: item,
                                                   // Use cardSpace here, not the outer geometry
                                                   geometry: cardSpace, 
                                           onSwipeRight: {
                                               handleSwipe(item: item, direction: .right)
                                           },
                                           onSwipeLeft: {
                                               handleSwipe(item: item, direction: .left)
                                           },
                                           onDetailsViewed: {
                                               // View event is now handled in handleSwipeInteraction if swiped,
                                               // but if just viewed without swiping away?
                                               // recordInteraction(.details) is for expanding the sheet.
                                               // We can keep this for explicit "Details Viewed" event.
                                               viewModel.recordInteraction(item: item, type: .details)
                                           },
                                           onUndo: history.isEmpty ? nil : {
                                               undoSwipe()
                                           })
                                    .id(item.id)
                            }
                        }
                    }
                }
            }
        }
        .onAppear {
            if viewModel.items.isEmpty {
                viewModel.loadData()
            }
            startTime = Date()
        }
        .onChange(of: viewModel.items.first?.id) {
            startTime = Date()
        }
    }
    
    enum SwipeDirection { case right, left }
    
    private func handleSwipe(item: Product, direction: SwipeDirection) {
        let duration = Date().timeIntervalSince(startTime ?? Date())
        
        // Add to history before removing
        history.append(item)
        
        withAnimation {
            if direction == .right {
                viewModel.handleSwipeInteraction(item: item, direction: .right, duration: duration)
            } else {
                viewModel.handleSwipeInteraction(item: item, direction: .left, duration: duration)
            }
        }
    }
    
    private func undoSwipe() {
        guard let lastItem = history.popLast() else { return }
        
        // Notify ViewModel to reverse the learning
        viewModel.handleUndoInteraction(item: lastItem)
        
        withAnimation {
            // We need to add it back to VM items at index 0
            viewModel.items.insert(lastItem, at: 0)
        }
    }
}

struct ScrollableCardView: View {
    let item: Product
    let geometry: GeometryProxy
    let onSwipeRight: () -> Void
    let onSwipeLeft: () -> Void
    let onDetailsViewed: () -> Void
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
                    .onAppear {
                        onDetailsViewed()
                    }
                    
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
