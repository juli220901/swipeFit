#!/usr/bin/env python3
"""
Transform Kaggle Fashion Dataset (Myntra) to App Format
"""
import json
import os
import re
import argparse
import requests
from tqdm import tqdm
from html import unescape
from bs4 import BeautifulSoup

# Define keywords for tagging (from process_data_to_json.py)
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
SUSTAINABLE_KEYWORDS = ["recycelt", "bio", "organic", "nachhaltig", "recycled", "sustainable"]
BREATHABLE_KEYWORDS = ["leinen", "baumwolle", "airism", "atmungsaktiv", "viskose", "seide", "linen", "cotton", "viscose", "silk"]

# INR to EUR conversion rate (default, can be overridden)
DEFAULT_INR_TO_EUR = 0.011

def extract_tags(text, keyword_dict):
    """Extracts tags from text based on keyword dictionary."""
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
    """Parses material string into a list and boolean flags."""
    if not material_str:
        return [], False, False
    
    materials_list = []
    parts = material_str.split(',')
    
    for part in parts:
        clean_part = re.sub(r'[\d%]+', '', part)
        clean_part = clean_part.replace('-', ' ').strip()
        if clean_part and clean_part.upper() != "NA":
            materials_list.append(clean_part)
             
    material_lower = material_str.lower()
    is_sustainable = any(k in material_lower for k in SUSTAINABLE_KEYWORDS)
    is_breathable = any(k in material_lower for k in BREATHABLE_KEYWORDS)
    
    return materials_list, is_sustainable, is_breathable

def clean_html_description(html_text):
    """Removes HTML tags and cleans description text."""
    if not html_text:
        return ""
    
    try:
        # Use BeautifulSoup to parse and extract text
        soup = BeautifulSoup(html_text, 'html.parser')
        text = soup.get_text(separator=' ', strip=True)
        # Unescape HTML entities
        text = unescape(text)
        # Clean up multiple spaces
        text = re.sub(r'\s+', ' ', text).strip()
        return text
    except Exception as e:
        # Fallback: simple regex removal
        text = re.sub(r'<[^>]+>', '', html_text)
        text = unescape(text)
        text = re.sub(r'\s+', ' ', text).strip()
        return text

def map_gender(gender_str):
    """Maps English gender to German."""
    if not gender_str:
        return "Unisex"
    
    gender_lower = gender_str.lower()
    # Check women first to avoid 'women' matching the 'men' substring
    if "women" in gender_lower or "woman" in gender_lower or "female" in gender_lower:
        return "Damen"
    elif "men" in gender_lower or "male" in gender_lower:
        return "Herren"
    elif "boys" in gender_lower or "girls" in gender_lower or "kids" in gender_lower:
        return "Kinder"
    else:
        return "Unisex"

