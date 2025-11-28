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


