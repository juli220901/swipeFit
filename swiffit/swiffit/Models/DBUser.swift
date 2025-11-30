import Foundation
import FirebaseFirestore

struct DBUser: Codable {
    let email: String
    let preferences: UserPreferences
    let userVector: [Double]
    let excludedItemIds: [String]
    let seenItemIds: [String]
    let favorites: [String]
    @ServerTimestamp var lastUpdated: Date?
    
    // Helper init for creating new user
    init(email: String,
         preferences: UserPreferences = UserPreferences(),
         userVector: [Double] = [],
         excludedItemIds: [String] = [],
         seenItemIds: [String] = [],
         favorites: [String] = []) {
        self.email = email
        self.preferences = preferences
        self.userVector = userVector
        self.excludedItemIds = excludedItemIds
        self.seenItemIds = seenItemIds
        self.favorites = favorites
        self.lastUpdated = nil // ServerTimestamp will fill this
    }
}

