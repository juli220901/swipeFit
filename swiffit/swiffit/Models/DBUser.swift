import Foundation
import FirebaseFirestore

/// 1. Basic Identity (Collection: users_auth)
struct DBAuthUser: Codable {
    let email: String
    let createdAt: Date
    @ServerTimestamp var lastUpdated: Date?
    
    init(email: String, createdAt: Date = Date()) {
        self.email = email
        self.createdAt = createdAt
    }
}

/// 2. Profile Mapping (Collection: user_profile_map)
struct DBProfileMap: Codable {
    let profileId: String
    let createdAt: Date
    
    init(profileId: String, createdAt: Date = Date()) {
        self.profileId = profileId
        self.createdAt = createdAt
    }
}

/// 3. Profiling Data (Collection: profiles)
struct DBProfile: Codable {
    var preferences: UserPreferences
    var userVector: [Double]
    var excludedItemIds: [String]
    var seenItemIds: [String]
    var gender: [String]
    var groups: [FavoriteGroup]
    var isAlgorithmConsentGiven: Bool
    @ServerTimestamp var lastUpdated: Date?
    
    init(
        preferences: UserPreferences = UserPreferences(),
        userVector: [Double] = [],
        excludedItemIds: [String] = [],
        seenItemIds: [String] = [],
        gender: [String] = [],
        groups: [FavoriteGroup] = [],
        isAlgorithmConsentGiven: Bool = false
    ) {
        self.preferences = preferences
        self.userVector = userVector
        self.excludedItemIds = excludedItemIds
        self.seenItemIds = seenItemIds
        self.gender = gender
        self.groups = groups
        self.isAlgorithmConsentGiven = isAlgorithmConsentGiven
    }
}

/// 4. Favorite Item (Subcollection: profiles/{profileId}/favorites)
struct DBFavorite: Codable {
    let id: String // Product ID
    let addedAt: Date
    let source: String? // e.g., "swipe", "manual"
    
    init(id: String, addedAt: Date = Date(), source: String? = nil) {
        self.id = id
        self.addedAt = addedAt
        self.source = source
    }
}

// Keeping the original DBUser for temporary compatibility during refactoring
// or as a convenience container if needed in the UI.
struct DBUser: Codable {
    let email: String
    let preferences: UserPreferences
    let userVector: [Double]
    let excludedItemIds: [String]
    let seenItemIds: [String]
    let favorites: [String]
    let gender: [String]
    let groups: [FavoriteGroup]
    @ServerTimestamp var lastUpdated: Date?
    
    init(email: String,
         preferences: UserPreferences = UserPreferences(),
         userVector: [Double] = [],
         excludedItemIds: [String] = [],
         seenItemIds: [String] = [],
         favorites: [String] = [],
         gender: [String] = [],
         groups: [FavoriteGroup] = []) {
        self.email = email
        self.preferences = preferences
        self.userVector = userVector
        self.excludedItemIds = excludedItemIds
        self.seenItemIds = seenItemIds
        self.favorites = favorites
        self.gender = gender
        self.groups = groups
        self.lastUpdated = nil
    }
}
