import SwiftUI

struct PagingClothingDetailView: View {
    let items: [ClothingItem]
    @State var selectedIndex: Int
    @ObservedObject var viewModel: FeedViewModel
    
    var body: some View {
        TabView(selection: $selectedIndex) {
            ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                ClothingDetailView(item: item, onToggleFavorite: {
                    viewModel.toggleFavorite(item: item)
                })
                .tag(index)
            }
        }
        .tabViewStyle(PageTabViewStyle(indexDisplayMode: .never))
    }
}