def simplify_category(article_type, sub_category=""):
    """Maps article type to simplified category (similar to Product.simplifyCategory)."""
    if not article_type:
        return "Uncategorized", sub_category or ""
    
    cat_lower = article_type.lower()
    sub_lower = (sub_category or "").lower()
    
    # Socks
    if "sock" in cat_lower:
        return "Socken", sub_category or ""
    
    # Underwear
    underwear_keywords = ["slip", "panties", "briefs", "boxer", "underwear", "unterwäsche", "lingerie", "bh", "bra", "body"]
    if any(kw in cat_lower for kw in underwear_keywords):
        return "Unterwäsche", sub_category or ""
    
    # Swimwear
    swimwear_keywords = ["bikini", "bade", "swim", "schwimm"]
    if any(kw in cat_lower for kw in swimwear_keywords):
        return "Bademode", sub_category or ""
    
    # Accessories
    accessories_keywords = ["tasche", "bag", "rucksack", "schal", "scarf", "tuch", "mütze", "hat", "cap", "beanie", 
                           "handschuhe", "gloves", "gürtel", "belt", "schirm", "umbrella", "accessoire", "brille", "sunglasses"]
    if any(kw in cat_lower for kw in accessories_keywords):
        return "Accessoires", sub_category or ""
    
    # Tops
    tops_keywords = ["t-shirt", "tshirt", "top", "shirt", "polo", "camisole", "tank"]
    if any(kw in cat_lower for kw in tops_keywords):
        return "T-Shirt/Top", sub_category or ""
    
    # Shirts/Blouses
    shirt_keywords = ["hemd", "bluse", "blouse", "shirt"]
    if any(kw in cat_lower for kw in shirt_keywords) and "t-shirt" not in cat_lower:
        return "Hemd/Bluse", sub_category or ""
    
    # Pants
    pants_keywords = ["hose", "trousers", "pants", "jeans", "leggings", "jogger", "chino", "pantalon"]
    if any(kw in cat_lower for kw in pants_keywords):
        return "Hose", sub_category or ""
    
    # Shorts
    if "short" in cat_lower:
        return "Shorts", sub_category or ""
    
    # Skirt
    skirt_keywords = ["rock", "skirt", "skort"]
    if any(kw in cat_lower for kw in skirt_keywords):
        return "Rock", sub_category or ""
    
    # Dress
    dress_keywords = ["kleid", "dress", "jumpsuit", "overall"]
    if any(kw in cat_lower for kw in dress_keywords):
        return "Kleid/Jumpsuit", sub_category or ""
    
    # Jacket
    jacket_keywords = ["jack", "mantel", "coat", "blazer", "parka", "vest", "weste", "cardigan"]
    if any(kw in cat_lower for kw in jacket_keywords):
        return "Jacke/Mantel", sub_category or ""
    
    # Sweater
    sweater_keywords = ["pullover", "sweater", "sweatshirt", "hoodie", "strick", "knit"]
    if any(kw in cat_lower for kw in sweater_keywords):
        return "Pullover/Sweatshirt", sub_category or ""
    
    # Sleepwear
    sleep_keywords = ["pyjama", "schlaf", "night", "sleep", "loungewear"]
    if any(kw in cat_lower for kw in sleep_keywords):
        return "Nachtwäsche", sub_category or ""
    
    # Baby
    baby_keywords = ["strampler", "bodysuit", "baby"]
    if any(kw in cat_lower for kw in baby_keywords):
        return "Babykleidung", sub_category or ""
    
    # Default: capitalize and return
    return article_type.capitalize(), sub_category or ""

def map_season(season_str):
    """Maps season to German."""
    if not season_str:
        return []
    
    season_lower = season_str.lower()
    seasons = []
    
    if "spring" in season_lower or "frühling" in season_lower:
        seasons.append("Übergang")
    if "summer" in season_lower or "sommer" in season_lower:
        seasons.append("Sommer")
    if "autumn" in season_lower or "fall" in season_lower or "herbst" in season_lower:
        seasons.append("Übergang")
    if "winter" in season_lower or "winter" in season_lower:
        seasons.append("Winter")
    
    return seasons if seasons else []

def create_embedding_text(item_data):
    """Creates embedding text optimized for CLIP embeddings."""
    parts = []
    
    # Gender
    gender = item_data.get('gender', '')
    if gender:
        parts.append(gender)
    
    # Title
    title = item_data.get('title', '')
    if title:
        parts.append(title)
    
    # Color
    color = item_data.get('color', '')
    if color:
        parts.append(color)
    
    # Style tags
    styles = item_data.get('attributes', {}).get('style', [])
    if styles:
        parts.extend(styles)
    
    # Materials
    materials = item_data.get('materials', {}).get('list', [])
    if materials:
        parts.extend(materials)
    
    # Fit tags
    fits = item_data.get('attributes', {}).get('fit', [])
    if fits:
        parts.extend(fits)
    
    # Deduplicate words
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

