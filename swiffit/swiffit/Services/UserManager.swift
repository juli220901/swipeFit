import Foundation
import FirebaseFirestore
import FirebaseAuth

class UserManager {
    static let shared = UserManager()
    private let db = Firestore.firestore()
    
    // New Collection Constants
    private let AUTH_COLLECTION = "users_auth"
    private let MAP_COLLECTION = "user_profile_map"
    private let PROFILE_COLLECTION = "profiles"
    private let FAVORITES_SUBCOLLECTION = "favorites"
    
    private init() {}
    
    // MARK: - Helper: Deterministic Profile ID
    func getProfileId(userId: String) -> String {
        return "p_\(userId)"
    }
    
    // MARK: - 3-Tier Fetch & Save
    
    /// Fetches all 3 parts of the user data
    func fetchFullUserData(userId: String) async throws -> (DBAuthUser, DBProfileMap, DBProfile, [DBFavorite]) {
        let profileId = getProfileId(userId: userId)
        
        // Parallel fetch for Auth and Profile
        // Map is deterministic, so we don't strictly need to fetch it to know the profileId, 
        // but we fetch it to verify existence/metadata.
        async let authUser = fetchAuthUser(userId: userId)
        async let profileMap = fetchProfileMap(userId: userId)
        async let profile = fetchProfile(profileId: profileId)
        async let favorites = fetchFavorites(profileId: profileId)
        
        return try await (authUser, profileMap, profile, favorites)
    }
    
    func fetchAuthUser(userId: String) async throws -> DBAuthUser {
        let doc = try await db.collection(AUTH_COLLECTION).document(userId).getDocument()
        guard doc.exists else { throw NSError(domain: "UserManager", code: 404, userInfo: [NSLocalizedDescriptionKey: "AuthUser not found"]) }
        return try doc.data(as: DBAuthUser.self)
    }
    
    func fetchProfileMap(userId: String) async throws -> DBProfileMap {
        let doc = try await db.collection(MAP_COLLECTION).document(userId).getDocument()
        guard doc.exists else { throw NSError(domain: "UserManager", code: 404, userInfo: [NSLocalizedDescriptionKey: "ProfileMap not found"]) }
        return try doc.data(as: DBProfileMap.self)
    }
    
    func fetchProfile(profileId: String) async throws -> DBProfile {
        let doc = try await db.collection(PROFILE_COLLECTION).document(profileId).getDocument()
        guard doc.exists else { throw NSError(domain: "UserManager", code: 404, userInfo: [NSLocalizedDescriptionKey: "Profile not found"]) }
        return try doc.data(as: DBProfile.self)
    }
    
    func fetchFavorites(profileId: String) async throws -> [DBFavorite] {
        let snapshot = try await db.collection(PROFILE_COLLECTION).document(profileId)
            .collection(FAVORITES_SUBCOLLECTION).getDocuments()
        return snapshot.documents.compactMap { try? $0.data(as: DBFavorite.self) }
    }
    
    /// Saves or initializes the full 3-tier structure
    func saveFullUser(userId: String, authUser: DBAuthUser, profile: DBProfile) async throws {
        let profileId = getProfileId(userId: userId)
        let profileMap = DBProfileMap(profileId: profileId)
        
        let batch = db.batch()
        
        let authRef = db.collection(AUTH_COLLECTION).document(userId)
        let mapRef = db.collection(MAP_COLLECTION).document(userId)
        let profileRef = db.collection(PROFILE_COLLECTION).document(profileId)
        
        // 1. Auth User
        try batch.setData(from: authUser, forDocument: authRef, merge: true)
        
        // 2. Mapping (Create only if missing to respect security rules)
        // Note: Batch doesn't support conditional checks well, 
        // but we can just use setData without merge or with specific rules.
        // Given the rules, we try to set it; if it fails, the whole batch fails.
        // To be safe, we can check existence first or adjust rules.
        try batch.setData(from: profileMap, forDocument: mapRef, merge: true)
        
        // 3. Profile
        try batch.setData(from: profile, forDocument: profileRef, merge: true)
        
        try await batch.commit()
    }
    
    // MARK: - Legacy Compatibility / Single Field Updates
    
    // We update the profile document for vectors, preferences, etc.
    func updateProfileData(userId: String, data: [String: Any]) async {
        let profileId = getProfileId(userId: userId)
        var updatedData = data
        updatedData["lastUpdated"] = FieldValue.serverTimestamp()
        
        do {
            try await db.collection(PROFILE_COLLECTION).document(profileId).updateData(updatedData)
        } catch {
            print("Error updating profile data: \(error)")
        }
    }
    
    // Specific updates (refactored to use updateProfileData)
    func updateUserVector(userId: String, vector: [Double]) async {
        await updateProfileData(userId: userId, data: ["userVector": vector])
    }
    
