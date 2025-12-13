import csv
import json
import re
import os
import argparse
import math

# Try importing numpy, but fallback to math if not available (to avoid breaking basic usage)
try:
    import numpy as np
    HAS_NUMPY = True
except ImportError:
    HAS_NUMPY = False

# Define keywords for tagging
STYLES = {
    "Casual": ["casual", "leger", "alltag", "basis", "basic", "entspannt"],
    "Business": ["business", "büro", "office", "anzug", "sakko", "blazer", "formell", "arbeits"],
    "Streetwear": ["streetwear", "urban", "hoodie", "sweat", "oversize", "cool"],
    "Elegant": ["elegant", "abend", "party", "festlich", "chic", "mondän", "stilvoll", "luxus"],
    "Sporty": ["sport", "active", "training", "gym", "lauf", "jogging", "airism", "funktions", "atmungsaktiv"]
}

FITS = {
    "Oversized": ["oversized", "oversize", "weit geschnitten", "wide fit"],
    "Slim Fit": ["slim fit", "schmal", "eng anliegend", "figurbetont", "skinny"],
    "Regular Fit": ["regular fit", "normal", "gerade", "regular", "klassisch"],
    "Cropped": ["cropped", "kurz geschnitten", "bauchfrei", "short"],
    "Wide Leg": ["wide leg", "weites bein", "palazzo", "breites bein"],
    "Loose Fit": ["loose fit", "locker", "entspannt"]
}

OCCASIONS = {
    "Büro": ["büro", "office", "business", "arbeit", "meeting"],
    "Party": ["party", "feier", "club", "ausgehen", "fest", "cocktail"],
    "Freizeit": ["freizeit", "alltag", "casual", "zuhause", "relax", "wochenende", "urlaub"],
    "Sport": ["sport", "training", "gym", "yoga", "laufen", "fitness", "workout"],
    "Zuhause": ["zuhause", "homewear", "schlaf", "loungewear", "sofa"]
}

SEASONS = {
    "Sommer": ["sommer", "summer", "kurzarm", "shorts", "sandalen", "leinen", "hitze", "warm"],
    "Winter": ["winter", "cold", "kalt", "wolle", "daunen", "mantel", "strick", "wärmend", "schnee"],
    "Übergang": ["übergang", "frühling", "herbst", "spring", "autumn", "regen"]
}

# Material keywords for boolean flags
SUSTAINABLE_KEYWORDS = ["recycelt", "bio", "organic", "nachhaltig"]
BREATHABLE_KEYWORDS = ["leinen", "baumwolle", "airism", "atmungsaktiv", "viskose", "seide"]

def extract_tags(text, keyword_dict):
    """
    Extracts tags from text based on keyword dictionary.
    """
    found_tags = set()
    if not isinstance(text, str):
        return []
    
    text_lower = text.lower()
    
    for tag, keywords in keyword_dict.items():
        for kw in keywords:
            if kw in text_lower:
                found_tags.add(tag)
                break
                
    return list(found_tags)

def clean_material(material_str):
    """
    Parses material string into a list and boolean flags.
    """
    if not material_str:
        return [], False, False
    
    materials_list = []
    parts = material_str.split(',')
    
    for part in parts:
        clean_part = re.sub(r'[\d%]+', '', part)
        clean_part = clean_part.replace('-', ' ').strip()
        if clean_part:
             materials_list.append(clean_part)
             
    material_lower = material_str.lower()
    is_sustainable = any(k in material_lower for k in SUSTAINABLE_KEYWORDS)
    is_breathable = any(k in material_lower for k in BREATHABLE_KEYWORDS)
    
    return materials_list, is_sustainable, is_breathable

def refine_category(row):
    """
    Refines category and sub-category.
    """
    main_cat = row.get('category', '') or "Uncategorized"
    # Match typo in CSV header: category_specifc
    sub_cat_raw = row.get('category_specifc', '') or ""
    title = str(row.get('title', '')).lower()
    
    sub_cat = str(sub_cat_raw)
    
    if not sub_cat or sub_cat.lower() in ["t-shirt/top", "hose", "jacke/mantel", "unterwäsche"]:
        if "blazer" in title:
            sub_cat = "Blazer"
        elif "tanktop" in title:
            sub_cat = "Tanktop"
        elif "t-shirt" in title:
            sub_cat = "T-Shirt"
        elif "hose" in title and "plissee" in title:
            sub_cat = "Plisseehose"
        elif "bh" in title:
            sub_cat = "BH"
            
    if sub_cat.lower() == "blazer" and "jacke" not in main_cat.lower():
        main_cat = "Jacke"
        
    return main_cat, sub_cat

def create_embedding_text(row, tags, mats, fit_tags):
    """
    Creates a single string optimized for CLIP embeddings.
    """
    parts = []
    
    gender = row.get('gender', '')
    if gender: parts.append(gender)
        
    title = row.get('title', '')
    if title: parts.append(title)
        
    color = row.get('color', '')
    if color: parts.append(color)
        
    if tags.get('style'): parts.extend(tags['style'])
    parts.extend(mats)
    parts.extend(fit_tags)
    
    text = " ".join([str(p) for p in parts if p])
    words = text.split()
    seen = set()
    deduped_words = []
    for w in words:
        w_lower = w.lower()
        if w_lower not in seen:
            seen.add(w_lower)
            deduped_words.append(w)
            
    return " ".join(deduped_words)

