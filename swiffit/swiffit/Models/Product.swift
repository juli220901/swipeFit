import Foundation

struct Product: Identifiable, Codable, Equatable {
    let id: String
    let title: String
    let brand: String
    let price: Double
    let category: String // Simplified category
    let originalCategory: String // Original detailed category
    let color: String
    let material: String
    let description: String
    let imageLink: URL?
    let gender: String
    var isFavorite: Bool = false
    let embedding: [Double]
    let link: String // Changed to stored property
    
    // Compatibility helpers for UI
    var image: String {
        imageLink?.absoluteString ?? ""
    }
    
    var formattedPrice: String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .currency
        formatter.currencyCode = "EUR"
        return formatter.string(from: NSNumber(value: price)) ?? String(format: "%.2f €", price)
    }
    
    // Feature Engineering properties
    var materialTags: Set<MaterialType> {
        MaterialType.parse(from: material)
    }
    
    var occasionTags: Set<Occasion> {
        Occasion.parse(from: description)
    }
    
    init(
        id: String = UUID().uuidString,
        title: String,
        brand: String,
        price: Double,
        category: String,
        color: String,
        material: String,
        description: String,
        imageLink: String,
        link: String = "", // Added link param
        gender: String,
        isFavorite: Bool = false,
        embedding: [Double] = []
    ) {
        self.id = id
        self.title = title
        self.brand = brand
        self.price = price
        self.originalCategory = category
        self.category = Product.simplifyCategory(category)
        self.color = color
        self.material = material
        self.description = description
        self.imageLink = Product.resolveImageURL(imageLink)
        self.link = link
        self.gender = gender
        self.isFavorite = isFavorite
        self.embedding = embedding
    }
    
    /// Web-Adressen werden direkt verwendet. Alles andere gilt als Dateiname
    /// eines Bildes im App-Bundle (z. B. die Beispieldaten in `SampleData/`).
    static func resolveImageURL(_ link: String) -> URL? {
        if link.hasPrefix("http://") || link.hasPrefix("https://") {
            return URL(string: link)
        }
        let name = (link as NSString).deletingPathExtension
        let ext = (link as NSString).pathExtension
        return Bundle.main.url(forResource: name, withExtension: ext.isEmpty ? "png" : ext)
    }

    // Convenience init from ClothingItem
    init(from item: ClothingItem) {
        self.id = item.id
        self.title = item.title
        self.brand = item.brand
        self.price = item.price
        self.originalCategory = item.category
        self.category = Product.simplifyCategory(item.category)
        self.color = item.color
        self.material = item.material
        self.description = item.description
        self.imageLink = Product.resolveImageURL(item.image)
        self.link = item.link // Map link
        self.gender = item.gender
        self.isFavorite = item.isFavorite
        self.embedding = item.embedding
    }
    
    // MARK: - Material Parsing
    enum MaterialType: String, CaseIterable, Codable {
        case cotton = "Baumwolle"
        case polyester = "Polyester"
        case viscose = "Viskose"
        case linen = "Leinen"
        case wool = "Wolle"
        case elastane = "Elasthan"
        case nylon = "Nylon"
        case cashmere = "Kaschmir"
        case silk = "Seide"
        case down = "Daunen"
        case leather = "Leder"
        case other = "Sonstiges"
        
        static func parse(from string: String) -> Set<MaterialType> {
            var materials: Set<MaterialType> = []
            let lowerString = string.lowercased()
            
            if lowerString.contains("baumwolle") || lowerString.contains("cotton") { materials.insert(.cotton) }
            if lowerString.contains("polyester") { materials.insert(.polyester) }
            if lowerString.contains("viskose") || lowerString.contains("viscose") { materials.insert(.viscose) }
            if lowerString.contains("leinen") || lowerString.contains("linen") { materials.insert(.linen) }
            if lowerString.contains("wolle") || lowerString.contains("wool") { materials.insert(.wool) }
            if lowerString.contains("elasthan") || lowerString.contains("spandex") { materials.insert(.elastane) }
            if lowerString.contains("nylon") || lowerString.contains("polyamid") { materials.insert(.nylon) }
            if lowerString.contains("kaschmir") || lowerString.contains("cashmere") { materials.insert(.cashmere) }
            if lowerString.contains("seide") || lowerString.contains("silk") { materials.insert(.silk) }
            if lowerString.contains("daunen") || lowerString.contains("down") { materials.insert(.down) }
            if lowerString.contains("leder") || lowerString.contains("leather") { materials.insert(.leather) }
            
            if materials.isEmpty && !string.isEmpty {
                materials.insert(.other)
            }
            
            return materials
        }
    }
    
    // MARK: - Occasion Tagging
    enum Occasion: String, CaseIterable, Codable {
        case formal
        case casual
        case sport
        case lounge
        
        static func parse(from description: String) -> Set<Occasion> {
            var occasions: Set<Occasion> = []
            let lowerDesc = description.lowercased()
            
            // Formal
            if lowerDesc.contains("elegant") || lowerDesc.contains("formell") || lowerDesc.contains("business") || lowerDesc.contains("büro") || lowerDesc.contains("anzug") || lowerDesc.contains("blazer") {
                occasions.insert(.formal)
            }
            
            // Casual
            if lowerDesc.contains("leger") || lowerDesc.contains("casual") || lowerDesc.contains("alltag") || lowerDesc.contains("basic") || lowerDesc.contains("jeans") || lowerDesc.contains("t-shirt") {
                occasions.insert(.casual)
            }
            
            // Sport
            if lowerDesc.contains("sport") || lowerDesc.contains("aktiv") || lowerDesc.contains("fitness") || lowerDesc.contains("airism") || lowerDesc.contains("training") || lowerDesc.contains("dry") {
                occasions.insert(.sport)
            }
            
            // Lounge/Sleep
            if lowerDesc.contains("bequem") || lowerDesc.contains("pyjama") || lowerDesc.contains("schlaf") || lowerDesc.contains("home") || lowerDesc.contains("lounge") || lowerDesc.contains("entspannt") {
                occasions.insert(.lounge)
            }
            
            return occasions
        }
    }
    
    // MARK: - Category Simplification
    static func simplifyCategory(_ category: String) -> String {
        let catLower = category.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        
        if catLower.contains("socken") || catLower.contains("socks") { return "Socken" }
        
        let underwearKeywords = ["slip", "panties", "briefs", "boxer", "underwear", "unterwäsche", "lingerie", "bh", "bra", "body", "periodenunterwäsche"]
        if underwearKeywords.contains(where: { catLower.contains($0) }) { return "Unterwäsche" }
        
        let swimwearKeywords = ["bikini", "bade", "swim", "schwimm"]
        if swimwearKeywords.contains(where: { catLower.contains($0) }) { return "Bademode" }
        
        let accessoriesKeywords = ["tasche", "bag", "rucksack", "schal", "scarf", "tuch", "mütze", "hat", "cap", "beanie", "handschuhe", "gloves", "gürtel", "belt", "schirm", "umbrella", "accessoire", "brille", "sunglasses"]
        if accessoriesKeywords.contains(where: { catLower.contains($0) }) { return "Accessoires" }
        
        let topsKeywords = ["t-shirt", "top", "shirt", "polo", "camisole", "tank"]
        if topsKeywords.contains(where: { catLower.contains($0) }) { return "T-Shirt/Top" }
        
        // Hemden/Blusen (check after tops/shirts to distinguish generic 'shirt')
        let shirtKeywords = ["hemd", "bluse", "blouse"]
        if shirtKeywords.contains(where: { catLower.contains($0) }) { return "Hemd/Bluse" }
        
        let pantsKeywords = ["hose", "trousers", "pants", "jeans", "leggings", "jogger", "chino", "pantalon"]
        if pantsKeywords.contains(where: { catLower.contains($0) }) { return "Hose" }
        
        if catLower.contains("short") { return "Shorts" }
        
        let skirtKeywords = ["rock", "skirt", "skort"]
        if skirtKeywords.contains(where: { catLower.contains($0) }) { return "Rock" }
        
        let dressKeywords = ["kleid", "dress", "jumpsuit", "overall"]
        if dressKeywords.contains(where: { catLower.contains($0) }) { return "Kleid/Jumpsuit" }
        
        let jacketKeywords = ["jack", "mantel", "coat", "blazer", "parka", "vest", "weste", "cardigan"]
        if jacketKeywords.contains(where: { catLower.contains($0) }) { return "Jacke/Mantel" }
        
        let sweaterKeywords = ["pullover", "sweater", "sweatshirt", "hoodie", "strick", "knit"]
        if sweaterKeywords.contains(where: { catLower.contains($0) }) { return "Pullover/Sweatshirt" }
        
        let sleepKeywords = ["pyjama", "schlaf", "night", "sleep", "loungewear"]
        if sleepKeywords.contains(where: { catLower.contains($0) }) { return "Nachtwäsche" }
        
        let babyKeywords = ["strampler", "bodysuit", "baby"]
        if babyKeywords.contains(where: { catLower.contains($0) }) { return "Babykleidung" }
        
        // If it was already a simplified category or didn't match, return capitalized
        return category.capitalized
    }
}
