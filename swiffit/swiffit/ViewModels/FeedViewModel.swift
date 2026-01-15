import SwiftUI
import Combine
import FirebaseFirestore
import FirebaseAuth

class FeedViewModel: ObservableObject {
    // MARK: - Published Properties
    @Published var items: [Product] = [] // Visible Queue (max 5-10)
    @Published var isLoading = false
    @Published var stackID = UUID() // Force refresh
    @Published var favoritesUpdateID = UUID() // Force favorites UI refresh
    
    @Published var selectedCategories: Set<String> = [] { didSet { applyFilters() } }
    @Published var selectedColors: Set<String> = [] { didSet { applyFilters() } }
    @Published var selectedGenders: Set<String> = [] { didSet { 
        applyFilters() 
        // Sync gender change remotely
        syncRemoteData(userId: AuthManager.shared.currentUser?.uid)
    } }
    
    // Independent filters for Favorites View
    @Published var favSelectedCategories: Set<String> = []
    @Published var favSelectedColors: Set<String> = []
    @Published var favSelectedGenders: Set<String> = []
    
    @Published var groups: [FavoriteGroup] = []
    
    // MARK: - Recommendation State
    @Published var userEmbedding: [Double] = []
    @Published var excludedItemIds: Set<String> = []
    @Published var seenItemIds: Set<String> = []
    
    // Current Card State
    var currentCardStartTime: Date?
    var currentCardDetailsExpanded: Bool = false
    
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
    private let userProfileKey = "user_profile_vector_v1"
    private let excludedItemsKey = "user_excluded_items_v1"
    
    // MARK: - User Preferences & Scoring
    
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
        // Sync Logic
        setupAuthListeners()
        