def process_data(input_file, output_file):
    print(f"Reading data from {input_file}...")
    
    processed_items = []
    
    try:
        with open(input_file, 'r', encoding='utf-8') as f:
            reader = csv.DictReader(f)
            
            for idx, row in enumerate(reader):
                title = row.get('title', '') or ''
                desc = row.get('description', '') or ''
                desc_new = row.get('description_new', '') or ''
                full_text = f"{title} {desc} {desc_new}"
                
                # 1. Tag Extraction
                styles = extract_tags(full_text, STYLES)
                fits = extract_tags(full_text, FITS)
                occasions = extract_tags(full_text, OCCASIONS)
                seasons = extract_tags(full_text, SEASONS)
                
                # 2. Material Normalization
                mat_list, is_sust, is_breath = clean_material(row.get('material', ''))
                
                # 3. Category Cleaning
                main_cat, sub_cat = refine_category(row)
                
                # 4. Price Formatting
                try:
                    price_val = row.get('price_numeric', '0').strip()
                    if not price_val:
                        price = 0.0
                    else:
                        price = float(price_val)
                except (ValueError, TypeError):
                    price = 0.0
                    
                # 5. Embedding Text
                attributes = {
                    "color": row.get('color', '') or "",
                    "fit": fits,
                    "style": styles,
                    "occasion": occasions,
                    "season": seasons
                }
                
                embedding_text = create_embedding_text(row, attributes, mat_list, fits)
                
                # Prefer description_new if available, otherwise fall back to description
                final_desc = desc_new if desc_new else desc
                
                item = {
                    "id": f"item_{idx + 1}",
                    "title": title,
                    "price": price,
                    "description": final_desc, 
                    "gender": row.get('gender', 'Unisex') or 'Unisex',
                    "categories": {
                        "main": main_cat,
                        "sub": sub_cat
                    },
                    "attributes": attributes,
                    "materials": {
                        "list": mat_list,
                        "is_breathable": is_breath,
                        "is_sustainable": is_sust
                    },
                    "embedding_text": embedding_text,
                    "image_link": row.get('image_link', ''),
                    "link": row.get('link', '')
                }
                
                processed_items.append(item)
                
    except Exception as e:
        print(f"Error reading CSV: {e}")
        return

    print(f"Writing {len(processed_items)} items to {output_file}...")
    with open(output_file, 'w', encoding='utf-8') as f:
        json.dump(processed_items, f, ensure_ascii=False, indent=2)
    
    print("Done.")

