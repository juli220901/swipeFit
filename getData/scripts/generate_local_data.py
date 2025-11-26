import csv
import json
import os
import re

csv_path = '../data/daten_bereinigt.csv'
output_path = '../../swiffit/swiffit/Models/LocalData.swift'

def get_id_from_link(link):
    # Try to extract ID from URL like .../products/E471028-000/00
    match = re.search(r'products/([A-Z0-9-]+)', link)
    if match:
        return match.group(1)
    return str(abs(hash(link))) # Fallback

def escape_string(s):
    # Use json.dumps to handle escaping, then remove surrounding quotes
    # ensure_ascii=False prevents \uXXXX escapes which are invalid in Swift (Swift uses \u{XXXX})
    return json.dumps(s, ensure_ascii=False)[1:-1]

print("Generating LocalData.swift...")

with open(csv_path, 'r', encoding='utf-8') as f:
    reader = csv.DictReader(f)
    items = []
    for i, row in enumerate(reader):
        # Parse price
        try:
            price = float(row['price_numeric'])
        except ValueError:
            price = 0.0
            
        base_id = get_id_from_link(row['link'])
        # Ensure uniqueness by appending color or index if needed
        # But to keep it stable and readable, let's try base_id first. 
        # If we have duplicates in CSV, we should handle them.
        # For now, let's append the index to ensure absolute uniqueness for SwiftUI.
        # This might break favorites if the CSV order changes, but it fixes the rendering bug.
        # A better approach would be base_id + "_" + color, but color names might contain weird chars.
        item_id = f"{base_id}_{i}"
        
        items.append({
            'id': item_id,
            'title': row['title'],
            'price': price,
            'description': row.get('description_new', row['description']), # Use description_new if available
            'category': row['category'],
            'image': row['image_link'],
            'link': row['link'],
            'gender': row['gender'],
            'material': row['material'],
            'color': row['color'],
            'brand': row['brand']
        })

swift_content = """import Foundation

struct LocalData {
    static let items: [ClothingItem] = [
"""

for item in items:
    swift_content += f"""        ClothingItem(
            id: "{escape_string(item['id'])}",
            title: "{escape_string(item['title'])}",
            price: {item['price']},
            description: "{escape_string(item['description'])}",
            category: "{escape_string(item['category'])}",
            image: "{escape_string(item['image'])}",
            link: "{escape_string(item['link'])}",
            gender: "{escape_string(item['gender'])}",
            material: "{escape_string(item['material'])}",
            color: "{escape_string(item['color'])}",
            isFavorite: false
        ),
"""

swift_content += """    ]
}
"""

with open(output_path, 'w', encoding='utf-8') as f:
    # Remove existing content before writing
    # In this workflow, we print to stdout/file, but user wants to just run script.
    # The user's workflow is: run script -> script updates file -> done.
    # But the script currently writes to a separate file LocalData.swift
    # which causes redeclaration errors because the data is also in ClothingItem.swift.
    
    # To fix "just run the script":
    # 1. Read ClothingItem.swift
    # 2. Find where LocalData struct starts/ends or replace it
    # 3. Write back to ClothingItem.swift directly
    
    pass

# New Logic: Direct update of ClothingItem.swift
clothing_item_path = '../../swiffit/swiffit/Models/ClothingItem.swift'

with open(clothing_item_path, 'r', encoding='utf-8') as f:
    content = f.read()

# Find the split point (assuming LocalData is at the end or we append it)
# We look for "struct LocalData"
if "struct LocalData" in content:
    # Remove existing LocalData block
    content = content.split("struct LocalData")[0]

# Clean up trailing newlines/imports if needed, but usually okay to just append
content = content.strip() + "\n\n"

# Construct the new LocalData block
local_data_block = """struct LocalData {
    static let items: [ClothingItem] = [
"""

for item in items:
    local_data_block += f"""        ClothingItem(
            id: "{escape_string(item['id'])}",
            title: "{escape_string(item['title'])}",
            price: {item['price']},
            description: "{escape_string(item['description'])}",
            category: "{escape_string(item['category'])}",
            image: "{escape_string(item['image'])}",
            link: "{escape_string(item['link'])}",
            gender: "{escape_string(item['gender'])}",
            material: "{escape_string(item['material'])}",
            color: "{escape_string(item['color'])}",
            isFavorite: false
        ),
"""

local_data_block += """    ]
}
"""

# Write back to ClothingItem.swift
with open(clothing_item_path, 'w', encoding='utf-8') as f:
    f.write(content + local_data_block)

print(f"Successfully updated {clothing_item_path} with {len(items)} items.")

