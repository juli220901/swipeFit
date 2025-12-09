import json
import os
import re

# Configure paths
BASE_DIR = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
JSON_PATH = os.path.join(BASE_DIR, "data", "products_with_embeddings.json")
SWIFT_MODELS_DIR = os.path.join(os.path.dirname(BASE_DIR), "swiffit", "swiffit", "Models")
CLOTHING_ITEM_PATH = os.path.join(SWIFT_MODELS_DIR, "ClothingItem.swift")

def escape_string(s):
    # Use json.dumps to handle escaping, then remove surrounding quotes
    if s is None:
        return ""
    s = str(s)
    return json.dumps(s, ensure_ascii=False)[1:-1]

def generate_local_data():
    print(f"Reading data from {JSON_PATH}...")
    
    try:
        with open(JSON_PATH, 'r', encoding='utf-8') as f:
            items = json.load(f)
    except FileNotFoundError:
        print(f"Error: File not found at {JSON_PATH}")
        return

    print(f"Found {len(items)} items. Generating Swift code...")

    # Generate the LocalData struct content
    local_data_block = "struct LocalData {\n    static let items: [ClothingItem] = [\n"
    
    for item in items:
        # 1. ID
        item_id = item.get('item_id') or str(item.get('id', ''))
        
        # 2. Title
        title = item.get('title', '')
        
        # 3. Price
        # Try top-level 'price_numeric' then 'price'
        price_val = item.get('price_numeric')
        if price_val is None:
            price_val = item.get('price', 0.0)
        
        # Ensure float
        if not isinstance(price_val, (int, float)):
             try:
                 # Handle string price like "9.99 EUR"
                 if isinstance(price_val, str):
                    clean_price = re.sub(r'[^\d.,]', '', price_val).replace(',', '.')
                    price_val = float(clean_price)
                 else:
                    price_val = float(price_val)
             except:
                 price_val = 0.0
        
        # 4. Description
        # Check 'description_new', then 'description', then check nested 'description' inside 'attributes' (if any)
        description = item.get('description_new') or item.get('description') or ''
        
        # 5. Category
        # Could be top-level 'category' or nested under 'categories.main'
        category = item.get('category')
        if not category and 'categories' in item and isinstance(item['categories'], dict):
            category = item['categories'].get('main', '')
        if not category: 
            category = ""

        # 6. Image
        image = item.get('original_image_url') or item.get('image_link') or ''
        
        # 7. Link
        link = item.get('link', '')
        
        # 8. Gender
        gender = item.get('gender', '')
        
        # 9. Material
        # Could be top-level 'material' string OR nested 'materials.list' list
        material = item.get('material')
        if not material and 'materials' in item and isinstance(item['materials'], dict):
            mat_list = item['materials'].get('list', [])
            if isinstance(mat_list, list):
                material = ", ".join(mat_list)
        if not material:
            material = ""
            
        # 10. Color
        # Top-level 'color_primary' or 'color' or nested 'attributes.color'
        color = item.get('color_primary') or item.get('color')
        if not color and 'attributes' in item and isinstance(item['attributes'], dict):
            color = item['attributes'].get('color', '')
        if not color:
            color = ""
        
        # 11. Embedding
        # 'image_embedding' or just 'embedding'
        embedding = item.get('image_embedding') or item.get('embedding') or []
        embedding_swift = f"{embedding}" if embedding else "[]"
        
        # Swift Object Construction
        local_data_block += f"""        ClothingItem(
            id: "{escape_string(item_id)}",
            title: "{escape_string(title)}",
            price: {price_val},
            description: "{escape_string(description)}",
            category: "{escape_string(category)}",
            image: "{escape_string(image)}",
            link: "{escape_string(link)}",
            gender: "{escape_string(gender)}",
            material: "{escape_string(material)}",
            color: "{escape_string(color)}",
            isFavorite: false,
            embedding: {embedding_swift}
        ),\n"""

    local_data_block += "    ]\n}\n"

    print(f"Updating {CLOTHING_ITEM_PATH}...")
    
    try:
        with open(CLOTHING_ITEM_PATH, 'r', encoding='utf-8') as f:
            content = f.read()
        
        # Find where to insert/replace LocalData
        if "struct LocalData" in content:
            # Split and keep the part before LocalData
            pre_content = content.split("struct LocalData")[0]
        else:
            pre_content = content

        # Clean up trailing whitespace
        pre_content = pre_content.rstrip() + "\n\n"
        
        # Write back combined content
        with open(CLOTHING_ITEM_PATH, 'w', encoding='utf-8') as f:
            f.write(pre_content + local_data_block)
            
        print("Success! LocalData.swift logic has been injected into ClothingItem.swift")
        
    except FileNotFoundError:
        print(f"Error: Could not find {CLOTHING_ITEM_PATH}")

if __name__ == "__main__":
    generate_local_data()