def create_embedding_text_style(item_data):
    """Creates style-only embedding text without category information (Gender/Title).
    
    This embedding focuses on aesthetic/style aspects without category bias.
    Structure: Color + Style Tags + Fit Tags + Materials
    """
    parts = []
    
    # Color
    color = item_data.get('attributes', {}).get('color', '')
    if color:
        # Handle both string and list formats
        if isinstance(color, list):
            parts.extend([str(c) for c in color if c])
        else:
            parts.append(str(color))
    
    # Style tags
    styles = item_data.get('attributes', {}).get('style', [])
    if styles:
        parts.extend([str(s) for s in styles if s])
    
    # Fit tags
    fits = item_data.get('attributes', {}).get('fit', [])
    if fits:
        parts.extend([str(f) for f in fits if f])
    
    # Materials
    materials = item_data.get('materials', {}).get('list', [])
    if materials:
        parts.extend([str(m) for m in materials if m])
    
    # Add "Fashion aesthetic" as a general style descriptor
    if parts:  # Only add if we have other parts
        parts.append("Fashion aesthetic")
    
    # Deduplicate words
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

def convert_http_to_https(url):
    """Konvertiert HTTP-URLs zu HTTPS."""
    if not url:
        return url
    if url.startswith('http://'):
        return url.replace('http://', 'https://', 1)
    return url

def check_url_availability(url, timeout=5):
    """
    Option A: Der "URL-Check" (Die schnelle, unsichere Methode)
    
    Vertraut darauf, dass die Myntra-Links (http://assets.myntassets.com/...) noch funktionieren.
    
    Vorgehen: 
    - Macht einen kurzen "Ping" (HEAD Request) an die URL
    - Antwort 200 OK? -> Behalte den Link (return True)
    - Fehler 404 oder anderer Fehler? -> Lösche das Produkt aus dem Datensatz (return False)
    """
    if not url:
        return False
    
    try:
        # Use HEAD request for quick check (schneller als GET, da kein Body geladen wird)
        response = requests.head(url, timeout=timeout, allow_redirects=True)
        
        # 200 OK means URL is available -> Produkt behalten
        if response.status_code == 200:
            return True
        
        # 404 Not Found oder anderer Fehler -> Produkt entfernen
        return False
        
    except requests.exceptions.RequestException:
        # Timeout, Connection Error, etc. -> Produkt entfernen
        return False

