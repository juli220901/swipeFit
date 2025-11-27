import SwiftUI
import Combine

class FeedViewModel: ObservableObject {
    // MARK: - Published Properties
    @Published var items: [Product] = [] // Visible Queue (max 5-10)
    @Published var isLoading = false
    @Published var stackID = UUID() // Force refresh
    @Published var favoritesUpdateID = UUID() // Force favorites UI refresh
    
    @Published var selectedCategories: Set<String> = [] { didSet { applyFilters() } }
    @Published var selectedColors: Set<String> = [] { didSet { applyFilters() } }
    @Published var selectedGenders: Set<String> = [] { didSet { applyFilters() } }
    
    // Independent filters for Favorites View
    @Published var favSelectedCategories: Set<String> = []
    @Published var favSelectedColors: Set<String> = []
    @Published var favSelectedGenders: Set<String> = []
    
    @Published var groups: [FavoriteGroup] = []
    
    // MARK: - Private Properties
    private var itemPool: [Product] = [] // Backlog
    private(set) var allItems: [Product] = [] // Master list (publicly readable)
    private var cancellables = Set<AnyCancellable>()
    
    // Constants
    private let visibleQueueSize = 5
    private let candidateSampleSize = 50
    private let preferencesKey = "user_preferences_v2"
    private let favoritesKey = "saved_favorites_ids_v3"
    private let groupsKey = "saved_favorite_groups"
    
    // MARK: - User Preferences & Scoring
    struct UserPreferences: Codable {
        var categoryWeights: [String: Double] = [:]
        var brandWeights: [String: Double] = [:]
        var colorWeights: [String: Double] = [:]
        var genderWeights: [String: Double] = [:]
        var materialWeights: [String: Double] = [:]
        var occasionWeights: [String: Double] = [:]
        
        // Track recent dislikes to prevent clumping and enforce banishment
        var recentDislikes: [String: Int] = [:] // Key: Category, Value: Streak count
    }
    
    @Published var preferences = UserPreferences() // Made public for Debug View
    @Published var debugLastAction: String = "Ready" // For Debug View
    
    enum InteractionType {
        case like
        case unlike // New: Removing a favorite
        case dislike
        case view(duration: TimeInterval)
        case details
    }
    
    // MARK: - Initialization
    init() {
        loadPreferences()
        loadGroups()
        loadData()
    }
    
