import SwiftUI
import Combine

class FeedViewModel: ObservableObject {
    @Published var items: [ClothingItem] = []
    @Published var stackID = UUID() // Unique ID to force stack reset when list changes
    @Published var groups: [FavoriteGroup] = [] // Groups
    @Published var isLoading = false
    
    // Filtering
    private var allItems: [ClothingItem] = []
    
    @Published var selectedCategories: Set<String> = [] { didSet { applyFilters() } }
    @Published var selectedColors: Set<String> = [] { didSet { applyFilters() } }
    @Published var selectedGenders: Set<String> = [] { didSet { applyFilters() } }
    
    var availableCategories: [String] {
        Array(Set(allItems.map { $0.category })).sorted()
    }
    
    var availableColors: [String] {
        Array(Set(allItems.map { $0.color })).sorted()
    }
    
    var availableGenders: [String] {
        Array(Set(allItems.map { $0.gender })).sorted()
    }
    
    private let favoritesKey = "saved_favorites_ids_v3" // Strings
    private let groupsKey = "saved_favorite_groups"
    private var cancellables = Set<AnyCancellable>()
    
    init() {
        // Ensure data is loaded immediately
        loadData()
        loadGroups()
    }
    
    func loadData() {
        // Use embedded local data from LocalData.swift
        let localItems = LocalData.items
        
        // Ensure UI updates on main thread
        DispatchQueue.main.async {
             self.handleLoadedItems(localItems.shuffled())
        }
    }
    
    func fetchProducts() {
        // Fetch Men's Clothing
        guard let url = URL(string: "https://fakestoreapi.com/products/category/men's%20clothing") else { return }
        
        isLoading = true
        
        URLSession.shared.dataTaskPublisher(for: url)
            .map { $0.data }
            .decode(type: [ClothingItem].self, decoder: JSONDecoder())
            .receive(on: DispatchQueue.main)
            .sink(receiveCompletion: { [weak self] completion in
                self?.isLoading = false
                if case .failure(let error) = completion {
                    print("Error fetching data: \(error)")
                    // Fallback to dummy data if network fails
                    self?.handleLoadedItems(MockData.items)
                }
            }, receiveValue: { [weak self] returnedItems in
                self?.handleLoadedItems(returnedItems)
            })
            .store(in: &cancellables)
    }
    
    private func handleLoadedItems(_ loadedItems: [ClothingItem]) {
        var processedItems = loadedItems
        let savedFavorites = getSavedFavorites()
        
        for i in 0..<processedItems.count {
            if savedFavorites.contains(processedItems[i].id) {
                processedItems[i].isFavorite = true
            }
        }
        
        self.allItems = processedItems
        applyFilters()
    }
    
    private func applyFilters() {
        var filtered = allItems
        
        if !selectedCategories.isEmpty {
            filtered = filtered.filter { selectedCategories.contains($0.category) }
        }
        
        if !selectedColors.isEmpty {
            filtered = filtered.filter { selectedColors.contains($0.color) }
        }
        
        if !selectedGenders.isEmpty {
            filtered = filtered.filter { selectedGenders.contains($0.gender) }
        }
        
        self.items = filtered
        self.stackID = UUID()
    }
    
    func clearFilters() {
        selectedCategories.removeAll()
        selectedColors.removeAll()
        selectedGenders.removeAll()
    }
    
    func toggleCategory(_ category: String) {
        if selectedCategories.contains(category) {
            selectedCategories.remove(category)
        } else {
            selectedCategories.insert(category)
        }
    }
    
    func toggleColor(_ color: String) {
        if selectedColors.contains(color) {
            selectedColors.remove(color)
        } else {
            selectedColors.insert(color)
        }
    }
    
    func toggleGender(_ gender: String) {
        if selectedGenders.contains(gender) {
            selectedGenders.remove(gender)
        } else {
            selectedGenders.insert(gender)
        }
    }
    
    func toggleFavorite(item: ClothingItem) {
        if let index = items.firstIndex(where: { $0.id == item.id }) {
            items[index].isFavorite.toggle()
            saveFavorites()
        }
    }
    
    func swipeRight(item: ClothingItem) {
        if let index = items.firstIndex(where: { $0.id == item.id }) {
            items[index].isFavorite = true
            saveFavorites()
        }
    }
    
    func swipeLeft(item: ClothingItem) {
        if let index = items.firstIndex(where: { $0.id == item.id }) {
            items[index].isFavorite = false
            saveFavorites()
        }
    }
    
    private func saveFavorites() {
        let favoriteIDs = items.filter { $0.isFavorite }.map { $0.id }
        UserDefaults.standard.set(favoriteIDs, forKey: favoritesKey)
    }
    
    private func getSavedFavorites() -> [String] {
        return UserDefaults.standard.stringArray(forKey: favoritesKey) ?? []
    }
    
    var favoriteItems: [ClothingItem] {
        return items.filter { $0.isFavorite }
    }
    
    // MARK: - Group Logic
    
    func createGroup(name: String) {
        let newGroup = FavoriteGroup(name: name)
        groups.append(newGroup)
        saveGroups()
    }
    
    func deleteGroup(id: UUID) {
        groups.removeAll { $0.id == id }
        saveGroups()
    }
    
    func addItemToGroup(groupID: UUID, itemID: String) {
        if let index = groups.firstIndex(where: { $0.id == groupID }) {
            if !groups[index].itemIDs.contains(itemID) {
                groups[index].itemIDs.append(itemID)
                saveGroups()
            }
        }
    }
    
    func removeItemFromGroup(groupID: UUID, itemID: String) {
        if let index = groups.firstIndex(where: { $0.id == groupID }) {
            groups[index].itemIDs.removeAll { $0 == itemID }
            saveGroups()
        }
    }
    
    private func saveGroups() {
        if let encoded = try? JSONEncoder().encode(groups) {
            UserDefaults.standard.set(encoded, forKey: groupsKey)
        }
    }
    
    private func loadGroups() {
        if let data = UserDefaults.standard.data(forKey: groupsKey),
           let decoded = try? JSONDecoder().decode([FavoriteGroup].self, from: data) {
            groups = decoded
        }
    }
}
