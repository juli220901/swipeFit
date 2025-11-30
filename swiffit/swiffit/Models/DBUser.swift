import Foundation
import FirebaseFirestore

struct DBUser: Codable {
    let email: String
    let preferences: UserPreferences
    let userVector: [Double]
    let excludedItemIds: [String]
    let seenItemIds: [String]
    let favorites: [String]
    let gender: [String] // Added gender field
    @ServerTimestamp var lastUpdated: Date?
    
    // Helper init for creating new user
    init(email: String,
         preferences: UserPreferences = UserPreferences(),
         userVector: [Double] = [],
         excludedItemIds: [String] = [],
         seenItemIds: [String] = [],
         favorites: [String] = [],
         gender: [String] = []) { // Added default
        self.email = email
        self.preferences = preferences
        self.userVector = userVector
        self.excludedItemIds = excludedItemIds
        self.seenItemIds = seenItemIds
        self.favorites = favorites
        self.gender = gender
        self.lastUpdated = nil // ServerTimestamp will fill this
    }
}
