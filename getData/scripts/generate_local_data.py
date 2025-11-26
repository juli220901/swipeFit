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
    for row in reader:
        # Parse price
        try:
            price = float(row['price_numeric'])
        except ValueError:
            price = 0.0
            
        item_id = get_id_from_link(row['link'])
        
        items.append({
            'id': item_id,
            'title': row['title'],
            'price': price,
            'description': row['description'],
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
    f.write(swift_content)

print(f"Successfully generated {output_path} with {len(items)} items.")