def transform_kaggle_item(data_dict, inr_to_eur_rate, check_urls=True):
    """Transforms a single Kaggle JSON item to app format."""
    try:
        data = data_dict.get('data', {})
        if not data:
            return None
        
        # Basic fields
        item_id = f"item_{data.get('id', 'unknown')}"
        title = data.get('productDisplayName') or data.get('variantName') or ""
        
        # Price conversion
        price_inr = data.get('discountedPrice') or data.get('price', 0)
        try:
            price_eur = float(price_inr) * inr_to_eur_rate
        except (ValueError, TypeError):
            price_eur = 0.0
        
        # Description
        desc_html = data.get('productDescriptors', {}).get('description', {}).get('value', '')
        description = clean_html_description(desc_html)
        if not description:
            # Generate basic description from product name and attributes
            attrs = data.get('articleAttributes', {})
            fabric = attrs.get('Fabric', '')
            fit = attrs.get('Fit', '')
            pattern = attrs.get('Pattern', '')
            desc_parts = [title]
            if fabric and fabric.upper() != "NA":
                desc_parts.append(f"Material: {fabric}")
            if fit and fit.upper() != "NA":
                desc_parts.append(f"Passform: {fit}")
            if pattern and pattern.upper() != "NA":
                desc_parts.append(f"Muster: {pattern}")
            description = ". ".join(desc_parts) + "."
        
        # Editorial text (Style Note) - emotionaler Verkaufstext
        style_note_html = data.get('productDescriptors', {}).get('style_note', {}).get('value', '')
        editorial_text = clean_html_description(style_note_html) if style_note_html else ""
        
        # Gender
        gender = map_gender(data.get('gender', ''))
        
        # Categories
        article_type = data.get('articleType', {}).get('typeName', '')
        sub_category = data.get('subCategory', {}).get('typeName', '')
        main_cat, sub_cat = simplify_category(article_type, sub_category)
        
        # Color
        color = data.get('baseColour', '') or ""
        
        # Attributes
        article_attrs = data.get('articleAttributes', {})
        usage = data.get('usage', '')
        display_categories = data.get('displayCategories', '')
        
        # Fit
        fit_str = article_attrs.get('Fit', '') or usage
        fits = extract_tags(fit_str, FITS)
        
        # Style
        style_text = f"{usage} {display_categories}"
        styles = extract_tags(style_text, STYLES)
        
        # Occasion
        occasion_str = article_attrs.get('Occasion', '') or usage
        occasions = extract_tags(occasion_str, OCCASIONS)
        
        # Season
        season_str = data.get('season', '')
        seasons = map_season(season_str)
        
        attributes = {
            "color": color.lower() if color else "",
            "fit": fits,
            "style": styles,
            "occasion": occasions,
            "season": seasons
        }
        
        # Materials - try multiple sources
        fabric = article_attrs.get('Fabric', '')
        # If Fabric is empty, try Fabric 2 or Fabric 3
        if not fabric or fabric.upper() == "NA":
            fabric = article_attrs.get('Fabric 2', '') or article_attrs.get('Fabric 3', '')
        
        # If still no fabric info, try materials_care_desc (primary source for material composition)
        if not fabric or fabric.upper() == "NA":
            materials_care_html = data.get('productDescriptors', {}).get('materials_care_desc', {}).get('value', '')
            if materials_care_html:
                # Clean HTML and extract material text
                materials_care_text = clean_html_description(materials_care_html)
                
                # Known material names to look for
                known_materials = {
                    'polyester': ['polyester'],
                    'cotton': ['cotton', 'baumwolle'],
                    'viscose': ['viscose', 'viskose'],
                    'linen': ['linen', 'leinen'],
                    'wool': ['wool', 'wolle'],
                    'silk': ['silk', 'seide'],
                    'nylon': ['nylon'],
                    'elastane': ['elastane', 'spandex', 'elasthan'],
                    'cashmere': ['cashmere', 'kaschmir'],
                    'leather': ['leather', 'leder'],
                    'rayon': ['rayon'],
                    'modal': ['modal'],
                    'lycra': ['lycra'],
                    'acrylic': ['acrylic', 'acryl'],
                    'polyamide': ['polyamide']
                }
                
                # Extract materials from text (look for patterns like "100% polyester" or "polyester")
                found_materials = []
                text_lower = materials_care_text.lower()
                
                # First, try to find materials with percentages (e.g., "100% polyester")
                percent_pattern = r'(\d+)\s*%\s*([a-zA-Z]+)'
                percent_matches = re.findall(percent_pattern, text_lower)
                for percent, mat in percent_matches:
                    mat_lower = mat.lower()
                    for mat_name, keywords in known_materials.items():
                        if any(kw in mat_lower for kw in keywords):
                            found_materials.append(mat_name.capitalize())
                            break
                
                # If no percentage matches, search for material keywords directly
                if not found_materials:
                    for mat_name, keywords in known_materials.items():
                        if any(kw in text_lower for kw in keywords):
                            found_materials.append(mat_name.capitalize())
                
                if found_materials:
                    fabric = ', '.join(found_materials)
        
        # If still no fabric info, try to extract from description
        if (not fabric or fabric.upper() == "NA") and description:
            # Look for common material keywords in description
            desc_lower = description.lower()
            material_keywords = {
                'cotton': ['cotton', 'baumwolle'],
                'polyester': ['polyester'],
                'viscose': ['viscose', 'viskose'],
                'linen': ['linen', 'leinen'],
                'wool': ['wool', 'wolle'],
                'silk': ['silk', 'seide'],
                'nylon': ['nylon'],
                'elastane': ['elastane', 'spandex', 'elasthan'],
                'cashmere': ['cashmere', 'kaschmir'],
                'leather': ['leather', 'leder']
            }
            found_materials = []
            for mat_name, keywords in material_keywords.items():
                if any(kw in desc_lower for kw in keywords):
                    found_materials.append(mat_name.capitalize())
            if found_materials:
                fabric = ', '.join(found_materials)
        
        mat_list, is_breath, is_sust = clean_material(fabric)
        
        materials = {
            "list": mat_list,
            "is_breathable": is_breath,
            "is_sustainable": is_sust
        }
        
        # Image link
        style_images = data.get('styleImages', {})
        image_link = ""
        if 'default' in style_images and 'imageURL' in style_images['default']:
            image_link = style_images['default']['imageURL']
        elif 'front' in style_images and 'imageURL' in style_images['front']:
            image_link = style_images['front']['imageURL']
        
        # Convert HTTP to HTTPS
        image_link = convert_http_to_https(image_link)
        
        # URL Check (Option A: Die schnelle, unsichere Methode)
        # Prüft ob Myntra-Bild-URLs noch funktionieren
        if check_urls and image_link:
            if not check_url_availability(image_link):
                # URL nicht verfügbar (404 oder anderer Fehler) -> Produkt aus Datensatz entfernen
                return None
        
        # Link
        landing_url = data.get('landingPageUrl', '')
        link = f"https://www.myntra.com/{landing_url}" if landing_url else ""
        # Convert HTTP to HTTPS (falls landing_url bereits vollständige URL ist)
        link = convert_http_to_https(link)
        
        # Additional images
        additional_images = []
        for view in ['left', 'right', 'search']:
            if view in style_images and 'imageURL' in style_images[view]:
                img_url = convert_http_to_https(style_images[view]['imageURL'])
                additional_images.append(img_url)
        
        # Build item
        item = {
            "id": item_id,
            "title": title,
            "price": round(price_eur, 2),
            "description": description,
            "gender": gender,
            "categories": {
                "main": main_cat,
                "sub": sub_cat
            },
            "attributes": attributes,
            "materials": materials,
            "image_link": image_link,
            "link": link
        }
        
        # Additional fields
        if data.get('brandName'):
            item["brand"] = data['brandName']
        if data.get('year'):
            item["year"] = data['year']
        if data.get('myntraRating'):
            item["rating"] = data['myntraRating']
        if article_attrs.get('Pattern') and article_attrs['Pattern'].upper() != "NA":
            item["pattern"] = article_attrs['Pattern']
        if article_attrs.get('Neck') and article_attrs['Neck'].upper() != "NA":
            item["neck_type"] = article_attrs['Neck']
        if article_attrs.get('Sleeve Length') and article_attrs['Sleeve Length'].upper() != "NA":
            item["sleeve_length"] = article_attrs['Sleeve Length']
        if data.get('ageGroup'):
            item["age_group"] = data['ageGroup']
        if additional_images:
            item["additional_images"] = additional_images
        if editorial_text:
            item["editorial_text"] = editorial_text
        
        # Create embedding text
        item["embedding_text"] = create_embedding_text(item)
        
        # Create style-only embedding text (without category/Gender/Title)
        item["embedding_text_style"] = create_embedding_text_style(item)
        
        return item
        
    except Exception as e:
        print(f"Error transforming item: {e}")
        return None

