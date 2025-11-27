import SwiftUI
import Combine

class FeedViewModel: ObservableObject {
    @Published var items: [ClothingItem] = []
    @Published var stackID = UUID() // Unique ID to force stack reset when list changes
    @Published var groups: [FavoriteGroup] = [] // Groups
    @Published var isLoading = false
    
    // Filtering
    private var allItems: [ClothingItem] = []
    
    // Optimized Feed Loading
    private var itemPool: [ClothingItem] = [] // Items waiting to be shown
    private let minimumFeedSize = 5 // Keep this many items in the visible feed
    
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
    private let preferencesKey = "user_preferences_v1"
    private var cancellables = Set<AnyCancellable>()
    
    // MARK: - Recommendation Engine
    
    struct UserPreferences: Codable {
        var categoryWeights: [String: Double] = [:]
        var colorWeights: [String: Double] = [:]
        var genderWeights: [String: Double] = [:]
        var brandWeights: [String: Double] = [:]
        // Track recent dislikes to prevent clumping
        var recentDislikes: [String: Int] = [:] 
    }
    
    enum InteractionType {
        case like
        case unlike // New case for removing a like
        case dislike
        case view
        case details
    }
    
    @Published private var preferences = UserPreferences()
    
    init() {
        // Ensure data is loaded immediately
        loadData()
        loadGroups()
        loadPreferences()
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
        
        // Exclude favorites
        filtered = filtered.filter { !$0.isFavorite }
        
        if !selectedCategories.isEmpty {
            filtered = filtered.filter { selectedCategories.contains($0.category) }
        }
        
        if !selectedColors.isEmpty {
            filtered = filtered.filter { selectedColors.contains($0.color) }
        }
        
        if !selectedGenders.isEmpty {
            filtered = filtered.filter { selectedGenders.contains($0.gender) }
        }
        
        // Split into visible items and pool
        self.itemPool = filtered.shuffled() // Initial random shuffle for pool
        self.items = []
        self.stackID = UUID()
        
        // Initial load of the feed
        refillFeed()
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
        if let index = allItems.firstIndex(where: { $0.id == item.id }) {
            allItems[index].isFavorite.toggle()
            saveFavorites()
            applyFilters()
            
            if allItems[index].isFavorite {
                recordInteraction(item: item, type: .like)
            } else {
                recordInteraction(item: item, type: .unlike)
            }
        }
    }
    
    func swipeRight(item: ClothingItem) {
        // Record interaction first
        recordInteraction(item: item, type: .like)
        
        if let index = allItems.firstIndex(where: { $0.id == item.id }) {
            allItems[index].isFavorite = true
            saveFavorites()
        }
        
        // Remove from current stack
        if let index = items.firstIndex(where: { $0.id == item.id }) {
            items.remove(at: index)
        }
    }
    
    func swipeLeft(item: ClothingItem) {
        // Record interaction
        recordInteraction(item: item, type: .dislike)
        
        if let index = allItems.firstIndex(where: { $0.id == item.id }) {
            allItems[index].isFavorite = false
            saveFavorites()
        }
        
        // Remove from current stack
        if let index = items.firstIndex(where: { $0.id == item.id }) {
            items.remove(at: index)
        }
    }
    
    private func saveFavorites() {
        let favoriteIDs = allItems.filter { $0.isFavorite }.map { $0.id }
        UserDefaults.standard.set(favoriteIDs, forKey: favoritesKey)
    }
    
    private func getSavedFavorites() -> [String] {
        return UserDefaults.standard.stringArray(forKey: favoritesKey) ?? []
    }
    
