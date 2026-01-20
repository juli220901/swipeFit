import Foundation

struct UserPreferences: Codable {
    var isAlgorithmConsentGiven: Bool = false
    var categoryWeights: [String: Double] = [:]
    var brandWeights: [String: Double] = [:]
    var colorWeights: [String: Double] = [:]
    var genderWeights: [String: Double] = [:]
    var materialWeights: [String: Double] = [:]
    var occasionWeights: [String: Double] = [:]
    var archetypeWeights: [String: Double] = [:] // Archetype style preferences (e.g., "streetwear": 0.8)
    
    // Track recent dislikes to prevent clumping and enforce banishment
    var recentDislikes: [String: Int] = [:] // Key: Category, Value: Streak count
}