def transform_kaggle_data(input_dir, output_file, inr_to_eur_rate=DEFAULT_INR_TO_EUR, check_urls=True, max_files=None, random_selection=False):
    """Transforms all Kaggle JSON files to app format."""
    print(f"Transforming Kaggle dataset from {input_dir}...")
    print(f"INR to EUR rate: {inr_to_eur_rate}")
    print(f"URL checking: {'Enabled' if check_urls else 'Disabled'}")
    
    # Find all JSON files
    json_files = [f for f in os.listdir(input_dir) if f.endswith('.json')]
    total_files = len(json_files)
    
    # Sort files numerically by filename (e.g., 1163.json before 57896.json)
    def sort_key(filename):
        # Extract number from filename (e.g., "1163.json" -> 1163)
        try:
            return int(filename.replace('.json', ''))
        except ValueError:
            return float('inf')  # Put non-numeric filenames at the end
    
    json_files = sorted(json_files, key=sort_key)
    
    # Limit number of files if specified
    if max_files is not None and max_files > 0:
        if random_selection:
            # Zufällige Auswahl
            import random
            random.shuffle(json_files)
            json_files = json_files[:max_files]
            print(f"Found {total_files} JSON files, processing {len(json_files)} random files")
        else:
            # Die ersten X Dateien numerisch sortiert (z.B. 1163.json, 1164.json, ...)
            json_files = json_files[:max_files]
            print(f"Found {total_files} JSON files, processing first {len(json_files)} files (sorted numerically)")
    else:
        print(f"Found {len(json_files)} JSON files (sorted numerically)")
    
    processed_items = []
    skipped_count = 0
    error_count = 0
    
    # Create requests session for URL checking
    session = requests.Session()
    session.headers.update({
        'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36'
    })
    
    for json_file in tqdm(json_files, desc="Processing files"):
        file_path = os.path.join(input_dir, json_file)
        
        try:
            with open(file_path, 'r', encoding='utf-8') as f:
                data_dict = json.load(f)
            
            item = transform_kaggle_item(data_dict, inr_to_eur_rate, check_urls)
            
            if item:
                processed_items.append(item)
            else:
                skipped_count += 1
                
        except json.JSONDecodeError as e:
            print(f"Error parsing JSON file {json_file}: {e}")
            error_count += 1
        except Exception as e:
            print(f"Error processing file {json_file}: {e}")
            error_count += 1
    
    print(f"\nProcessed: {len(processed_items)} items")
    if check_urls:
        print(f"Skipped (URL nicht verfügbar/404): {skipped_count} items")
    else:
        print(f"Skipped (invalid/missing data): {skipped_count} items")
    print(f"Errors: {error_count} files")
    
    # Save output
    output_dir = os.path.dirname(output_file)
    if output_dir and not os.path.exists(output_dir):
        os.makedirs(output_dir)
    
    print(f"Writing {len(processed_items)} items to {output_file}...")
    with open(output_file, 'w', encoding='utf-8') as f:
        json.dump(processed_items, f, ensure_ascii=False, indent=2)
    
    print("Transformation complete!")

