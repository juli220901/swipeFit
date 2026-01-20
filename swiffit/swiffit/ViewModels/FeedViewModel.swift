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
        if let userId = AuthManager.shared.currentUser?.uid {
            Task { await UserManager.shared.updateGender(userId: userId, gender: Array(selectedGenders)) }
        }
    } }
    
    // Independent filters for Favorites View
    @Published var favSelectedCategories: Set<String> = []
    @Published var favSelectedColors: Set<String> = []
    @Published var favSelectedGenders: Set<String> = []
    
    @Published var groups: [FavoriteGroup] = []
    
    // Deletion State
    @Published var showReauthDialog = false
    @Published var reauthPassword = ""
    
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
            guard let self = self else { return }
            // Load from DataService (JSON Bundle) instead of huge static struct
            let rawItems = DataService.shared.loadProducts()
            let products = rawItems.map { Product(from: $0) }
            
            // Load favorites from local storage (will be overwritten by cloud sync if logged in)
            let savedFavorites = UserDefaults.standard.stringArray(forKey: self.favoritesKey) ?? []
            
            var processedProducts = products
            for i in 0..<processedProducts.count {
                if savedFavorites.contains(processedProducts[i].id) {
                    processedProducts[i].isFavorite = true
                }
            }
            
            DispatchQueue.main.async {
                // Shuffle once for static random order, but no adaptive sorting later
                self.allItems = processedProducts.shuffled()
                self.applyFilters() // This initializes itemPool and fills feed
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
            let newBucket: [Product]
            
            if self.preferences.isAlgorithmConsentGiven {
                newBucket = RecommendationService.shared.generateBucket(
                    userProfile: self.userEmbedding,
                    allItems: self.itemPool, // Use filtered candidates
                    preferences: self.preferences,
                    excludedIds: self.excludedItemIds,
                    seenIds: effectivelySeenIds,
                    bucketSize: 10
                )
            } else {
                // If no consent, return a random shuffle from the filtered pool
                let candidates = self.itemPool.filter { !self.excludedItemIds.contains($0.id) && !effectivelySeenIds.contains($0.id) }
                newBucket = Array(candidates.shuffled().prefix(10))
            }
            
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
        // Only learn if consent is given
        guard preferences.isAlgorithmConsentGiven else { return }
        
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
                if let userId = AuthManager.shared.currentUser?.uid {
                    Task { await UserManager.shared.removeFavorite(userId: userId, productId: item.id) }
                }
            }
        }
        
        // 6. If it was excluded (disliked strongly), remove from exclusion
        excludedItemIds.remove(item.id)
        
        saveUserProfile()
        favoritesUpdateID = UUID() // Refresh UI if needed
        syncRemoteData(userId: AuthManager.shared.currentUser?.uid)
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
        if !item.embedding.isEmpty && preferences.isAlgorithmConsentGiven {
            userEmbedding = RecommendationService.shared.updateUserProfile(
                userVector: userEmbedding,
                itemVector: item.embedding,
                weight: weight
            )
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
                if let userId = AuthManager.shared.currentUser?.uid {
                    Task { await UserManager.shared.addFavorite(userId: userId, productId: item.id, source: "swipe") }
                }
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
        let isNowFavorite: Bool
        if let index = allItems.firstIndex(where: { $0.id == item.id }) {
            allItems[index].isFavorite.toggle()
            isNowFavorite = allItems[index].isFavorite
            if isNowFavorite {
                recordInteraction(item: item, type: .like)
            }
        } else {
            return
        }
        
        if let index = items.firstIndex(where: { $0.id == item.id }) {
            items[index].isFavorite = isNowFavorite
        }
        
        saveFavorites()
        favoritesUpdateID = UUID()
        objectWillChange.send()
        
        // REMOTE SYNC
        if let userId = AuthManager.shared.currentUser?.uid {
            Task {
                if isNowFavorite {
                    await UserManager.shared.addFavorite(userId: userId, productId: item.id, source: "manual")
                } else {
                    await UserManager.shared.removeFavorite(userId: userId, productId: item.id)
                }
            }
        }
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
            let (_, _, profile, favorites) = try await UserManager.shared.fetchFullUserData(userId: userId)
            
            DispatchQueue.main.async { [weak self] in
                guard let self = self else { return }
                
                // Overwrite local with cloud source of truth.
                self.userEmbedding = profile.userVector
                self.preferences = profile.preferences
                self.seenItemIds = Set(profile.seenItemIds)
                self.excludedItemIds = Set(profile.excludedItemIds)
                self.selectedGenders = Set(profile.gender)
                self.groups = profile.groups
                
                // Sync Favorites
                let remoteFavIds = Set(favorites.map { $0.id })
                
                // Update local model
                for i in 0..<self.allItems.count {
                    self.allItems[i].isFavorite = remoteFavIds.contains(self.allItems[i].id)
                }
                
                // Save locally to persistence
                self.saveUserProfile()
                self.savePreferences()
                self.saveFavorites()
                self.saveGroups()
                
                print("☁️ Cloud Sync: Loaded user data for profile \(UserManager.shared.getProfileId(userId: userId))")
                self.objectWillChange.send()
            }
        } catch {
            print("☁️ Cloud Sync Error or New User: \(error.localizedDescription)")
            if (error as NSError).code == 404 {
                // New User: Create Initial 3-Tier Record
                if let email = AuthManager.shared.currentUser?.email {
                    let authUser = DBAuthUser(email: email)
                    let profile = DBProfile(
                        gender: Array(self.selectedGenders),
                        isAlgorithmConsentGiven: self.preferences.isAlgorithmConsentGiven
                    )
                    do {
                        try await UserManager.shared.saveFullUser(userId: userId, authUser: authUser, profile: profile)
                        print("☁️ Cloud Sync: Created new 3-tier user record")
                    } catch {
                        print("❌ Cloud Sync Error (Creation): \(error.localizedDescription)")
                    }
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
            // Robust Full Sync (Safe for MVP)
            let authUser = DBAuthUser(email: AuthManager.shared.currentUser?.email ?? "")
            let profile = DBProfile(
                preferences: self.preferences,
                userVector: self.userEmbedding,
                excludedItemIds: Array(self.excludedItemIds),
                seenItemIds: Array(self.seenItemIds),
                gender: Array(self.selectedGenders),
                groups: self.groups,
                isAlgorithmConsentGiven: self.preferences.isAlgorithmConsentGiven
            )
            
            do {
                try await UserManager.shared.saveFullUser(userId: userId, authUser: authUser, profile: profile)
                print("☁️ Cloud Sync: Successfully saved state for profile \(UserManager.shared.getProfileId(userId: userId))")
            } catch {
                print("❌ Cloud Sync Error: \(error.localizedDescription)")
            }
        }
    }
    
    func toggleAlgorithmConsent(to newValue: Bool) {
        preferences.isAlgorithmConsentGiven = newValue
        savePreferences()
        
        // Sync the change to the cloud
        syncRemoteData(userId: AuthManager.shared.currentUser?.uid)
        
        if !newValue {
            // Stop personalization immediately by clearing the queue
            // (The data remains, but the algo won't use it or update it anymore)
            items.removeAll()
            checkAndRefill()
        }
    }
    
    /// DSGVO Compliance: Clears all personalized profiling data (vectors, weights, history, likes)
    func clearProfilingData() {
        print("🗑️ DSGVO: Permanent deletion of all profiling data and likes...")
        
        if let userId = AuthManager.shared.currentUser?.uid {
            Task {
                do {
                    // 1. Remote Wipe (Vectors, Weights, History, Favorites Subcollection)
                    try await UserManager.shared.resetProfileAndFavorites(userId: userId)
                    
                    await MainActor.run {
                        // 2. Local State Wipe
                        self.userEmbedding = []
                        self.excludedItemIds.removeAll()
                        self.seenItemIds.removeAll()
                        
                        // Reset all preferences (weights) but keep the current toggle state if they want to keep using it
                        let currentConsent = self.preferences.isAlgorithmConsentGiven
                        self.preferences = UserPreferences()
                        self.preferences.isAlgorithmConsentGiven = currentConsent
                        
                        // Reset items favorite status locally
                        for i in 0..<self.allItems.count {
                            self.allItems[i].isFavorite = false
                        }
                        
                        // 3. Persistent Wipe
                        self.saveUserProfile()
                        self.savePreferences()
                        self.saveFavorites()
                        
                        // 4. UI Refresh
                        self.items.removeAll()
                        self.favoritesUpdateID = UUID()
                        self.objectWillChange.send()
                        self.checkAndRefill()
                        
                        print("✅ DSGVO: Deletion complete.")
                    }
                } catch {
                    print("❌ DSGVO: Deletion failed: \(error.localizedDescription)")
                }
            }
        }
    }
    
    /// Permanent Deletion of the entire account and all associated data
    func deleteAccount(password: String? = nil) {
        guard let userId = AuthManager.shared.currentUser?.uid else { return }
        
        print("🚨 DSGVO: Permanent Account Deletion initiated for \(userId)...")
        
        Task {
            do {
                // If a password was provided, try re-authenticating first
                if let password = password {
                    try await AuthManager.shared.reauthenticate(password: password)
                }

                // 1. Wipe Firestore Data (All 3 collections + Favorites)
                try await UserManager.shared.deleteEntireUserData(userId: userId)
                
                // 2. Delete Firebase Auth User
                try await AuthManager.shared.deleteAccount()
                
                await MainActor.run {
                    // 3. Reset Local State
                    self.resetAlgorithm()
                    self.showReauthDialog = false
                    self.reauthPassword = ""
                    print("✅ DSGVO: Account and data permanently deleted.")
                }
            } catch {
                let nsError = error as NSError
                // Handle "Recent Login Required" (Firebase Auth Error Code: 17014)
                if nsError.localizedDescription.contains("recent authentication") {
                    print("⚠️ DSGVO: Re-Authentication required. Showing password prompt.")
                    await MainActor.run {
                        self.showReauthDialog = true
                    }
                } else {
                    print("❌ DSGVO: Account deletion failed: \(error.localizedDescription)")
                }
            }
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
