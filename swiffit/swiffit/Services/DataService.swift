import Foundation

// Simplified Loading from JSON Bundle
class DataService {
    static let shared = DataService()
    
    private var cachedItems: [ClothingItem]?
    
    func loadProducts() -> [ClothingItem] {
        if let cached = cachedItems {
            return cached
        }
        
        guard let url = Bundle.main.url(forResource: "products", withExtension: "json") else {
            print("Error: products.json not found in bundle")
            return []
        }
        
        do {
            let data = try Data(contentsOf: url)
            let decoder = JSONDecoder()
            // Add decoding strategies if needed (e.g. key conversion)
            let items = try decoder.decode([ClothingItem].self, from: data)
            cachedItems = items
            
            // Debug Logging
            let itemsWithEmbeddings = items.filter { !$0.embedding.isEmpty }.count
            print("📦 DataService: Loaded \(items.count) items.")
            print("📦 DataService: \(itemsWithEmbeddings) items have embeddings.")
            if itemsWithEmbeddings == 0 {
                print("⚠️ WARNING: No embeddings found! Algorithm will not work.")
            }
            
            return items
        } catch {
            print("Error decoding products.json: \(error)")
            return []
        }
    }
}