if __name__ == "__main__":
    parser = argparse.ArgumentParser(description="Transform Kaggle Fashion Dataset to App Format")
    parser.add_argument("--input_dir", type=str, 
                       default="data/raw/fashion-dataset/styles",
                       help="Directory containing Kaggle JSON files")
    parser.add_argument("--output_file", type=str,
                       default="data/kaggle_processed_structure.json",
                       help="Output JSON file path")
    parser.add_argument("--inr_to_eur", type=float,
                       default=DEFAULT_INR_TO_EUR,
                       help=f"INR to EUR conversion rate (default: {DEFAULT_INR_TO_EUR})")
    parser.add_argument("--no-url-check", action="store_true",
                       help="Disable URL availability checking")
    parser.add_argument("--max-files", type=int, default=None,
                       help="Limit number of JSON files to process (useful for testing)")
    parser.add_argument("--random", action="store_true",
                       help="Select files randomly instead of alphabetically (only with --max-files)")
    
    args = parser.parse_args()
    
    # Resolve paths relative to script directory
    script_dir = os.path.dirname(os.path.abspath(__file__))
    input_dir = os.path.join(script_dir, args.input_dir) if not os.path.isabs(args.input_dir) else args.input_dir
    output_file = os.path.join(script_dir, args.output_file) if not os.path.isabs(args.output_file) else args.output_file
    
    transform_kaggle_data(input_dir, output_file, args.inr_to_eur, check_urls=not args.no_url_check, 
                        max_files=args.max_files, random_selection=args.random)

