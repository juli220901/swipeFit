import Foundation

class RecommendationService {
    static let shared = RecommendationService()
    
    private init() {}
    
    // MARK: - Core Algorithm
    
    /// Calculates Cosine Similarity between two vectors
    func calculateSimilarity(v1: [Double], v2: [Double]) -> Double {
        guard v1.count == v2.count, !v1.isEmpty else { return 0.0 }
        
        var dotProduct = 0.0
        var normA = 0.0
        var normB = 0.0
        
        for i in 0..<v1.count {
            dotProduct += v1[i] * v2[i]
            normA += v1[i] * v1[i]
            normB += v2[i] * v2[i]
        }
        
        if normA == 0 || normB == 0 { return 0.0 }
        
        return dotProduct / (sqrt(normA) * sqrt(normB))
    }
    
    /// Rank items based on similarity to user profile
    func recommendItems(userProfile: [Double], items: [Product], limit: Int = 10, randomness: Double = 0.1) -> [Product] {
        guard !userProfile.isEmpty else {
            // Cold start: Return random shuffle
            return items.shuffled().prefix(limit).map { $0 }
        }
        
        // Calculate scores
        let scoredItems = items.map { item -> (Product, Double) in
            let sim = calculateSimilarity(v1: userProfile, v2: item.embedding)
            // Add some noise for exploration (Epsilon-Greedy-ish)
            let noise = Double.random(in: 0...randomness)
            return (item, sim + noise)
        }
        
        // Sort descending
        let sorted = scoredItems.sorted { $0.1 > $1.1 }
        
        return sorted.prefix(limit).map { $0.0 }
    }
    
    /// Update User Profile using Moving Average
    /// NewUserVector = (1 - alpha) * OldUserVector + alpha * ItemVector
    func updateUserProfile(currentProfile: [Double], likedItemVector: [Double], alpha: Double = 0.1) -> [Double] {
        if currentProfile.isEmpty {
            return likedItemVector
        }
        
        guard currentProfile.count == likedItemVector.count else {
            print("Error: Vector dimension mismatch")
            return currentProfile
        }
        
        var newProfile = currentProfile
        for i in 0..<newProfile.count {
            newProfile[i] = (1.0 - alpha) * currentProfile[i] + alpha * likedItemVector[i]
        }
        
        return newProfile
    }
}

// MARK: - Module 2: Granular Data Collection
struct InteractionEvent {
    enum ActionType {
        case like
        case dislike
        case undo
    }
    
    let item: Product
    let action: ActionType
    let duration: TimeInterval
    let detailsExpanded: Bool
}

extension RecommendationService {
    // MARK: - Module 3: Dynamic Interaction Scoring
    func calculateInteractionWeight(event: InteractionEvent) -> Double {
        switch event.action {
        case .like:
            if event.detailsExpanded {
                return 1.5 // Engaged Like
            } else if event.duration > 3.0 {
                return 1.2 // Hesitant Like (Thoughtful)
            } else {
                return 1.0 // Standard Like
            }
            
        case .dislike:
            if event.detailsExpanded {
                return -0.2 // Engaged Dislike
            } else if event.duration < 0.8 {
                return -0.8 // Flash Dislike
            } else {
                return -0.5 // Standard Dislike
            }
            
        case .undo:
            return -1.5 // Strong Correction
        }
    }
    
    // MARK: - Module 4: Advanced User Profile Update
    func updateUserProfile(
        userVector: [Double],
        itemVector: [Double],
        weight: Double,
        learningRate: Double = 0.1,
        decayFactor: Double = 0.99
    ) -> [Double] {
        guard !userVector.isEmpty else {
            // Cold start: if weight is positive, take item vector. Else empty.
            return weight > 0 ? itemVector : []
        }
        
        guard userVector.count == itemVector.count else {
            print("Error: Dimension mismatch in updateUserProfile")
            return userVector
        }
        
        // 1. Temporal Decay
        // We decay the old user vector slightly to allow for evolving tastes.
        let decayedUserVector = userVector.map { $0 * decayFactor }
        
        var rawNewVector = [Double](repeating: 0.0, count: userVector.count)
        
        // 2. Weighted Drift
        for i in 0..<userVector.count {
            // Using decayed vector as the base for 'old' position
            let delta = itemVector[i] - decayedUserVector[i]
            let drift = learningRate * weight * delta
            rawNewVector[i] = decayedUserVector[i] + drift
        }
        
        // 3. Normalization
        return normalize(vector: rawNewVector)
    }
    
    private func normalize(vector: [Double]) -> [Double] {
        let magnitude = sqrt(vector.reduce(0) { $0 + ($1 * $1) })
        return magnitude > 0 ? vector.map { $0 / magnitude } : vector
    }
    