    var favoriteItems: [ClothingItem] {
        return allItems.filter { $0.isFavorite }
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
    
    // MARK: - Adaptive Algorithm
    
    private func loadPreferences() {
        if let data = UserDefaults.standard.data(forKey: preferencesKey),
           let decoded = try? JSONDecoder().decode(UserPreferences.self, from: data) {
            preferences = decoded
        }
    }
    
    private func savePreferences() {
        if let encoded = try? JSONEncoder().encode(preferences) {
            UserDefaults.standard.set(encoded, forKey: preferencesKey)
        }
    }
    
    func recordInteraction(item: ClothingItem, type: InteractionType, duration: TimeInterval = 0) {
        var scoreDelta: Double = 0
        
        // Decay existing weights slightly to ensure freshness and prevent "filter bubbles"
        decayWeights()
        
        switch type {
        case .like:
            scoreDelta = 5.0
            // Reset dislike streak for this category if liked
            preferences.recentDislikes[item.category] = 0
        case .unlike:
            scoreDelta = -1.0 // Slightly negative when unliking
        case .dislike:
            scoreDelta = -2.0
            // Increment dislike streak
            let currentStreak = preferences.recentDislikes[item.category] ?? 0
            preferences.recentDislikes[item.category] = currentStreak + 1
        case .details:
            scoreDelta = 3.0
            preferences.recentDislikes[item.category] = 0 // Interest shown
        case .view:
            if duration > 3.0 {
                scoreDelta = 1.0
            } else {
                return // Ignore short views
            }
        }
        
        // Update weights
        updateWeight(dict: &preferences.categoryWeights, key: item.category, delta: scoreDelta)
        updateWeight(dict: &preferences.colorWeights, key: item.color, delta: scoreDelta)
        updateWeight(dict: &preferences.genderWeights, key: item.gender, delta: scoreDelta)
        updateWeight(dict: &preferences.brandWeights, key: item.brand, delta: scoreDelta)
        
        savePreferences()
        
        // Re-rank items if significant interaction (like/unlike/dislike/details)
        if type == .like || type == .unlike || type == .dislike || type == .details {
            // Do NOT rebuild the whole feed. Just ensure the next item is good.
            appendNextItem()
        }
    }
    
    private func decayWeights() {
        let decayFactor = 0.98
        
        preferences.categoryWeights = preferences.categoryWeights.mapValues { $0 * decayFactor }
        preferences.colorWeights = preferences.colorWeights.mapValues { $0 * decayFactor }
        preferences.genderWeights = preferences.genderWeights.mapValues { $0 * decayFactor }
        preferences.brandWeights = preferences.brandWeights.mapValues { $0 * decayFactor }
    }
    
    private func updateWeight(dict: inout [String: Double], key: String, delta: Double) {
        let current = dict[key] ?? 0.0
        dict[key] = current + delta
    }
    
    private func calculateScore(for item: ClothingItem) -> Double {
        var score: Double = 0
        
        score += preferences.categoryWeights[item.category] ?? 0
        score += preferences.colorWeights[item.color] ?? 0
        score += preferences.genderWeights[item.gender] ?? 0
        score += preferences.brandWeights[item.brand] ?? 0
        
        // Increased random noise to avoid bubbles and keep it fresh (0 to 10 points)
        score += Double.random(in: 0...10)
        
        return score
    }

    // Optimized: Only picks ONE item from the pool and adds it to the feed
    private func appendNextItem() {
        guard !itemPool.isEmpty else { return }
        
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self = self else { return }
            
            // We want to pick an item that maximizes the score but also respects diversity
            // Simplified approach: Score a subset of the pool (e.g. 20 items) to keep it fast
            // and pick the best one.
            
            let candidateCount = min(self.itemPool.count, 50) // Look at next 50 items
            let candidates = Array(self.itemPool.prefix(candidateCount))
            
            // Calculate scores for these candidates
            let scoredCandidates = candidates.map { item in
                (item, self.calculateScore(for: item))
            }
            
            // Pick weighted random from the top scoring ones (top 5) to keep it fresh
            // OR use the Diversity Bucketing logic here on a small scale?
            // Let's use the Weighted Category selection logic but just for the NEXT item.
            
            // Group candidates by category
            var categoryBuckets: [String: [ClothingItem]] = [:]
            for item in candidates {
                categoryBuckets[item.category, default: []].append(item)
            }
            
            // Pick a category based on current weights + penalties
            // Try to avoid the category of the LAST item in the visible feed
            let lastCategory = self.items.last?.category
            let availableCategories = Array(categoryBuckets.keys)
            let filteredCategories = availableCategories.filter { $0 != lastCategory }
            let poolToPickFrom = filteredCategories.isEmpty ? availableCategories : filteredCategories
            
            var selectedItem: ClothingItem?
            
            if let bestCategory = self.pickWeightedCategory(from: poolToPickFrom) {
                if let itemsInBucket = categoryBuckets[bestCategory], !itemsInBucket.isEmpty {
                    selectedItem = itemsInBucket.randomElement()
                }
            }
            
            // Fallback: Just pick best score
            if selectedItem == nil {
                selectedItem = scoredCandidates.sorted(by: { $0.1 > $1.1 }).first?.0
            }
            
            guard let itemToMove = selectedItem else { return }
            
            DispatchQueue.main.async {
                // Move item from pool to feed
                if let poolIndex = self.itemPool.firstIndex(where: { $0.id == itemToMove.id }) {
                    self.itemPool.remove(at: poolIndex)
                    self.items.append(itemToMove)
                }
            }
        }
    }
    