def fuse_embeddings(input_file, output_file):
    print(f"Fusing embeddings from {input_file}...")
    
    try:
        with open(input_file, 'r', encoding='utf-8') as f:
            items = json.load(f)
    except FileNotFoundError:
        print(f"Error: Input file not found at {input_file}")
        return

    fused_count = 0
    fusion_stats = {
        'text_style_image': 0,
        'text_style': 0,
        'text_image': 0,
        'style_image': 0,
        'text_only': 0,
        'style_only': 0,
        'image_only': 0
    }
    
    for item in items:
        # Get vectors
        text_vec = item.get('embedding')
        style_vec = item.get('embedding_style')
        img_vec = item.get('image_embedding')
        
        hybrid_vec = None
        
        # Fusion strategy: prioritize combinations with style embedding
        if text_vec and style_vec and img_vec:
            # All three: text (0.4) + style (0.3) + image (0.3)
            if HAS_NUMPY:
                v_text = np.array(text_vec)
                v_style = np.array(style_vec)
                v_img = np.array(img_vec)
                
                v_hybrid = (0.4 * v_text) + (0.3 * v_style) + (0.3 * v_img)
                
                # L2 Normalize
                norm = np.linalg.norm(v_hybrid)
                if norm > 0:
                    v_hybrid = v_hybrid / norm
                
                hybrid_vec = v_hybrid.tolist()
            else:
                # Manual Fusion
                combined = [(0.4 * t) + (0.3 * s) + (0.3 * i) for t, s, i in zip(text_vec, style_vec, img_vec)]
                norm = math.sqrt(sum(x*x for x in combined))
                if norm > 0:
                    hybrid_vec = [x/norm for x in combined]
                else:
                    hybrid_vec = combined
            
            fusion_stats['text_style_image'] += 1
            fused_count += 1
            
        elif text_vec and style_vec:
            # Text + Style: text (0.6) + style (0.4)
            if HAS_NUMPY:
                v_text = np.array(text_vec)
                v_style = np.array(style_vec)
                
                v_hybrid = (0.6 * v_text) + (0.4 * v_style)
                
                # L2 Normalize
                norm = np.linalg.norm(v_hybrid)
                if norm > 0:
                    v_hybrid = v_hybrid / norm
                
                hybrid_vec = v_hybrid.tolist()
            else:
                # Manual Fusion
                combined = [(0.6 * t) + (0.4 * s) for t, s in zip(text_vec, style_vec)]
                norm = math.sqrt(sum(x*x for x in combined))
                if norm > 0:
                    hybrid_vec = [x/norm for x in combined]
                else:
                    hybrid_vec = combined
            
            fusion_stats['text_style'] += 1
            fused_count += 1
            
        elif text_vec and img_vec:
            # Text + Image: text (0.5) + image (0.5) [original behavior]
            if HAS_NUMPY:
                v_text = np.array(text_vec)
                v_img = np.array(img_vec)
                
                v_hybrid = (0.5 * v_text) + (0.5 * v_img)
                
                # L2 Normalize
                norm = np.linalg.norm(v_hybrid)
                if norm > 0:
                    v_hybrid = v_hybrid / norm
                
                hybrid_vec = v_hybrid.tolist()
            else:
                # Manual Fusion
                combined = [(0.5 * t) + (0.5 * i) for t, i in zip(text_vec, img_vec)]
                norm = math.sqrt(sum(x*x for x in combined))
                if norm > 0:
                    hybrid_vec = [x/norm for x in combined]
                else:
                    hybrid_vec = combined
            
            fusion_stats['text_image'] += 1
            fused_count += 1
            
        elif style_vec and img_vec:
            # Style + Image: style (0.5) + image (0.5)
            if HAS_NUMPY:
                v_style = np.array(style_vec)
                v_img = np.array(img_vec)
                
                v_hybrid = (0.5 * v_style) + (0.5 * v_img)
                
                # L2 Normalize
                norm = np.linalg.norm(v_hybrid)
                if norm > 0:
                    v_hybrid = v_hybrid / norm
                
                hybrid_vec = v_hybrid.tolist()
            else:
                # Manual Fusion
                combined = [(0.5 * s) + (0.5 * i) for s, i in zip(style_vec, img_vec)]
                norm = math.sqrt(sum(x*x for x in combined))
                if norm > 0:
                    hybrid_vec = [x/norm for x in combined]
                else:
                    hybrid_vec = combined
            
            fusion_stats['style_image'] += 1
            fused_count += 1
            
        elif text_vec:
            # Fallback: Just use text
            hybrid_vec = text_vec
            fusion_stats['text_only'] += 1
        elif style_vec:
            # Fallback: Just use style
            hybrid_vec = style_vec
            fusion_stats['style_only'] += 1
        elif img_vec:
            # Fallback: Just use image
            hybrid_vec = img_vec
            fusion_stats['image_only'] += 1
            
        if hybrid_vec:
            # Update 'embedding' field to be the hybrid one
            item['embedding'] = hybrid_vec
            
            # Clean up: remove intermediate embeddings to save space and avoid confusion
            if 'image_embedding' in item:
                del item['image_embedding']
            if 'embedding_style' in item:
                del item['embedding_style']
            if 'embedding_text' in item: # Optional: Remove raw text to save space
                 pass 

    print(f"Fused {fused_count}/{len(items)} items.")
    print("\nFusion Statistics:")
    for key, count in fusion_stats.items():
        if count > 0:
            print(f"  {key}: {count}")
    
    print(f"\nWriting to {output_file}...")
    with open(output_file, 'w', encoding='utf-8') as f:
        json.dump(items, f, ensure_ascii=False, indent=2)
    
    print("Fusion Complete.")

if __name__ == "__main__":
    parser = argparse.ArgumentParser(description="Process data to JSON or Fuse Embeddings")
    parser.add_argument("--fuse", action="store_true", help="Run in fusion mode to combine text and image embeddings")
    args = parser.parse_args()

    BASE_DIR = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    
    if args.fuse:
        # Fusion Mode
        INPUT_PATH = os.path.join(BASE_DIR, "data", "6_final_app_data_with_images.json")
        OUTPUT_PATH = os.path.join(BASE_DIR, "data", "products_hybrid.json")
        
        # Verify input exists, else try absolute path
        if not os.path.exists(INPUT_PATH):
             # Fallback absolute path as requested in user query context
             INPUT_PATH = "/Users/julius/Documents/Projekte/swipeFit/getData/data/6_final_app_data_with_images.json"
             
        fuse_embeddings(INPUT_PATH, OUTPUT_PATH)
        
    else:
        # Standard Processing Mode
        INPUT_PATH = os.path.join(BASE_DIR, "data", "3_data_with_descriptions.csv")
        OUTPUT_PATH = os.path.join(BASE_DIR, "data", "4_processed_structure.json")
        
        if not os.path.exists(INPUT_PATH):
            # Fallback for different execution contexts
            print(f"Warning: {INPUT_PATH} not found. Checking absolute paths...")
            INPUT_PATH = "/Users/julius/Documents/Projekte/swipeFit/getData/data/3_data_with_descriptions.csv"
            OUTPUT_PATH = "/Users/julius/Documents/Projekte/swipeFit/getData/data/4_processed_structure.json"
            
        process_data(INPUT_PATH, OUTPUT_PATH)