    // MARK: - Module 5: Bucket Refill Strategy
    func generateBucket(
        userProfile: [Double],
        allItems: [Product],
        preferences: UserPreferences,
        excludedIds: Set<String>,
        seenIds: Set<String>,
        bucketSize: Int = 10
    ) -> [Product] {
        // 1. Filter candidates (Exclude rejected, seen, and favorites if checked externally)
        // We assume allItems passed here are valid candidates (e.g. not already favorited if that's the rule)
        var candidates = allItems.filter { !excludedIds.contains($0.id) && !seenIds.contains($0.id) }
        
        // Safety/Reset Logic: If running low on candidates, allow rediscovery (ignore seenIds)
        // Keep excludedIds active though.
        // Also ensure favorites are NOT rediscovered even in reset mode (unless user explicitly unlikes)
        if candidates.count < bucketSize * 2 {
             candidates = allItems.filter { !excludedIds.contains($0.id) && !$0.isFavorite }
        }
        
        guard !userProfile.isEmpty else {
            // Cold start: Random bucket
            return Array(candidates.shuffled().prefix(bucketSize))
        }
        
        // 2. Score candidates
        let scoredItems = candidates.map { item -> (Product, Double) in
            // Base score: Cosine Similarity
            var score = calculateSimilarity(v1: userProfile, v2: item.embedding)
            
            // Soft Boosts from Attribute Preferences
            score += calculateAttributeBoost(item: item, preferences: preferences)
            
            // Archetype Boost (Style-based recommendations across categories)
            score += calculateArchetypeBoost(item: item, preferences: preferences)
            
            return (item, score)
        }
        
        // 3. Sort by Similarity DESC
        let sortedItems = scoredItems.sorted { $0.1 > $1.1 }.map { $0.0 }
        
        // 4. Create Tiers (60/30/10 Rule)
        // Tier A: Top 50 (Core Relevance)
        // Tier B: 50-150 (Discovery)
        // Tier C: 150+ (Wildcard)
        
        let tierA_Limit = min(50, sortedItems.count)
        let tierB_Limit = min(150, sortedItems.count)
        
        let poolA = Array(sortedItems.prefix(tierA_Limit))
        let poolB = (tierA_Limit < tierB_Limit) ? Array(sortedItems[tierA_Limit..<tierB_Limit]) : []
        let poolC = (tierB_Limit < sortedItems.count) ? Array(sortedItems.suffix(from: tierB_Limit)) : []
        
        var bucket: [Product] = []
        var subcategoryCounts: [String: Int] = [:] // Track items per subcategory
        let maxItemsPerSubcategory = 4
        
        // Helper function to select items with subcategory limit
        func selectItemsWithLimit(from pool: [Product], targetCount: Int, currentBucket: inout [Product], subcategoryCounts: inout [String: Int]) {
            let shuffledPool = pool.shuffled()
            var selected = 0
            
            for item in shuffledPool {
                if selected >= targetCount { break }
                if currentBucket.contains(where: { $0.id == item.id }) { continue }
                
                let subcategory = item.originalCategory
                let currentCount = subcategoryCounts[subcategory] ?? 0
                
                // Only add if we haven't reached the limit for this subcategory
                if currentCount < maxItemsPerSubcategory {
                    currentBucket.append(item)
                    subcategoryCounts[subcategory] = currentCount + 1
                    selected += 1
                }
            }
        }
        
        // Select items from each tier (Target: 6, 3, 1) with subcategory limit
        selectItemsWithLimit(from: poolA, targetCount: 6, currentBucket: &bucket, subcategoryCounts: &subcategoryCounts)
        selectItemsWithLimit(from: poolB, targetCount: 3, currentBucket: &bucket, subcategoryCounts: &subcategoryCounts)
        selectItemsWithLimit(from: poolC, targetCount: 1, currentBucket: &bucket, subcategoryCounts: &subcategoryCounts)
        
        // Fill remaining slots if pools were empty/small, still respecting subcategory limit
        let remainingNeeded = bucketSize - bucket.count
        if remainingNeeded > 0 {
            let currentIds = Set(bucket.map { $0.id })
            let leftovers = sortedItems.filter { !currentIds.contains($0.id) }
            selectItemsWithLimit(from: leftovers, targetCount: remainingNeeded, currentBucket: &bucket, subcategoryCounts: &subcategoryCounts)
        }
        
        // 5. Final Shuffle
        return bucket.shuffled()
    }
    
    // Helper: Calculate Soft Boost
    private func calculateAttributeBoost(item: Product, preferences: UserPreferences) -> Double {
        var boost = 0.0
        let boostFactor = 0.15 // The max weight a single matching attribute contributes
        
        // Material Boost
        // Product.material is a string, preferences.materialWeights keys are likely simplified tags
        // We iterate through known materials in weights
        for (material, weight) in preferences.materialWeights {
            if weight > 0 && item.material.localizedCaseInsensitiveContains(material) {
                boost += weight * boostFactor
            }
        }
        
        // Occasion Boost
        // Similar logic for occasion derived from description/tags
        // Since product doesn't store 'occasion' directly as a simple string, we parse it or check description
        // For simplicity, we check if the occasion key exists in description
        for (occasion, weight) in preferences.occasionWeights {
            if weight > 0 && item.description.localizedCaseInsensitiveContains(occasion) {
                boost += weight * boostFactor
            }
        }
        
        // Brand Boost (Smaller factor)
        if let brandWeight = preferences.brandWeights[item.brand], brandWeight > 0 {
            boost += brandWeight * 0.05
        }
        
        return boost
    }
    
    // MARK: - Archetype Boost Calculation
    /// Calculates boost based on archetype style scores and user preferences
    /// Example: If user likes streetwear (preference: 0.8) and item has streetwear score: 0.9
    /// → Boost = 0.9 * 0.8 = 0.72 (strong boost for style-based recommendations)
    private func calculateArchetypeBoost(item: Product, preferences: UserPreferences) -> Double {
        guard let itemArchetypeScores = item.archetypeScores, !itemArchetypeScores.isEmpty else {
            return 0.0 // No archetype scores available
        }
        
        guard !preferences.archetypeWeights.isEmpty else {
            return 0.0 // User has no archetype preferences yet
        }
        
        var boost = 0.0
        let boostFactor = 0.2 // Max weight for archetype matching (slightly higher than material/occasion)
        
        // For each archetype the item has, check if user has a preference
        for (archetypeName, itemScore) in itemArchetypeScores {
            if let userPreference = preferences.archetypeWeights[archetypeName], userPreference > 0 {
                // Multiply item score with user preference weight
                // This creates a strong boost when both item and user align on an archetype
                let alignment = itemScore * userPreference
                boost += alignment * boostFactor
            }
        }
        
        return boost
    }
}


