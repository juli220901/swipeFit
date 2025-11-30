import Foundation
import FirebaseFirestore
import FirebaseAuth

class UserManager {
    static let shared = UserManager()
    private let db = Firestore.firestore()
    private let collectionName = "users"
    
    private init() {}
    
    // MARK: - Save User Data
    func saveUser(user: DBUser, userId: String) async throws {
        try db.collection(collectionName).document(userId).setData(from: user, merge: true)
    }
    
    // MARK: - Fetch User Data
    func fetchUser(userId: String) async throws -> DBUser {
        let docRef = db.collection(collectionName).document(userId)
        let document = try await docRef.getDocument()
        
        guard document.exists else {
            // If document doesn't exist, we might want to return a new empty DBUser or throw error
            // Here we assume if they are logged in, we should have a record, or create one on the fly.
            // For now, throw error to handle creation in ViewModel.
            throw NSError(domain: "UserManager", code: 404, userInfo: [NSLocalizedDescriptionKey: "User not found"])
        }
        
        return try document.data(as: DBUser.self)
    }
    
    // MARK: - Sync Partial Updates
    
    // Efficiently update just the user vector
    func updateUserVector(userId: String, vector: [Double]) async {
        do {
            try await db.collection(collectionName).document(userId).updateData([
                "userVector": vector,
                "lastUpdated": FieldValue.serverTimestamp()
            ])
        } catch {
            print("Error updating user vector: \(error)")
        }
    }
    
    // Add to excluded list
    func addToExcluded(userId: String, itemIds: [String]) async {
        do {
            try await db.collection(collectionName).document(userId).updateData([
                "excludedItemIds": FieldValue.arrayUnion(itemIds),
                "lastUpdated": FieldValue.serverTimestamp()
            ])
        } catch {
            print("Error updating excluded items: \(error)")
        }
    }
    
    // Add to seen list
    func addToSeen(userId: String, itemIds: [String]) async {
        do {
            try await db.collection(collectionName).document(userId).updateData([
                "seenItemIds": FieldValue.arrayUnion(itemIds),
                "lastUpdated": FieldValue.serverTimestamp()
            ])
        } catch {
            print("Error updating seen items: \(error)")
        }
    }
    
    // Update Favorites
    func updateFavorites(userId: String, favorites: [String]) async {
        do {
            try await db.collection(collectionName).document(userId).updateData([
                "favorites": favorites,
                "lastUpdated": FieldValue.serverTimestamp()
            ])
        } catch {
            print("Error updating favorites: \(error)")
        }
    }
    
    // Update Preferences
    func updatePreferences(userId: String, preferences: UserPreferences) async {
        do {
            // We need to encode preferences to dictionary manually or rely on Codable
            // Firestore swift SDK handles Codable structs inside updateData if using setData with merge.
            // For updateData with specific field path "preferences", we need a dictionary.
            let data = try Firestore.Encoder().encode(preferences)
            try await db.collection(collectionName).document(userId).updateData([
                "preferences": data,
                "lastUpdated": FieldValue.serverTimestamp()
            ])
        } catch {
            print("Error updating preferences: \(error)")
        }
    }
    
    // Update Gender
    func updateGender(userId: String, gender: [String]) async {
        do {
            try await db.collection(collectionName).document(userId).updateData([
                "gender": gender,
                "lastUpdated": FieldValue.serverTimestamp()
            ])
        } catch {
            print("Error updating gender: \(error)")
        }
    }
    
    // Update Groups
    func updateGroups(userId: String, groups: [FavoriteGroup]) async {
        do {
            // Encode array of structs to array of dictionaries for Firestore
            let data = try groups.map { try Firestore.Encoder().encode($0) }
            try await db.collection(collectionName).document(userId).updateData([
                "groups": data,
                "lastUpdated": FieldValue.serverTimestamp()
            ])
        } catch {
            print("Error updating groups: \(error)")
        }
    }
}