    // Fill the feed initially until it has minimumFeedSize items
    private func refillFeed() {
        // Just fill it up initially using the diverse generator logic but applied to the pool
        // Actually, we can just call appendNextItem multiple times?
        // No, appendNextItem is async. Let's do a synchronous initial load.
        
        generateDiverseFeed(limit: minimumFeedSize)
    }
    
    // Renamed and modified to just fill the feed from pool up to a limit
    func generateDiverseFeed(limit: Int = 1000) {
        guard !itemPool.isEmpty else { return }
        
        // Take everything from itemPool temporarily to sort it
        let poolItems = itemPool
        itemPool.removeAll()
        
        // 1. Group items by category (Bucketing)
        var categoryBuckets: [String: [ClothingItem]] = [:]
        for item in poolItems {
            categoryBuckets[item.category, default: []].append(item)
        }
        
        // 2. Shuffle each bucket individually
        for (category, items) in categoryBuckets {
            categoryBuckets[category] = items.shuffled()
        }
        
        var newFeed: [ClothingItem] = []
        var lastCategory: String? = items.last?.category
        
        // 3. Weighted Selection Loop
        var availableCategories = Array(categoryBuckets.keys)
        
        while !availableCategories.isEmpty && newFeed.count < limit {
            let candidates = availableCategories.filter { $0 != lastCategory }
            let pool = candidates.isEmpty ? availableCategories : candidates
            
            if let selectedCategory = pickWeightedCategory(from: pool) {
                if var itemsInBucket = categoryBuckets[selectedCategory], !itemsInBucket.isEmpty {
                    let item = itemsInBucket.removeFirst()
                    newFeed.append(item)
                    lastCategory = selectedCategory
                    categoryBuckets[selectedCategory] = itemsInBucket
                    
                    if itemsInBucket.isEmpty {
                        categoryBuckets.removeValue(forKey: selectedCategory)
                        availableCategories.removeAll { $0 == selectedCategory }
                    }
                }
            } else {
                break
            }
        }
        
        // Put remaining items back into pool
        for (_, remainingItems) in categoryBuckets {
            itemPool.append(contentsOf: remainingItems)
        }
        // Shuffle pool just in case
        itemPool.shuffle()
        
        // Add new feed to items
        self.items.append(contentsOf: newFeed)
    }
    
    // Helper for Weighted Random Selection
    private func pickWeightedCategory(from categories: [String]) -> String? {
        // Calculate total weight
        let weights = categories.map { category -> (String, Double) in
            var baseWeight = preferences.categoryWeights[category] ?? 0.0
            
            // Apply massive penalty if in dislike streak
            let streak = preferences.recentDislikes[category] ?? 0
            if streak >= 3 {
                baseWeight -= 50.0 // Banishment
            } else if streak > 0 {
                baseWeight -= Double(streak) * 5.0 // Progressive penalty
            }
            
            // Normalize: Ensure weight is at least 0.1 to give everything a small chance (SoftMax-ish)
            // Shift scores up so min is positive
            return (category, baseWeight)
        }
        
        // Find minimum weight to shift everything to positive
        let minWeight = weights.map { $0.1 }.min() ?? 0.0
        let shift = abs(minWeight) + 1.0 // Ensure > 0
        
        let positiveWeights = weights.map { ($0.0, $0.1 + shift) }
        let totalWeight = positiveWeights.map { $0.1 }.reduce(0, +)
        
        let randomValue = Double.random(in: 0..<totalWeight)
        var cumulativeWeight = 0.0
        
        for (category, weight) in positiveWeights {
            cumulativeWeight += weight
            if randomValue < cumulativeWeight {
                return category
            }
        }
        
        return categories.first // Fallback
    }
    
    // Deprecated: Old strict sort
    func reorderItems() {
        generateDiverseFeed()
    }
    
    func resetAlgorithm() {
        preferences = UserPreferences()
        savePreferences()
        
        // Reset pool
        itemPool = allItems.shuffled()
        items = []
        refillFeed()
    }
}
