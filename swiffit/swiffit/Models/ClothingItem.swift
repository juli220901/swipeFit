import Foundation

struct ClothingItem: Identifiable, Codable, Equatable {
    let id: String
    let title: String
    let price: Double
    let description: String
    let category: String
    let image: String
    let link: String
    let gender: String
    let material: String
    let color: String
    var isFavorite: Bool = false
    var brand: String = "Uniqlo"
    let embedding: [Double] // Added for recommendation engine
    let archetypeScores: [String: Double]? // Archetype style scores (sparse, Top 3)
    
    enum CodingKeys: String, CodingKey {
        case id, title, price, description, gender, materials, image_link, link, embedding, brand
        case categories, attributes, archetype_scores
    }
    
    // Helper structs for nested JSON
    struct Categories: Codable {
        let main: String
        let sub: String
    }
    
    struct Attributes: Codable {
        let color: String
    }
    
    struct Materials: Codable {
        let list: [String]
    }
    
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        
        // ID
        if let idString = try? container.decode(String.self, forKey: .id) {
            id = idString
        } else if let idInt = try? container.decode(Int.self, forKey: .id) {
            id = String(idInt)
        } else {
            id = UUID().uuidString
        }
        
        title = try container.decodeIfPresent(String.self, forKey: .title) ?? "Unknown Item"
        price = try container.decodeIfPresent(Double.self, forKey: .price) ?? 0.0
        description = try container.decodeIfPresent(String.self, forKey: .description) ?? ""
        
        // Nested Categories
        if let cats = try? container.decode(Categories.self, forKey: .categories) {
            category = cats.main
        } else {
            category = "Uniqlo"
        }
        
        // Nested Color
        if let attrs = try? container.decode(Attributes.self, forKey: .attributes) {
            color = attrs.color
        } else {
            color = ""
        }
        
        // Nested Materials
        if let mats = try? container.decode(Materials.self, forKey: .materials) {
            material = mats.list.joined(separator: ", ")
        } else {
            material = ""
        }
        
        // Image Link (JSON key is image_link)
        image = try container.decodeIfPresent(String.self, forKey: .image_link) ?? ""
        link = try container.decodeIfPresent(String.self, forKey: .link) ?? ""
        gender = try container.decodeIfPresent(String.self, forKey: .gender) ?? ""
        brand = try container.decodeIfPresent(String.self, forKey: .brand) ?? "Uniqlo"
        embedding = try container.decodeIfPresent([Double].self, forKey: .embedding) ?? []
        archetypeScores = try container.decodeIfPresent([String: Double].self, forKey: .archetype_scores)
        
        isFavorite = false
    }
    
    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        
        try container.encode(id, forKey: .id)
        try container.encode(title, forKey: .title)
        try container.encode(price, forKey: .price)
        try container.encode(description, forKey: .description)
        try container.encode(gender, forKey: .gender)
        try container.encode(image, forKey: .image_link)
        try container.encode(link, forKey: .link)
        try container.encode(embedding, forKey: .embedding)
        
        // Nested Categories
        let cats = Categories(main: category, sub: "")
        try container.encode(cats, forKey: .categories)
        
        // Nested Attributes
        let attrs = Attributes(color: color)
        try container.encode(attrs, forKey: .attributes)
        
        // Nested Materials
        let matList = material.components(separatedBy: ", ")
        let mats = Materials(list: matList)
        try container.encode(mats, forKey: .materials)
    }
    
    init(id: String, title: String, price: Double, description: String, category: String, image: String, link: String = "", gender: String = "", material: String = "", color: String = "", isFavorite: Bool = false, embedding: [Double] = [], archetypeScores: [String: Double]? = nil) {
        self.id = id
        self.title = title
        self.price = price
        self.description = description
        self.category = category
        self.image = image
        self.link = link
        self.gender = gender
        self.material = material
        self.color = color
        self.isFavorite = isFavorite
        self.brand = "Uniqlo"
        self.embedding = embedding
        self.archetypeScores = archetypeScores
    }
    
    // Helper to format price
    var formattedPrice: String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .currency
        formatter.currencyCode = "EUR" // Changed to EUR for Uniqlo DE
        return formatter.string(from: NSNumber(value: price)) ?? String(format: "%.2f €", price)
    }
}