import SwiftUI

struct FavoritesView: View {
    @ObservedObject var viewModel: FeedViewModel
    
    @State private var selectedGroupID: UUID?
    @State private var showCreateGroup = false
    @State private var newGroupName = ""
    @State private var itemToAddToGroup: Product?
    
    @State private var refreshTrigger = UUID() // Local state to force list refresh
    
    let columns = [
        GridItem(.flexible()),
        GridItem(.flexible())
    ]
    
    var body: some View {
        NavigationView {
            VStack(spacing: 0) {
                // Groups Horizontal Scroll
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 12) {
                        // "All" Button
                        GroupCard(name: "All", isSelected: selectedGroupID == nil)
                            .onTapGesture { selectedGroupID = nil }
                        
                        // User Groups
                        ForEach(viewModel.groups) { group in
                            GroupCard(name: group.name, isSelected: selectedGroupID == group.id)
                                .onTapGesture { selectedGroupID = group.id }
                                .contextMenu {
                                    Button(role: .destructive) {
                                        viewModel.deleteGroup(id: group.id)
                                        if selectedGroupID == group.id { selectedGroupID = nil }
                                    } label: {
                                        Label("Delete Group", systemImage: "trash")
                                    }
                                }
                        }
                        
                        // Create Group Button
                        Button(action: { showCreateGroup = true }) {
                            VStack {
                                Image(systemName: "plus")
                                    .font(.title2)
                                    .foregroundColor(.gray)
                            }
                            .frame(width: 80, height: 100) // Card shape
                            .background(Color.gray.opacity(0.1))
                            .cornerRadius(12)
                        }
                    }
                    .padding()
                }
                .background(Color.white)
                
                // Filter Bar
                HStack {
                    Menu {
                        Button(action: {
                            viewModel.favSelectedCategories.removeAll()
                            viewModel.favoritesUpdateID = UUID()
                        }) {
                            HStack {
                                Text("All")
                                if viewModel.favSelectedCategories.isEmpty {
                                    Spacer()
                                    Image(systemName: "checkmark").foregroundColor(.black)
                                }
                            }
                        }
                        ForEach(viewModel.favAvailableCategories, id: \.self) { category in
                            Button(action: { viewModel.toggleFavCategory(category) }) {
                                HStack {
                                    Text(category)
                                    if viewModel.favSelectedCategories.contains(category) {
                                        Spacer()
                                        Image(systemName: "checkmark").foregroundColor(.black)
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
                            viewModel.favSelectedColors.removeAll()
                            viewModel.favoritesUpdateID = UUID()
                        }) {
                            HStack {
                                Text("All")
                                if viewModel.favSelectedColors.isEmpty {
                                    Spacer()
                                    Image(systemName: "checkmark").foregroundColor(.black)
                                }
                            }
                        }
                        ForEach(viewModel.favAvailableColors, id: \.self) { color in
                            Button(action: { viewModel.toggleFavColor(color) }) {
                                HStack {
                                    Text(color)
                                    if viewModel.favSelectedColors.contains(color) {
                                        Spacer()
                                        Image(systemName: "checkmark").foregroundColor(.black)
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
                            viewModel.favSelectedGenders.removeAll()
                            viewModel.favoritesUpdateID = UUID()
                        }) {
                            HStack {
                                Text("All")
                                if viewModel.favSelectedGenders.isEmpty {
                                    Spacer()
                                    Image(systemName: "checkmark").foregroundColor(.black)
                                }
                            }
                        }
                        ForEach(viewModel.favAvailableGenders, id: \.self) { gender in
                            Button(action: { viewModel.toggleFavGender(gender) }) {
                                HStack {
                                    Text(gender)
                                    if viewModel.favSelectedGenders.contains(gender) {
                                        Spacer()
                                        Image(systemName: "checkmark").foregroundColor(.black)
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
                    if !viewModel.favSelectedCategories.isEmpty || !viewModel.favSelectedColors.isEmpty || !viewModel.favSelectedGenders.isEmpty {
                        Button(action: { viewModel.clearFavFilters() }) {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundColor(.gray)
                        }
                    }
                    */
                    
                    Spacer()
                }
                .padding(.horizontal)
                .padding(.vertical, 8)
                
                Divider()
                
                // Items Grid
                ScrollView {
                    // We compute displayedItems directly in the body to ensure reactivity
                    let displayedItems = getDisplayedItems()
                    
                    if displayedItems.isEmpty {
                        VStack {
                            Spacer()
                            Image(systemName: "heart.slash")
                            .font(.system(size: 50))
                            .foregroundColor(.gray)
                            .padding()
                            Text(selectedGroupID == nil ? "No favorites yet" : "No items in this group")
                            .font(.headline)
                            .foregroundColor(.gray)
                            Spacer()
                        }
                        .frame(height: 300)
                    } else {
                        LazyVGrid(columns: columns, spacing: 16) {
                            ForEach(Array(displayedItems.enumerated()), id: \.element.id) { index, item in
                                NavigationLink(destination: PagingClothingDetailView(
                                    items: displayedItems,
                                    selectedIndex: index,
                                    viewModel: viewModel,
                                    groupID: selectedGroupID
                                )) {
                                    VStack(alignment: .leading) {
                                        // Image Thumbnail
                                        AsyncImage(url: item.imageLink) { phase in
                                            switch phase {
                                            case .empty:
                                                Color.gray.aspectRatio(0.8, contentMode: .fit).overlay(ProgressView())
                                            case .success(let image):
                                                image.resizable().aspectRatio(contentMode: .fit)
                                            case .failure:
                                                Color.gray.aspectRatio(0.8, contentMode: .fit).overlay(Image(systemName: "wifi.slash").foregroundColor(.white))
                                            @unknown default:
                                                EmptyView()
                                            }
                                        }
                                        .cornerRadius(10)
                                        
                                        Text(item.title)
                                            .font(.caption)
                                            .lineLimit(1)
                                        
                                        Text(item.formattedPrice)
                                            .font(.caption2)
                                            .fontWeight(.bold)
                                    }
                                    .foregroundColor(.primary)
                                }
                                .contextMenu {
                                    Button {
                                        itemToAddToGroup = item
                                    } label: {
                                        Label("Add to Group...", systemImage: "folder.badge.plus")
                                    }
                                    
                                    if let groupID = selectedGroupID {
                                        Button(role: .destructive) {
                                            viewModel.removeItemFromGroup(groupID: groupID, itemID: item.id)
                                        } label: {
                                            Label("Remove from this Group", systemImage: "folder.badge.minus")
                                        }
                                    }
                                    
                                    Button(role: .destructive) {
                                        withAnimation {
                                            viewModel.toggleFavorite(item: item)
                                        }
                                    } label: {
                                        Label("Remove from Favorites", systemImage: "trash")
                                    }
                                }
                            }
                        }
                        .padding()
                    }
                }
                .id(refreshTrigger) // Force redraw when trigger changes
                // ID trick to force redraw if needed, but usually ObservedObject handles it.
                // We can rely on viewModel changes.
            }
            .navigationTitle("Favorites")
            .navigationBarTitleDisplayMode(.inline) // Use inline title to save space at the top
            .onAppear {
                // Refresh list when returning from detail view
                refreshTrigger = UUID()
            }
            .onReceive(viewModel.$favoritesUpdateID) { _ in
                // Refresh list when data changes externally
                refreshTrigger = UUID()
            }
            // Removed .id() as it breaks navigation if changed while in detail view
            // .id(viewModel.favoritesUpdateID) 
            .alert("New Group", isPresented: $showCreateGroup) {
                TextField("Group Name", text: $newGroupName)
                Button("Create") {
                    if !newGroupName.isEmpty {
                        viewModel.createGroup(name: newGroupName)
                        newGroupName = ""
                    }
                }
                Button("Cancel", role: .cancel) {}
            }
            .sheet(item: $itemToAddToGroup) { item in
                AddToGroupView(item: item, viewModel: viewModel)
            }
        }
        .navigationViewStyle(.stack) // Ensures consistent layout
    }
    
    func getDisplayedItems() -> [Product] {
        // Hack to ensure body re-evaluates when favorites update
        let _ = viewModel.favoritesUpdateID
        
        var itemsToDisplay = viewModel.favoriteItems
        
        // 1. Apply Group Filter
        if let groupID = selectedGroupID {
            if let group = viewModel.groups.first(where: { $0.id == groupID }) {
                itemsToDisplay = itemsToDisplay.filter { group.itemIDs.contains($0.id) }
            }
        }
        
        // 2. Apply Category Filter
        if !viewModel.favSelectedCategories.isEmpty {
            itemsToDisplay = itemsToDisplay.filter { viewModel.favSelectedCategories.contains($0.category) }
        }
        
        // 3. Apply Color Filter
        if !viewModel.favSelectedColors.isEmpty {
            itemsToDisplay = itemsToDisplay.filter { viewModel.favSelectedColors.contains($0.color) }
        }
        
        // 4. Apply Gender Filter
        if !viewModel.favSelectedGenders.isEmpty {
            itemsToDisplay = itemsToDisplay.filter { viewModel.favSelectedGenders.contains($0.gender) }
        }
        
        return itemsToDisplay
    }
}

struct GroupCard: View {
    let name: String
    let isSelected: Bool
    
    var body: some View {
        VStack {
            Spacer()
            Text(name)
                .font(.headline)
                .foregroundColor(isSelected ? .white : .primary)
                .padding(8)
                .lineLimit(2)
                .multilineTextAlignment(.center)
            Spacer()
        }
        .frame(width: 80, height: 100)
        .background(isSelected ? Color.black : Color.gray.opacity(0.1))
        .cornerRadius(12)
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(Color.gray.opacity(0.2), lineWidth: 1)
        )
    }
}

struct AddToGroupView: View {
    let item: Product
    @ObservedObject var viewModel: FeedViewModel
    @Environment(\.presentationMode) var presentationMode
    
    var body: some View {
        NavigationView {
            List {
                ForEach(viewModel.groups) { group in
                    Button(action: {
                        viewModel.addItemToGroup(groupID: group.id, itemID: item.id)
                        presentationMode.wrappedValue.dismiss()
                    }) {
                        HStack {
                            Text(group.name)
                            Spacer()
                            if group.itemIDs.contains(item.id) {
                                Image(systemName: "checkmark")
                                    .foregroundColor(.blue)
                            }
                        }
                    }
                }
                
                if viewModel.groups.isEmpty {
                    Text("No groups created yet. Create one in Favorites.")
                        .foregroundColor(.gray)
                }
            }
            .navigationTitle("Add to Group")
            .navigationBarItems(trailing: Button("Done") {
                presentationMode.wrappedValue.dismiss()
            })
        }
    }
}