        loadPreferences()
        loadGroups()
        loadUserProfile()
        loadData()
    }
    
    private func setupAuthListeners() {
        // Listen to Auth changes to reload data for specific user
        AuthManager.shared.$currentUser
            .receive(on: RunLoop.main)
            .sink { [weak self] user in
                if let user = user {
                    // Logged In: Fetch Remote Data
                    Task {
                        await self?.fetchRemoteUserData(userId: user.uid)
                    }
                } else {
                    // Logged Out: Reset to clean slate
                    self?.resetAlgorithm()
                }
            }
            .store(in: &cancellables)
    }
    
    func loadData() {
        if isLoading { return }
        isLoading = true
        
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            // Load from DataService (JSON Bundle) instead of huge static struct
            let rawItems = DataService.shared.loadProducts()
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
                // isLoading will be set to false inside refillFeed's completion if needed, 
                // or we can keep it here but we need to ensure items are actually being fetched.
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
            // Always include Unisex items + selected genders
            filtered = filtered.filter { 
                selectedGenders.contains($0.gender) || $0.gender.localizedCaseInsensitiveContains("Unisex")
            }
        }
        
        // Reset the pool and feed to reflect new filters
        // Static order: simply shuffle once or keep filtered order
        // Exclude favorites from the pool so they don't appear in the feed
        self.itemPool = filtered.filter { !$0.isFavorite }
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
    
    func clearFiltersExceptGender() {
        selectedCategories.removeAll()
        selectedColors.removeAll()
        // Geschlecht wird nicht zurückgesetzt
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
    
    // MARK: - Feed Generation (Bucket Strategy)
    
    /// Checks if feed needs refilling and generates a new bucket
    private func refillFeed() {
        // Prefetch Trigger: If we have fewer than 5 items left
        guard items.count < 5 else { return }
        
        // If we have no items at all, we are definitely loading
        if items.isEmpty {
            isLoading = true
        }
        
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self = self else { return }
            
            // Avoid suggesting items currently in the queue
            let currentQueueIds = Set(self.items.map { $0.id })
            
            // Also include items that are already favorited in the seen list to prevent them from reappearing
            let favoriteIds = Set(self.favoriteItems.map { $0.id })
            
            let effectivelySeenIds = self.seenItemIds.union(currentQueueIds).union(favoriteIds)
            
            // Generate Bucket
            let newBucket = RecommendationService.shared.generateBucket(
                userProfile: self.userEmbedding,
                allItems: self.itemPool, // Use filtered candidates
                preferences: self.preferences,
                excludedIds: self.excludedItemIds,
                seenIds: effectivelySeenIds,
                bucketSize: 10
            )
            
            DispatchQueue.main.async {
                // Append unique items
                var addedAny = false
                for item in newBucket {
                    if !currentQueueIds.contains(item.id) {
                        self.items.append(item)
                        addedAny = true
                    }
                }
                
                self.isLoading = false
                
                // If we still have no items and we didn't add any, we are caught up
                // (or there was an error, but generateBucket usually returns something if pool is not empty)
                if self.items.isEmpty {
                    print("⚠️ refillFeed: No items found even after generating bucket. itemPool size: \(self.itemPool.count)")
                }
            }
        }
    }
    
    /// Called after swipe to maintain infinite scroll
    func checkAndRefill() {
        refillFeed()
    }
    
    // MARK: - Attribute Learning
    
    private func updateAttributePreferences(item: Product, weight: Double) {
        // Only learn from significant interactions (positive or negative)
        guard abs(weight) > 0.1 else { return }
        
        let learningRate = 0.1
        let decay = 0.99
        
        // Helper to update a weight dictionary
        func updateWeights(_ weights: inout [String: Double], key: String) {
            let oldWeight = weights[key] ?? 0.0
            // Decay existing weight
            let decayed = oldWeight * decay
            // Add new signal
            let change = weight * learningRate
            weights[key] = decayed + change
        }
        
        // 1. Material
        // Parse materials from the item string (comma separated or single)
        let materials = item.material.components(separatedBy: CharacterSet(charactersIn: ",/")).map { $0.trimmingCharacters(in: .whitespaces) }
        for mat in materials where !mat.isEmpty {
            updateWeights(&preferences.materialWeights, key: mat)
        }
        
        // 2. Occasion (Inferred from Description)
        // We use the helper struct to parse occasions
        for occasion in item.occasionTags {
            updateWeights(&preferences.occasionWeights, key: occasion.rawValue)
        }
        
        // 3. Brand
        if !item.brand.isEmpty {
            updateWeights(&preferences.brandWeights, key: item.brand)
        }
        
        // 4. Category
        if !item.category.isEmpty {
            updateWeights(&preferences.categoryWeights, key: item.category)
        }
        
        savePreferences()
    }
    
    // MARK: - Interaction Handling
    
    /// Handle Undo Action
    func handleUndoInteraction(item: Product) {
        print("↩️ UNDO ACTION on '\(item.title)'")
        
        // 1. Construct Undo Event
        let event = InteractionEvent(
            item: item,
            action: .undo,
            duration: 0,
            detailsExpanded: false
        )
        
        // 2. Calculate Weight (Should be negative strong)
        let weight = RecommendationService.shared.calculateInteractionWeight(event: event)
        debugLastAction = "UNDO (w: \(weight))"
        
        // 3. Update User Profile (Reverse the previous learning)
        if !item.embedding.isEmpty {
            userEmbedding = RecommendationService.shared.updateUserProfile(
                userVector: userEmbedding,
                itemVector: item.embedding,
                weight: weight
            )
        }
        
        // 4. Remove from seen history so it can be learned again correctly
        seenItemIds.remove(item.id)
        
        // 5. If it was liked/favorited, remove it
        if let index = allItems.firstIndex(where: { $0.id == item.id }) {
            if allItems[index].isFavorite {
                allItems[index].isFavorite = false
                saveFavorites()
            }
        }
        
        // 6. If it was excluded (disliked strongly), remove from exclusion
        excludedItemIds.remove(item.id)
        
        saveUserProfile()
        favoritesUpdateID = UUID() // Refresh UI if needed
    }
    
    /// Unified handler for Swipe Interactions
    func handleSwipeInteraction(item: Product, direction: SwipeDirection, duration: TimeInterval) {
        let actionStr = direction == .right ? "LIKE" : "DISLIKE"
        print("👉 SWIPE ACTION: \(actionStr) on '\(item.title)' (Duration: \(String(format: "%.2f", duration))s)")
        
        // 1. Time Cap (Module 2)
        let cappedDuration = min(duration, 15.0)
        
        // 2. Construct Interaction Event
        let action: InteractionEvent.ActionType = (direction == .right) ? .like : .dislike
        let event = InteractionEvent(
            item: item,
            action: action,
            duration: cappedDuration,
            detailsExpanded: currentCardDetailsExpanded
        )
        
        // 3. Calculate Weight (Module 3)
        let weight = RecommendationService.shared.calculateInteractionWeight(event: event)
        debugLastAction = "\(actionStr) (w: \(weight))"
        
        // 4. Update User Profile (Module 4)
        if !item.embedding.isEmpty {
            // let oldMagnitude = userEmbedding.reduce(0) { $0 + $1 * $1 }
            
            userEmbedding = RecommendationService.shared.updateUserProfile(
                userVector: userEmbedding,
                itemVector: item.embedding,
                weight: weight
            )
            
            // let newMagnitude = userEmbedding.reduce(0) { $0 + $1 * $1 }
            // print("🧠 ALGO: Profile Updated. Mag: \(String(format: "%.2f", oldMagnitude)) -> \(String(format: "%.2f", newMagnitude))")
        }
        
        // 4b. Update Attribute Preferences (Soft Boosts)
        updateAttributePreferences(item: item, weight: weight)
        
        // 5. Update Lists & Persistence
        seenItemIds.insert(item.id)
        
        if direction == .right {
            // Mark favorite logic
            if let index = allItems.firstIndex(where: { $0.id == item.id }) {
                allItems[index].isFavorite = true
                saveFavorites()
            }
        } else {
            // Dislike Logic (Module 5 Exclusion)
            // If it's a strong negative signal, banish it.
            if weight <= -0.5 {
                excludedItemIds.insert(item.id)
            }
        }
        
        // Reset Card State for next item
        currentCardDetailsExpanded = false
        currentCardStartTime = Date()
        
        // Save User Profile (Module 6 Persistence)
        saveUserProfile()
        
        // Update Queue & Refill
        removeFromQueue(item: item)
        checkAndRefill() // Trigger prefetching
        
        // REMOTE SYNC
        syncRemoteData(userId: AuthManager.shared.currentUser?.uid)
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
        
        // REMOTE SYNC
        syncRemoteData(userId: AuthManager.shared.currentUser?.uid)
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
        debugLastAction = "Reset (Cold Start)"
        
        // 1. Clear User Embedding
        userEmbedding = []
        
        // 2. Clear Favorites from UserDefaults
        UserDefaults.standard.removeObject(forKey: favoritesKey)
        
        // 3. Clear Preferences
        preferences = UserPreferences()
        UserDefaults.standard.removeObject(forKey: preferencesKey)
        
        // 4. Clear Excluded Items (Allowing them to return)
        excludedItemIds.removeAll()
        UserDefaults.standard.removeObject(forKey: excludedItemsKey)
        
        // 5. Clear Seen Items History
        seenItemIds.removeAll()
        
        // 6. Reset item favorite status in memory
        for i in 0..<allItems.count {
            allItems[i].isFavorite = false
        }
        
        // Force UI update
        favoritesUpdateID = UUID()
        objectWillChange.send()
        
        clearFiltersExceptGender()
        loadData()
        
        // We probably DON'T want to wipe the remote DB on reset unless explicitly requested
        // Or we treat reset as local session reset only?
        // For now, let's keep it local.
    }
    
    // MARK: - Group Logic
    
    func createGroup(name: String) {
        let newGroup = FavoriteGroup(name: name)
        groups.append(newGroup)
        saveGroups()
        syncRemoteGroups() // Sync creation
    }
    
    func deleteGroup(id: UUID) {
        groups.removeAll { $0.id == id }
        saveGroups()
        syncRemoteGroups() // Sync deletion
    }
    
    func addItemToGroup(groupID: UUID, itemID: String) {
        if let index = groups.firstIndex(where: { $0.id == groupID }) {
            if !groups[index].itemIDs.contains(itemID) {
                groups[index].itemIDs.append(itemID)
                saveGroups()
                syncRemoteGroups() // Sync update
            }
        }
    }
    
    func removeItemFromGroup(groupID: UUID, itemID: String) {
        if let index = groups.firstIndex(where: { $0.id == groupID }) {
            groups[index].itemIDs.removeAll { $0 == itemID }
            saveGroups()
            syncRemoteGroups() // Sync update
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
    
    // MARK: - Persistence & Cloud Sync
    
    private func fetchRemoteUserData(userId: String) async {
        do {
            let user = try await UserManager.shared.fetchUser(userId: userId)
            
            DispatchQueue.main.async { [weak self] in
                guard let self = self else { return }
                
                // Merge or Overwrite? Overwrite local with cloud source of truth.
                self.userEmbedding = user.userVector
                self.preferences = user.preferences
                self.seenItemIds = Set(user.seenItemIds)
                self.excludedItemIds = Set(user.excludedItemIds)
                self.selectedGenders = Set(user.gender) // Sync gender
                self.groups = user.groups // Sync groups
                
                // Sync Favorites
                let remoteFavs = Set(user.favorites)
                
                // Update local model
                for i in 0..<self.allItems.count {
                    if remoteFavs.contains(self.allItems[i].id) {
                        self.allItems[i].isFavorite = true
                    } else {
                        self.allItems[i].isFavorite = false
                    }
                }
                
                // Save locally to persistence to be safe
                self.saveUserProfile()
                self.savePreferences()
                self.saveFavorites()
                self.saveGroups()
                
                print("☁️ Cloud Sync: Loaded user data for \(user.email)")
                self.objectWillChange.send()
            }
        } catch {
            print("☁️ Cloud Sync Error or New User: \(error.localizedDescription)")
            // If new user, we might want to create the record now or wait for first save.
            if (error as NSError).code == 404 {
                // New User: Create Initial Record
                if let email = AuthManager.shared.currentUser?.email {
                    let newUser = DBUser(email: email)
                    try? await UserManager.shared.saveUser(user: newUser, userId: userId)
                    print("☁️ Cloud Sync: Created new user record")
                }
            }
        }
    }
    
    private func syncRemoteGroups() {
        guard let userId = AuthManager.shared.currentUser?.uid else { return }
        Task {
            await UserManager.shared.updateGroups(userId: userId, groups: self.groups)
        }
    }
    
    private func syncRemoteData(userId: String?) {
        guard let userId = userId else { return }
        
        Task {
            // Update all relevant fields
            // In a production app, we would optimize to update only changed fields.
            // UserManager already has granular methods.
            
            await UserManager.shared.updateUserVector(userId: userId, vector: self.userEmbedding)
            await UserManager.shared.updatePreferences(userId: userId, preferences: self.preferences)
            await UserManager.shared.updateFavorites(userId: userId, favorites: self.allItems.filter { $0.isFavorite }.map { $0.id })
            await UserManager.shared.updateGender(userId: userId, gender: Array(self.selectedGenders))
            await UserManager.shared.updateGroups(userId: userId, groups: self.groups)
            
            // For Sets, we can just send the full array if the list isn't massive, 
            // OR use arrayUnion if we only added. Since we might have removed (undo), sending full list is safer for now.
            // But UserManager addToExcluded uses arrayUnion. 
            // Let's create a full sync method in UserManager or just use set/update with full arrays for consistency.
            // For MVP, full update of lists is acceptable if lists < 1000 items.
            
            // To be robust with the "Undo" logic, we should probably set the array rather than union.
            // The UserManager methods I wrote (addTo...) use Union. 
            // Let's rely on saveUser which sets/merges the whole object for now to ensure consistency.
            
            let user = DBUser(
                email: AuthManager.shared.currentUser?.email ?? "",
                preferences: self.preferences,
                userVector: self.userEmbedding,
                excludedItemIds: Array(self.excludedItemIds),
                seenItemIds: Array(self.seenItemIds),
                favorites: self.allItems.filter { $0.isFavorite }.map { $0.id },
                gender: Array(self.selectedGenders),
                groups: self.groups
            )
            
            try? await UserManager.shared.saveUser(user: user, userId: userId)
            // print("☁️ Cloud Sync: Saved state")
        }
    }
    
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
    
    private func saveUserProfile() {
        UserDefaults.standard.set(userEmbedding, forKey: userProfileKey)
        UserDefaults.standard.set(Array(excludedItemIds), forKey: excludedItemsKey)
    }
    
    private func loadUserProfile() {
        if let savedVector = UserDefaults.standard.array(forKey: userProfileKey) as? [Double] {
            userEmbedding = savedVector
        }
        if let savedExcluded = UserDefaults.standard.stringArray(forKey: excludedItemsKey) {
            excludedItemIds = Set(savedExcluded)
        }
    }
}
