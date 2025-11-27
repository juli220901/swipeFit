import SwiftUI

struct PagingClothingDetailView: View {
    @ObservedObject var viewModel: FeedViewModel
    
    // Local state to manage the list and deferred removal
    @State private var currentItems: [Product]
    @State private var selectedIndex: Int
    @State private var pendingRemovalIDs: Set<String> = []
    
    // Context to know how to filter updates
    let groupID: UUID?
    
    init(items: [Product], selectedIndex: Int, viewModel: FeedViewModel, groupID: UUID?) {
        _currentItems = State(initialValue: items)
        _selectedIndex = State(initialValue: selectedIndex)
        self.viewModel = viewModel
        self.groupID = groupID
    }
    
    var body: some View {
        TabView(selection: $selectedIndex) {
            ForEach(Array(currentItems.enumerated()), id: \.element.id) { index, item in
                ClothingDetailView(item: item, onToggleFavorite: {
                    toggleFavorite(item)
                })
                .tag(index)
            }
        }
        .tabViewStyle(PageTabViewStyle(indexDisplayMode: .never))
        .onChange(of: selectedIndex) {
            cleanupPendingRemovals(currentVisibleIndex: selectedIndex)
        }
    }
    
    private func toggleFavorite(_ item: Product) {
        // 1. Update Data Model
        viewModel.toggleFavorite(item: item)
        
        // 2. Check if item is still valid (e.g. is favorite)
        // Note: toggleFavorite already flipped the state in VM.
        // We check if it should be removed from THIS view based on group/favorites logic.
        
        let isStillValid = checkValidity(item: item)
        
        if !isStillValid {
            // Mark for removal
            pendingRemovalIDs.insert(item.id)
        } else {
            // If it became valid again (re-liked), remove from pending
            pendingRemovalIDs.remove(item.id)
        }
    }
    
    private func checkValidity(item: Product) -> Bool {
        // Check if it is a favorite
        // We need to look at the updated item in VM
        guard let updatedItem = viewModel.allItems.first(where: { $0.id == item.id }) else { return false }
        
        if !updatedItem.isFavorite { return false }
        
        // If we are in a specific group, check membership
        if let groupID = groupID {
            if let group = viewModel.groups.first(where: { $0.id == groupID }) {
                return group.itemIDs.contains(item.id)
            }
            return false
        }
        
        return true
    }
    
    private func cleanupPendingRemovals(currentVisibleIndex: Int) {
        guard !pendingRemovalIDs.isEmpty else { return }
        
        // Find the item that is currently visible to protect it
        let visibleItem = currentItems.indices.contains(currentVisibleIndex) ? currentItems[currentVisibleIndex] : nil
        
        // Remove all pending items EXCEPT the one we are looking at
        let newItems = currentItems.filter { item in
            if item.id == visibleItem?.id { return true } // Keep visible
            return !pendingRemovalIDs.contains(item.id)   // Remove others
        }
        
        // If items were removed, we need to adjust the selectedIndex to keep the user on the same item
        if let visibleItem = visibleItem, let newIndex = newItems.firstIndex(where: { $0.id == visibleItem.id }) {
            self.selectedIndex = newIndex
        }
        
        self.currentItems = newItems
        
        // Update pending set (remove those we just deleted, keep the visible one if it's still pending)
        if let visibleItem = visibleItem, pendingRemovalIDs.contains(visibleItem.id) {
            pendingRemovalIDs = [visibleItem.id]
        } else {
            pendingRemovalIDs = []
        }
    }
}
