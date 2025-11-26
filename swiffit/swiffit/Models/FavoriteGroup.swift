import Foundation

struct FavoriteGroup: Identifiable, Codable {
    let id: UUID
    var name: String
    var itemIDs: [String]
    
    init(id: UUID = UUID(), name: String, itemIDs: [String] = []) {
        self.id = id
        self.name = name
        self.itemIDs = itemIDs
    }
}