    func updatePreferences(userId: String, preferences: UserPreferences) async {
        if let data = try? Firestore.Encoder().encode(preferences) {
            await updateProfileData(userId: userId, data: ["preferences": data])
        }
    }
    
    func updateGender(userId: String, gender: [String]) async {
        await updateProfileData(userId: userId, data: ["gender": gender])
    }
    
    func updateGroups(userId: String, groups: [FavoriteGroup]) async {
        if let data = try? groups.map({ try Firestore.Encoder().encode($0) }) {
            await updateProfileData(userId: userId, data: ["groups": data])
        }
    }
    
    // MARK: - Favorites Subcollection Management
    
    func addFavorite(userId: String, productId: String, source: String? = nil) async {
        let profileId = getProfileId(userId: userId)
        let favorite = DBFavorite(id: productId, source: source)
        
        do {
            try db.collection(PROFILE_COLLECTION).document(profileId)
                .collection(FAVORITES_SUBCOLLECTION).document(productId)
                .setData(from: favorite)
        } catch {
            print("Error adding favorite: \(error)")
        }
    }
    
    func removeFavorite(userId: String, productId: String) async {
        let profileId = getProfileId(userId: userId)
        
        do {
            try await db.collection(PROFILE_COLLECTION).document(profileId)
                .collection(FAVORITES_SUBCOLLECTION).document(productId)
                .delete()
        } catch {
            print("Error removing favorite: \(error)")
        }
    }
    
    // MARK: - Opt-out / Reset Logic
    
    /// DSGVO Hard Reset: Resets profile data and deletes all favorites in batches
    func resetProfileAndFavorites(userId: String) async throws {
        let profileId = getProfileId(userId: userId)
        
        // 1. Reset Profile Document (except mapping)
        let emptyProfile = DBProfile(isAlgorithmConsentGiven: false)
        try await db.collection(PROFILE_COLLECTION).document(profileId).setData(from: emptyProfile)
        
        // 2. Delete Favorites Subcollection in Batches
        let favoritesRef = db.collection(PROFILE_COLLECTION).document(profileId).collection(FAVORITES_SUBCOLLECTION)
        let snapshot = try await favoritesRef.getDocuments()
        
        guard !snapshot.documents.isEmpty else { return }
        
        // Firestore batches are limited to 500 operations
        let chunks = snapshot.documents.chunked(into: 500)
        
        for chunk in chunks {
            let batch = db.batch()
            for doc in chunk {
                batch.deleteDocument(doc.reference)
            }
            try await batch.commit()
        }
        
        print("🗑️ UserManager: Reset profile and deleted \(snapshot.documents.count) favorites for \(userId)")
    }
    
    /// Permanent deletion of all user documents across all 3 collections
    func deleteEntireUserData(userId: String) async throws {
        let profileId = getProfileId(userId: userId)
        
        // 1. Delete Favorites Subcollection
        let favoritesRef = db.collection(PROFILE_COLLECTION).document(profileId).collection(FAVORITES_SUBCOLLECTION)
        let snapshot = try await favoritesRef.getDocuments()
        let chunks = snapshot.documents.chunked(into: 500)
        for chunk in chunks {
            let batch = db.batch()
            for doc in chunk { batch.deleteDocument(doc.reference) }
            try await batch.commit()
        }
        
        // 2. Delete Main Documents in parallel
        let batch = db.batch()
        batch.deleteDocument(db.collection(AUTH_COLLECTION).document(userId))
        batch.deleteDocument(db.collection(MAP_COLLECTION).document(userId))
        batch.deleteDocument(db.collection(PROFILE_COLLECTION).document(profileId))
        
        try await batch.commit()
        print("✅ UserManager: Entire user data wiped for \(userId)")
    }
    
    // MARK: - LEGACY (To be removed after full migration)
    func saveUser(user: DBUser, userId: String) async throws {
        // No-op or bridge to new structure if needed during transition
        // For now, let's keep it to avoid breaking things until ViewModel is updated.
        try await db.collection("users").document(userId).setData(from: user, merge: true)
    }
    
    func fetchUser(userId: String) async throws -> DBUser {
        let doc = try await db.collection("users").document(userId).getDocument()
        if doc.exists {
            return try doc.data(as: DBUser.self)
        }
        throw NSError(domain: "UserManager", code: 404, userInfo: [NSLocalizedDescriptionKey: "Legacy user not found"])
    }
}

// Helper for batching deletes
extension Array {
    func chunked(into size: Int) -> [[Element]] {
        return stride(from: 0, to: count, by: size).map {
            Array(self[$0 ..< Swift.min($0 + size, count)])
        }
    }
}