    func loadData() {
        isLoading = true
        
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            // Load from LocalData and convert to Product
            let rawItems = LocalData.items
            let products = rawItems.map { Product(from: $0) }
            
            // Load favorites
            let savedFavorites = UserDefaults.standard.stringArray(forKey: self?.favoritesKey ?? "") ?? []
            
            var processedProducts = products
            for i in 0..<processedProducts.count {
                if savedFavorites.contains(processedProducts[i].id) {
                    processedProducts[i].isFavorite = true
                }
            }
            
        DispatchQueue.main.async {
                // Shuffle once for static random order, but no adaptive sorting later
                self?.allItems = processedProducts.shuffled()
                self?.applyFilters() // This initializes itemPool and fills feed
                self?.isLoading = false
            }
        }
    }
    
    // MARK: - Filtering
    
    // Feed Filters Helpers
    var availableCategories: [String] {
        Array(Set(allItems.map { $0.category })).sorted()
    }
    
    var availableColors: [String] {
        Array(Set(allItems.map { $0.color })).sorted()
    }
    
    var availableGenders: [String] {
        Array(Set(allItems.map { $0.gender })).sorted()
    }
    
    // Favorites Filters Helpers (based on favoriteItems only)
    var favAvailableCategories: [String] {
        Array(Set(favoriteItems.map { $0.category })).sorted()
    }
    
    var favAvailableColors: [String] {
        Array(Set(favoriteItems.map { $0.color })).sorted()
    }
    
    var favAvailableGenders: [String] {
        Array(Set(favoriteItems.map { $0.gender })).sorted()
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
        
        // Reset the pool and feed to reflect new filters
        // Static order: simply shuffle once or keep filtered order
        // Exclude favorites from the pool so they don't appear in the feed
        self.itemPool = filtered.filter { !$0.isFavorite }.shuffled()
        self.items = []
        self.stackID = UUID() // Force UI refresh
        self.refillFeed()
    }
    
    func toggleCategory(_ category: String) {
        if selectedCategories.contains(category) { selectedCategories.remove(category) }
        else { selectedCategories.insert(category) }
    }
    
    func toggleColor(_ color: String) {
        if selectedColors.contains(color) { selectedColors.remove(color) }
        else { selectedColors.insert(color) }
    }
    
    func toggleGender(_ gender: String) {
        if selectedGenders.contains(gender) { selectedGenders.remove(gender) }
        else { selectedGenders.insert(gender) }
    }
    
    func clearFilters() {
        selectedCategories.removeAll()
        selectedColors.removeAll()
        selectedGenders.removeAll()
    }
    
    // Favorites Filter Logic
    func toggleFavCategory(_ category: String) {
        if favSelectedCategories.contains(category) { favSelectedCategories.remove(category) }
        else { favSelectedCategories.insert(category) }
        favoritesUpdateID = UUID() // Force UI update
    }
    
    func toggleFavColor(_ color: String) {
        if favSelectedColors.contains(color) { favSelectedColors.remove(color) }
        else { favSelectedColors.insert(color) }
        favoritesUpdateID = UUID() // Force UI update
    }
    
    func toggleFavGender(_ gender: String) {
        if favSelectedGenders.contains(gender) { favSelectedGenders.remove(gender) }
        else { favSelectedGenders.insert(gender) }
        favoritesUpdateID = UUID() // Force UI update
    }
    
    func clearFavFilters() {
        favSelectedCategories.removeAll()
        favSelectedColors.removeAll()
        favSelectedGenders.removeAll()
        favoritesUpdateID = UUID() // Force UI update
    }
    
    // MARK: - Feed Generation (Static / Random)
    
    /// Pulls the next item from the backlog to the visible queue (Simple FIFO/Random)
    func appendNextItem() {
        // Ensure we don't add favorites if they slipped in
        while !itemPool.isEmpty {
            let itemToAdd = itemPool.removeFirst()
            if !itemToAdd.isFavorite {
                items.append(itemToAdd)
                return
            }
        }
    }
    
    private func refillFeed() {
        // Fill up to visibleQueueSize initially
        for _ in 0..<visibleQueueSize {
            appendNextItem()
        }
    }
    
    // MARK: - Interaction Handling
    
    /// Unified handler for Swipe Interactions
    func handleSwipeInteraction(item: Product, direction: SwipeDirection, duration: TimeInterval) {
        // No decay, no scoring updates. Just logic for favorites and queue management.
        
        if direction == .right {
            debugLastAction = "LIKE: \(item.category) (Static)"
            
            // Mark favorite logic
        if let index = allItems.firstIndex(where: { $0.id == item.id }) {
            allItems[index].isFavorite = true
            saveFavorites()
        }
        
        } else {
            debugLastAction = "DISLIKE: \(item.category) (Static)"
        }
        
        if duration > 3.0 {
            debugLastAction += " + VIEW (>3s)"
        }
        
        // Update Queue
        removeFromQueue(item: item)
        appendNextItem()
    }

    // Legacy methods
    func swipeRight(item: Product) {
        handleSwipeInteraction(item: item, direction: .right, duration: 0)
    }
    
    func swipeLeft(item: Product) {
        handleSwipeInteraction(item: item, direction: .left, duration: 0)
    }
    
    enum SwipeDirection { case right, left }
    
    private func removeFromQueue(item: Product) {
        if let index = items.firstIndex(where: { $0.id == item.id }) {
            items.remove(at: index)
        }
    }
    
    func toggleFavorite(item: Product) {
        if let index = allItems.firstIndex(where: { $0.id == item.id }) {
            allItems[index].isFavorite.toggle()
            if allItems[index].isFavorite {
                recordInteraction(item: item, type: .like)
            }
        }
        if let index = items.firstIndex(where: { $0.id == item.id }) {
            items[index].isFavorite.toggle()
        }
        saveFavorites()
        favoritesUpdateID = UUID()
        objectWillChange.send()
    }
    
    private func saveFavorites() {
        let favoriteIDs = allItems.filter { $0.isFavorite }.map { $0.id }
        UserDefaults.standard.set(favoriteIDs, forKey: favoritesKey)
    }
    
    var favoriteItems: [Product] {
        return allItems.filter { $0.isFavorite }
    }
    
    // Legacy recordInteraction (Simplified)
    func recordInteraction(item: Product, type: InteractionType) {
        // No scoring, just logging for debug
        switch type {
        case .like:
            debugLastAction = "LIKE (Tap): \(item.category)"
        case .unlike:
            debugLastAction = "UNLIKE: \(item.category)"
        case .dislike:
            debugLastAction = "DISLIKE (Tap): \(item.category)"
        case .view(let duration):
            if duration > 3.0 {
                debugLastAction = "VIEW (>3s): \(item.category)"
            }
        case .details:
            debugLastAction = "DETAILS: \(item.category)"
        }
    }
    
    func resetAlgorithm() {
        // Reset only clears debug state and reloads data
        debugLastAction = "Reset (Static Mode)"
        
        // Force UI update
        favoritesUpdateID = UUID()
        objectWillChange.send()
        
        clearFilters()
        loadData()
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
    
    // MARK: - Persistence
    
    private func savePreferences() {
        if let encoded = try? JSONEncoder().encode(preferences) {
            UserDefaults.standard.set(encoded, forKey: preferencesKey)
        }
    }
    
    private func loadPreferences() {
        if let data = UserDefaults.standard.data(forKey: preferencesKey),
           let decoded = try? JSONDecoder().decode(UserPreferences.self, from: data) {
            preferences = decoded
        }
    }
}
