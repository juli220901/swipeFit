#!/usr/bin/env python3
"""
Awin CSV → SwipeFit products.json Pipeline
==========================================
Converts Awin affiliate product feeds (CSV) into the JSON format
expected by the SwipeFit iOS app, including CLIP embedding generation,
embedding fusion, and archetype scoring.

Usage:
    python awin_pipeline.py input.csv --output products.json
    python awin_pipeline.py input.csv --skip-embeddings   # Fast test run
    python awin_pipeline.py input.csv --skip-images        # Text embeddings only

    cp /Users/julius/Documents/Projekte/swipeFit/pipeline/products.json /Users/julius/Documents/Projekte/swipeFit/swiffit/swiffit/products.json
"""

import os
import sys
import re
import json
import math
import argparse
import csv
from io import BytesIO, StringIO

import pandas as pd
import numpy as np
from tqdm import tqdm

# ─────────────────────────────────────────────────────────────────
# CONFIGURATION
# ─────────────────────────────────────────────────────────────────

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
ARCHETYPES_CONFIG = os.path.join(SCRIPT_DIR, "archetypes_config.json")
CLIP_MODEL_ID = "openai/clip-vit-base-patch32"

# Embedding fusion weights (must sum to 1.0)
W_TEXT = 0.4
W_STYLE = 0.3
W_IMAGE = 0.3

# Archetype scoring
ARCHETYPE_TEMPERATURE = 0.01  # Lower = sharper softmax
ARCHETYPE_TOP_K = 3
ARCHETYPE_THRESHOLD = 0.1

# ─────────────────────────────────────────────────────────────────
# KEYWORD DICTIONARIES (from old pipeline, German + English)
# ─────────────────────────────────────────────────────────────────

STYLES = {
    "Sporty": ["sport", "athletic", "gym", "fitness", "jersey", "training", "active"],
    "Classic": ["classic", "klassisch", "timeless", "zeitlos", "traditional", "heritage"],
    "Casual": ["casual", "leger", "alltag", "relaxed", "everyday", "basic"],
    "Elegant": ["elegant", "schick", "festlich", "formal", "evening", "gala"],
    "Streetwear": ["street", "urban", "hip-hop", "skate", "grunge"],
    "Bohemian": ["boho", "bohemian", "hippie", "ethnic", "folk"],
    "Minimalist": ["minimal", "clean", "simple", "schlicht", "puristisch"],
    "Vintage": ["vintage", "retro", "nostalgic", "old-school"],
}

FITS = {
    "Slim Fit": ["slim fit", "skinny", "eng", "schmal", "tailliert", "fitted"],
    "Regular Fit": ["regular fit", "normal", "standard", "klassisch"],
    "Relaxed Fit": ["relaxed", "comfort", "bequem", "locker", "entspannt"],
    "Oversized": ["oversized", "oversize", "weit", "baggy", "boxy"],
    "Cropped": ["cropped", "kurz geschnitten", "bauchfrei", r"\bshort\b"],
    "Wide Leg": ["wide leg", "weites bein", "palazzo", "breites bein"],
    "Loose Fit": ["loose fit", "locker", "entspannt"],
}

OCCASIONS = {
    "Büro": ["büro", "office", "business", "arbeit", "meeting"],
    "Party": ["party", "feier", "club", "ausgehen", "fest", "cocktail"],
    "Freizeit": ["freizeit", "alltag", "casual", "zuhause", "relax", "wochenende", "urlaub"],
    "Sport": ["sport", "training", "fitness", "gym", "laufen", "running", "active", "outdoor"],
    "Formal": ["formal", "festlich", "gala", "hochzeit", "wedding", "abend"],
    "Beach": ["strand", "beach", "pool", "swim", "bade"],
    "Date": ["date", "verabredung", "romantic", "romantisch"],
}

SEASONS = {
    "Frühling": ["spring", "frühling", "leicht", "light"],
    "Sommer": ["summer", "sommer", "luftig", "airy", "cool"],
    "Herbst": ["autumn", "fall", "herbst"],
    "Winter": ["winter", "warm", "fleece", "daunen", "daunenjacke", "down jacket", "thermo"],
}

# Material keywords use word-boundary matching to prevent
# e.g. "Baumwolle" from also matching "Wolle"
KNOWN_MATERIALS = {
    "Baumwolle": ["baumwolle", "cotton"],
    "Polyester": ["polyester"],
    "Viskose": ["viskose", "viscose", "rayon"],
    "Leinen": ["leinen", "linen"],
    "Wolle": ["wolle", "wool", "merino"],
    "Seide": ["seide", "silk"],
    "Nylon": ["nylon", "polyamid", "polyamide"],
    "Elasthan": ["elasthan", "elastane", "spandex", "stretch", "lycra"],
    "Kaschmir": ["kaschmir", "cashmere"],
    "Leder": ["leder", "leather"],
    "Modal": ["modal"],
    "Acryl": ["acryl", "acrylic"],
    "Lyocell": ["lyocell", "tencel"],
}

COLORS = {
    "Schwarz": ["schwarz", "black", "dunkel"],
    "Weiß": ["weiß", "white", "hell", "creme"],
    "Grau": ["grau", "grey", "anthrazit", "silber"],
    "Blau": ["blau", "blue", "navy", "türkis", "indigo", "denim"],
    "Rot": ["rot", "red", "bordeaux", "rosé", "pink", "rosa"],
    "Grün": ["grün", "green", "oliv", "khaki", "mint"],
    "Gelb": ["gelb", "yellow", "senf", "gold"],
    "Braun": ["braun", "brown", "beige", "camel", "cognac", "taupe"],
    "Bunt": ["bunt", "multi", "gemustert", "print", "druck"],
}

# Prompts for zero-shot color classification (English for better CLIP performance)
COLOR_PROMPTS = {
    "Schwarz": "black",
    "Weiß": "white",
    "Grau": "grey",
    "Blau": "blue",
    "Rot": "red",
    "Grün": "green",
    "Gelb": "yellow",
    "Braun": "brown",
    "Bunt": "colorful multicolored",
}

BREATHABLE_KEYWORDS = [
    "leinen", "baumwolle", "airism", "atmungsaktiv", "viskose",
    "seide", "linen", "cotton", "viscose", "silk", "breathable",
]

# ─────────────────────────────────────────────────────────────────
# HELPER FUNCTIONS
# ─────────────────────────────────────────────────────────────────

def extract_tags(text: str, keyword_dict: dict) -> list:
    """Extract matching tags from text using keyword dictionary.
    
    Supports both substring matching (default) and regex patterns.
    """
    if not text:
        return []
    text_lower = text.lower()
    tags = []
    
    for tag, keywords in keyword_dict.items():
        for kw in keywords:
            # Check if keyword is a regex pattern (starts with ^ or contains special chars)
            if any(c in kw for c in r"\[]()|?*+{}"):
                if re.search(kw, text_lower):
                    tags.append(tag)
                    break
            # Simple substring match (allows compounds like "Sommerkleid")
            elif kw in text_lower:
                tags.append(tag)
                break
                
    return tags


def extract_materials(text: str) -> list:
    """Extract material names from text with smart exclusions."""
    if not text:
        return []
    text_lower = text.lower()
    found = []
    
    for mat_name, keywords in KNOWN_MATERIALS.items():
        # Special handling for Wolle to avoid matching Baumwolle
        if mat_name == "Wolle":
            # Negative lookbehind: matches "wolle" only if NOT preceded by "baum" or "schur" or "merino"
            # actually merino-wolle is wolle, schurwolle is wolle. 
            # But Baumwolle is NOT wolle.
            if re.search(r'(?<!baum)wolle', text_lower) or re.search(r'\bwool\b', text_lower):
                found.append(mat_name)
            continue
            
        for kw in keywords:
            if kw in text_lower:
                found.append(mat_name)
                break
                
    return list(set(found))  # Deduplicate


def is_breathable(materials: list, description: str = "") -> bool:
    """Check if materials or description suggest breathability."""
    combined = " ".join(materials).lower() + " " + (description or "").lower()
    return any(kw in combined for kw in BREATHABLE_KEYWORDS)


def map_gender(category_name: str, merchant_category: str = "") -> str:
    """Derive gender from category_name or merchant_category."""
    combined = (category_name + " " + merchant_category).lower()

    if any(kw in combined for kw in ["men's", "herren", "männer", "man ", "men "]):
        # Check it's not "women's" which also contains "men"
        if any(kw in combined for kw in ["women", "damen", "frauen"]):
            return "Damen"
        return "Herren"
    if any(kw in combined for kw in ["women", "damen", "frauen", "girl"]):
        return "Damen"
    if any(kw in combined for kw in ["kid", "kinder", "child", "jungen", "mädchen", "baby"]):
        return "Kinder"
    return "Unisex"


def simplify_category(merchant_category: str, product_name: str = "") -> tuple:
    """Map merchant category + product name to simplified app categories."""
    combined = (merchant_category + " " + product_name).lower().strip()

    if not combined:
        return ("Sonstiges", "")

    # Order matters: more specific first
    if any(kw in combined for kw in ["socken", "socks", "söckchen", "strümpfe"]):
        return ("Socken", merchant_category)

    uw_kw = ["slip", "panties", "briefs", "boxer", "underwear", "unterwäsche",
             "lingerie", "bh", "bra", "body", "periodenunterwäsche"]
    if any(kw in combined for kw in uw_kw):
        return ("Unterwäsche", merchant_category)

    if any(kw in combined for kw in ["bikini", "bade", "swim", "schwimm"]):
        return ("Bademode", merchant_category)

    acc_kw = ["tasche", "bag", "rucksack", "schal", "scarf", "tuch", "mütze",
              "hat", "cap", "beanie", "handschuhe", "gloves", "gürtel", "belt",
              "schirm", "umbrella", "accessoire", "brille", "sunglasses"]
    if any(kw in combined for kw in acc_kw):
        return ("Accessoires", merchant_category)

    if any(kw in combined for kw in ["t-shirt", "top", "shirt", "polo", "camisole", "tank"]):
        return ("T-Shirt/Top", merchant_category)

    if any(kw in combined for kw in ["hemd", "bluse", "blouse"]):
        return ("Hemd/Bluse", merchant_category)

    pants_kw = ["hose", "trousers", "pants", "jeans", "leggings", "jogger", "chino", "pantalon"]
    if any(kw in combined for kw in pants_kw):
        return ("Hose", merchant_category)

    if "short" in combined:
        return ("Shorts", merchant_category)

    if any(kw in combined for kw in ["rock", "skirt", "skort"]):
        return ("Rock", merchant_category)

    if any(kw in combined for kw in ["kleid", "dress", "jumpsuit", "overall"]):
        return ("Kleid/Jumpsuit", merchant_category)

    jack_kw = ["jack", "mantel", "coat", "blazer", "parka", "vest", "weste", "cardigan"]
    if any(kw in combined for kw in jack_kw):
        return ("Jacke/Mantel", merchant_category)

    sweater_kw = ["pullover", "sweater", "sweatshirt", "hoodie", "strick", "knit"]
    if any(kw in combined for kw in sweater_kw):
        return ("Pullover/Sweatshirt", merchant_category)

    if any(kw in combined for kw in ["pyjama", "schlaf", "night", "sleep", "loungewear"]):
        return ("Nachtwäsche", merchant_category)

    if any(kw in combined for kw in ["strampler", "bodysuit", "baby"]):
        return ("Babykleidung", merchant_category)

    if any(kw in combined for kw in ["schuh", "shoe", "sneaker", "boot", "sandale", "sandal", "slipper", "loafer"]):
        return ("Schuhe", merchant_category)

    return (merchant_category.strip() if merchant_category.strip() else "Sonstiges", "")


def parse_price(price_str) -> float:
    """Parse price from various formats (EUR4.95, 4.95, '4,95', etc.)."""
    if pd.isna(price_str) or price_str == "":
        return 0.0
    s = str(price_str).strip()
    # Remove currency prefixes
    s = re.sub(r'^[A-Z]{3}\s*', '', s)
    # Replace comma with dot for European format
    s = s.replace(',', '.')
    try:
        return float(s)
    except ValueError:
        return 0.0


def is_valid_category(row) -> bool:
    """Check if item belongs to a clothing category."""
    cat_name = str(row.get('category_name', '')).lower()
    merch_cat = str(row.get('merchant_category', '')).lower()
    custom_1 = str(row.get('custom_1', '')).lower()
    custom_2 = str(row.get('custom_2', '')).lower()
    
    # "Non Furniture" triggers "furniture" blacklist -> remove it
    if "non furniture" in custom_1:
        custom_1 = custom_1.replace("non furniture", "")
    if "non-furniture" in custom_1:
        custom_1 = custom_1.replace("non-furniture", "")
    
    # Combined string to check
    combined_cat = f"{cat_name} {merch_cat} {custom_1} {custom_2}"
    
    # Blacklist (Highest Priority)
    blacklist = ["furniture", "möbel", "homeware", "haushalt", "beauty", "food", "lifewear", 
                 "lebensmittel", "nutrition", "office", "schreibwaren", "stationery", 
                 "travel", "reisen", "gift", "geschenk", "skincare", "cosmetic",
                 "cleaning", "reinigung", "storage", "aufbewahrung", "electronics", "technik"]
                 
    if any(bl in combined_cat for bl in blacklist):
        return False

    # Whitelist keywords
    clothing_kw = ["clothing", "fashion", "mode", "bekleidung", "schuhe", "shoes", "accessoires", "accessories", "hosen", "pants", "shirt", "top", "jacke", "coat"]
    if any(kw in combined_cat for kw in clothing_kw):
        return True
        
    # Explicit merchant categories
    if merch_cat in ["herren", "damen", "men", "women", "kids", "kinder", "baby"]:
        return True
        
    # Default: strict rejection if not explicitly whitelisted
    return False


def collect_images(row) -> list:
    """Collect all available alternate images from CSV row."""
    images = []
    for col in ['alternate_image', 'alternate_image_two', 'alternate_image_three', 'alternate_image_four', 'large_image']:
        val = row.get(col, '')
        if pd.notna(val) and str(val).strip():
            images.append(str(val).strip())
    return images


# ─────────────────────────────────────────────────────────────────
# EMBEDDING TEXT GENERATION
# ─────────────────────────────────────────────────────────────────

def create_embedding_text(item: dict) -> str:
    """
    Creates embedding text for CLIP.
    Structure: Gender + Title + Color + Style + Materials + Fit
    """
    parts = []

    gender = item.get('gender', '')
    if gender:
        parts.append(gender)

    title = item.get('title', '')
    if title:
        parts.append(title)

    color = item.get('attributes', {}).get('color', '')
    if color:
        parts.append(color)

    styles = item.get('attributes', {}).get('style', [])
    if styles:
        parts.extend(styles)

    materials = item.get('materials', {}).get('list', [])
    if materials:
        parts.extend(materials)

    fits = item.get('attributes', {}).get('fit', [])
    if fits:
        parts.extend(fits)

    # Deduplicate words while preserving order
    text = " ".join(str(p) for p in parts if p)
    seen = set()
    deduped = []
    for w in text.split():
        if w.lower() not in seen:
            seen.add(w.lower())
            deduped.append(w)

    return " ".join(deduped)


def create_embedding_text_style(item: dict) -> str:
    """
    Creates style-only embedding text (no gender/title to avoid category bias).
    Structure: Color + Style + Fit + Materials + "Fashion aesthetic"
    """
    parts = []

    color = item.get('attributes', {}).get('color', '')
    if color:
        parts.append(color)

    styles = item.get('attributes', {}).get('style', [])
    if styles:
        parts.extend(styles)

    fits = item.get('attributes', {}).get('fit', [])
    if fits:
        parts.extend(fits)

    materials = item.get('materials', {}).get('list', [])
    if materials:
        parts.extend(materials)

    if parts:
        parts.append("Fashion aesthetic")

    text = " ".join(str(p) for p in parts if p)
    seen = set()
    deduped = []
    for w in text.split():
        if w.lower() not in seen:
            seen.add(w.lower())
            deduped.append(w)

    return " ".join(deduped)


# ─────────────────────────────────────────────────────────────────
# STEP 1: CSV → Structured JSON
# ─────────────────────────────────────────────────────────────────

def parse_csv(csv_path: str, filter_in_stock: bool = True) -> list:
    """Parse Awin CSV file into list of structured product dicts."""
    print(f"\n📥 Reading CSV: {csv_path}")

    df = pd.read_csv(csv_path, encoding='utf-8', dtype=str, on_bad_lines='skip')
    print(f"   Raw rows: {len(df)}")

    # Filter in-stock products
    if filter_in_stock and 'in_stock' in df.columns:
        before = len(df)
        df = df[df['in_stock'].astype(str) == '1']
        print(f"   After in_stock filter: {len(df)} (removed {before - len(df)})")

    items = []
    skipped = 0
    seen_images = set()

    for idx, row in tqdm(df.iterrows(), total=len(df), desc="   Parsing rows"):
        try:
            # ── Required fields ──
            product_name = str(row.get('product_name', '')).strip()
            merchant_name = str(row.get('merchant_name', '')).strip()
            if merchant_name == 'nan': merchant_name = ''
            
            # Smart Image Selection
            img_merch = str(row.get('merchant_image_url', '')).strip()
            img_aw = str(row.get('aw_image_url', '')).strip()
            img_large = str(row.get('large_image', '')).strip()
            
            image_url = ""
            # Priority: merchant > large > aw (unless dummy/gif)
            candidates = [img_merch, img_large, img_aw]
            for img in candidates:
                if img and img != 'nan' and 'noimage.gif' not in img:
                    image_url = img
                    break
            
            # ── Bugatti Feed Fix (Column Shift) ──
            brand_val = str(row.get('brand_name', '')).strip()
            colour_val = str(row.get('colour', '')).strip()
            condition_val = str(row.get('condition', '')).strip()

            # If no valid image found, but 'brand_name' looks like a URL
            if (not image_url) and brand_val.startswith('http'):
                image_url = brand_val
                brand_name = colour_val
                color = condition_val
            else:
                brand_name = brand_val
                color = colour_val
            
            # ── Extract Categories Early for Filtering/Debugging ──
            category_name = str(row.get('category_name', '')).strip()
            if category_name == 'nan': category_name = ''
            
            merchant_cat = str(row.get('merchant_category', '')).strip()
            if merchant_cat == 'nan': merchant_cat = ''
            
            custom_1 = str(row.get('custom_1', '')).strip()
            if custom_1 == 'nan': custom_1 = ''

            custom_2 = str(row.get('custom_2', '')).strip()
            if custom_2 == 'nan': custom_2 = ''

            # Fallback for empty category
            # Check custom_1 then custom_2
            cust_path = custom_1 if custom_1 else custom_2
            
            if not category_name and cust_path:
                 parts = cust_path.split('/')
                 if len(parts) > 1:
                     category_name = parts[-1]
                     if not merchant_cat or re.search(r'\d', merchant_cat):
                         merchant_cat = parts[0]
            
            cat_path = str(row.get('merchant_product_category_path', '')).strip()
            if cat_path == 'nan': cat_path = ''
            
            if not product_name or not image_url or image_url == 'nan':
                skipped += 1
                continue
            
            # ── Category Filter (Clothing only) ──
            # Update row with potentially fixed categories for the filter function
            # (Note: is_valid_category reads from row, so we might need to pass explicit vars or trust it reads original row. We should ideally update is_valid_category to take vars, but for now let's pass modified row or check vars directly)
            
            # Check validity using extracted vars manually to be safe or update row
            # Let's rely on is_valid_category but practically we should check against our cleaner vars
            # But is_valid_category pulls from row. Let's patch row wrapper or just duplicate check logic?
            # actually better: update is_valid_category to take args, OR just define a helper here.
            # simpler: verify if custom_1 in row is enough (yes it is).
            
            if not is_valid_category(row):
                 # Fallback check with our cleaned variables
                 combined = f"{category_name} {merchant_cat} {custom_1} {custom_2}".lower()
                 blacklist = ["furniture", "möbel", "homeware", "haushalt", "beauty", "food", "lifewear", "lebensmittel", "nutrition", "office", "schreibwaren", "stationery", "travel", "reisen", "gift", "geschenk", "skincare", "cosmetic", "cleaning", "reinigung", "storage", "aufbewahrung", "electronics", "technik"]
                 whitelist = ["clothing", "fashion", "mode", "bekleidung", "schuhe", "shoes", "accessoires", "accessories", "hosen", "pants", "shirt", "top", "jacke", "coat", "jeans"]
                 
                 is_valid = False
                 if not any(bl in combined for bl in blacklist):
                     if any(wl in combined for wl in whitelist):
                         is_valid = True
                     elif merchant_cat.lower() in ["herren", "damen", "men", "women", "kids", "kinder", "baby"]:
                         is_valid = True
                 
                 if not is_valid:
                    skipped += 1
                    continue

            
            # ── Deduplication (Merge Variants) ──
            # Many fashion feeds list sizes as separate rows with identical images.
            # For a discovery app, we only want one visual representation.
            if image_url in seen_images:
                skipped += 1
                continue
            seen_images.add(image_url)

            # ── IDs ──
            aw_id = str(row.get('aw_product_id', '')).strip()
            merchant_id = str(row.get('merchant_product_id', '')).strip()
            item_id = aw_id if aw_id and aw_id != 'nan' else merchant_id

            # ── Price ──
            price = parse_price(row.get('search_price'))

            # ── Description ──
            description = str(row.get('description', '')).strip()
            if description == 'nan':
                description = ''
            short_desc = str(row.get('product_short_description', '')).strip()
            if short_desc == 'nan':
                short_desc = ''

            # ── Categories & Gender ──
            # (Already extracted above)

            # 1. Try to get gender from Category/Merchant Category (Most reliable)
            gender = map_gender(category_name, merchant_cat)
            
            # 2. Check custom path for gender hints
            if gender == "Unisex" and cust_path:
                 gender = map_gender(cust_path, "")            
            # 2. If Category yielded 'Unisex', check if custom_5 has specific info (BUT ignore 'unisex')
            if gender == "Unisex":
                custom_gender = str(row.get('custom_5', '')).strip()
                if custom_gender and custom_gender.lower() != 'nan' and custom_gender.lower() != 'unisex':
                     # Try to map 'Herren'/'Damen' from custom field if it's specific
                     # e.g. if custom_5 said "Mens", we'd want to pick it up.
                     # But since it mostly says "unisex", this block rarely triggers, which is correct.
                     mapped_custom = map_gender(custom_gender, "")
                     if mapped_custom != "Unisex":
                         gender = mapped_custom

            # 3. If still Unisex, check Title for "Herren"/"Damen" prefix
            if gender == "Unisex":
                 if re.search(r'\b(herren|men|männers)\b', product_name.lower()):
                     gender = "Herren"
                 elif re.search(r'\b(damen|women|frauen)\b', product_name.lower()):
                     gender = "Damen"
            main_cat, sub_cat = simplify_category(merchant_cat, product_name)

            # ── Color ──
            # We already set 'color' based on shift logic above, but if it wasn't shifted,
            # we need to ensure it's set correctly.
            if not color and not brand_val.startswith('http'):
                 color = colour_val
            if color == 'nan':
                color = ''
            
            # Infer color if missing
            if not color:
                color_tags = extract_tags(f"{product_name} {description}", COLORS)
                if color_tags:
                    color = color_tags[0]  # Take first found color

            # ── Brand ──
            # brand_name is already set in the shift logic or fallback
            if brand_name == 'nan': brand_name = ''
            
            # merchant_name is already extracted at top
            
            if not brand_name and merchant_name:
                brand_name = merchant_name
            # If no brand, use merchant name
                brand = merchant_name

            # ── Materials (extract from description + specifications) ──
            specs = str(row.get('specifications', '')).strip()
            if specs == 'nan':
                specs = ''
            
            custom_materials = str(row.get('custom_4', '')).strip()
            if custom_materials == 'nan': custom_materials = ''
            
            # Check custom_6 too (seen in Bugatti feed)
            if not custom_materials:
                custom_materials = str(row.get('custom_6', '')).strip()
                if custom_materials == 'nan': custom_materials = ''

            # Prioritize explicit material composition in custom_4/6
            material_text = f"{custom_materials} {description} {specs} {product_name}"
            materials_list = extract_materials(material_text)
            breathable = is_breathable(materials_list, description)

            # ── Tags (from description + name) ──
            tag_text = f"{product_name} {description} {short_desc} {merchant_cat}"
            style_tags = extract_tags(tag_text, STYLES)
            fit_tags = extract_tags(tag_text, FITS)
            occasion_tags = extract_tags(tag_text, OCCASIONS)
            season_tags = extract_tags(tag_text, SEASONS)

            # ── Links ──
            affiliate_link = str(row.get('aw_deep_link', '')).strip()
            if affiliate_link == 'nan':
                affiliate_link = ''
            merchant_link = str(row.get('merchant_deep_link', '')).strip()
            if merchant_link == 'nan':
                merchant_link = ''
            link = affiliate_link or merchant_link

            # ── Additional images ──
            additional_images = collect_images(row)

            # ── Discount info ──
            rrp_price = parse_price(row.get('rrp_price'))
            saving = str(row.get('saving', '')).strip()
            savings_pct = str(row.get('savings_percent', '')).strip()

            # ── Condition ──
            condition = str(row.get('condition', 'new')).strip()
            if condition == 'nan':
                condition = 'new'

            # ── Delivery cost ──
            delivery_cost_raw = str(row.get('delivery_cost', '')).strip()
            delivery_cost = parse_price(delivery_cost_raw) if delivery_cost_raw != 'nan' else None

            # ── Currency ──
            currency = str(row.get('currency', 'EUR')).strip()
            if currency == 'nan':
                currency = 'EUR'

            # ── Build structured item ──
            item = {
                "id": f"awin_{item_id}",
                "title": product_name,
                "price": round(price, 2),
                "description": description,
                "gender": gender,
                "categories": {
                    "main": main_cat,
                    "sub": sub_cat,
                },
                "attributes": {
                    "color": color.lower() if color else "",
                    "fit": fit_tags,
                    "style": style_tags,
                    "occasion": occasion_tags,
                    "season": season_tags,
                },
                "materials": {
                    "list": materials_list,
                    "is_breathable": breathable,
                    "is_sustainable": False,  # Not available in CSV
                },
                "image_link": image_url,
                "link": link,
                "brand": brand_name,
                "embedding": [],  # Will be filled by CLIP
                # ── Extra fields (not yet used in app, but stored) ──
                "merchant_name": merchant_name,
                "additional_images": additional_images,
                "condition": condition,
                "currency": currency,
            }

            # Optional discount fields
            if rrp_price and rrp_price > price:
                item["rrp_price"] = round(rrp_price, 2)
            if saving and saving != 'nan' and saving != '':
                item["saving"] = saving
            if savings_pct and savings_pct != 'nan' and savings_pct != '':
                item["savings_percent"] = savings_pct
            if delivery_cost is not None:
                item["delivery_cost"] = round(delivery_cost, 2)

            items.append(item)

        except Exception as e:
            print(f"   ⚠️  Error parsing row: {e}")
            skipped += 1
            continue

    print(f"\n   ✅ Parsed {len(items)} products (skipped {skipped})")
    return items


# ─────────────────────────────────────────────────────────────────
# STEP 2: CLIP Embeddings (Text + Image)
# ─────────────────────────────────────────────────────────────────

def load_clip_model():
    """Load CLIP model and processor."""
    import torch
    from transformers import CLIPProcessor, CLIPModel

    # Device setup
    if torch.backends.mps.is_available():
        device = "mps"
    elif torch.cuda.is_available():
        device = "cuda"
    else:
        device = "cpu"

    print(f"\n🧠 Loading CLIP model: {CLIP_MODEL_ID} (device: {device})")
    model = CLIPModel.from_pretrained(CLIP_MODEL_ID).to(device)
    processor = CLIPProcessor.from_pretrained(CLIP_MODEL_ID)
    model.eval()

    return model, processor, device


def generate_text_embeddings(items: list, model, processor, device) -> list:
    """Generate CLIP text embeddings (standard + style) for all items."""
    import torch

    print(f"\n📝 Generating text embeddings for {len(items)} items...")

    for item in tqdm(items, desc="   Text embeddings"):
        try:
            # ── Standard embedding ──
            emb_text = create_embedding_text(item)
            item['embedding_text'] = emb_text  # Keep for debugging

            if emb_text:
                inputs = processor(text=[emb_text], return_tensors="pt",
                                   padding=True, truncation=True).to(device)
                with torch.no_grad():
                    features = model.get_text_features(**inputs)
                
                # Handle potential object return type
                if hasattr(features, 'text_embeds'):
                    features = features.text_embeds
                elif hasattr(features, 'pooler_output'):
                    features = features.pooler_output

                features = features / features.norm(p=2, dim=-1, keepdim=True)
                item['embedding'] = features.cpu().numpy().tolist()[0]
            else:
                # Fallback: use title
                inputs = processor(text=[item['title']], return_tensors="pt",
                                   padding=True, truncation=True).to(device)
                with torch.no_grad():
                    features = model.get_text_features(**inputs)
                
                # Handle potential object return type
                if hasattr(features, 'text_embeds'):
                    features = features.text_embeds
                elif hasattr(features, 'pooler_output'):
                    features = features.pooler_output

                features = features / features.norm(p=2, dim=-1, keepdim=True)
                item['embedding'] = features.cpu().numpy().tolist()[0]

            # ── Style-only embedding ──
            style_text = create_embedding_text_style(item)
            item['embedding_text_style'] = style_text

            if style_text:
                inputs = processor(text=[style_text], return_tensors="pt",
                                   padding=True, truncation=True).to(device)
                with torch.no_grad():
                    features = model.get_text_features(**inputs)
                
                # Handle potential object return type
                if hasattr(features, 'text_embeds'):
                    features = features.text_embeds
                elif hasattr(features, 'pooler_output'):
                    features = features.pooler_output

                features = features / features.norm(p=2, dim=-1, keepdim=True)
                item['embedding_style'] = features.cpu().numpy().tolist()[0]

        except Exception as e:
            print(f"   ⚠️  Text embedding error for {item.get('id')}: {e}")
            continue

    embedded = sum(1 for i in items if i.get('embedding'))
    print(f"   ✅ Generated {embedded}/{len(items)} text embeddings")
    return items


def generate_image_embeddings(items: list, model, processor, device) -> list:
    """Generate CLIP image embeddings by downloading product images."""
    import torch
    import requests
    from PIL import Image

    print(f"\n🖼️  Generating image embeddings for {len(items)} items...")

    session = requests.Session()
    session.headers.update({
        'User-Agent': 'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) '
                      'AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36'
    })

    success = 0
    failed = 0

    for item in tqdm(items, desc="   Image embeddings"):
        try:
            image_url = item.get('image_link', '')
            if not image_url:
                failed += 1
                continue

            response = session.get(image_url, timeout=15)
            if response.status_code != 200:
                print(f"   ⚠️  Image download failed for {item.get('id')}: HTTP {response.status_code}")
                failed += 1
                continue

            image = Image.open(BytesIO(response.content)).convert("RGB")

            inputs = processor(images=image, return_tensors="pt").to(device)
            with torch.no_grad():
                features = model.get_image_features(**inputs)
            
            # Handle potential object return type
            if hasattr(features, 'image_embeds'):
                features = features.image_embeds
            elif hasattr(features, 'pooler_output'):
                features = features.pooler_output
            
            features = features / features.norm(p=2, dim=-1, keepdim=True)
            item['image_embedding'] = features.cpu().numpy().tolist()[0]
            success += 1

        except Exception as e:
            print(f"   ⚠️  Image error for {item.get('id')}: {e}")
            failed += 1
            continue

    print(f"   ✅ Image embeddings: {success} success, {failed} failed")
    return items


def predict_missing_colors(items: list, model, processor, device) -> list:
    """Infer missing colors from image embeddings using CLIP zero-shot classification."""
    import torch
    
    # Check if there are items needing color prediction
    missing_count = sum(1 for i in items if not i['attributes']['color'] and i.get('image_embedding'))
    if missing_count == 0:
        return items

    print(f"\n🎨 Inferring colors for {missing_count} items from images...")

    # Prepare text prompts
    color_labels = list(COLOR_PROMPTS.keys())
    prompts = [f"a photo of a {COLOR_PROMPTS[c]} clothing item" for c in color_labels]
    
    # Generate text embeddings for color prompts
    inputs = processor(text=prompts, return_tensors="pt", padding=True).to(device)
    with torch.no_grad():
        text_features = model.get_text_features(**inputs)
    
    # Handle potential object return type
    if hasattr(text_features, 'text_embeds'):
        text_features = text_features.text_embeds
    elif hasattr(text_features, 'pooler_output'):
        text_features = text_features.pooler_output

    text_features = text_features / text_features.norm(p=2, dim=-1, keepdim=True)
    text_features = text_features.cpu().numpy()

    inferred = 0
    for item in items:
        if not item['attributes']['color'] and item.get('image_embedding'):
            img_emb = np.array(item['image_embedding'])
            
            # Cosine similarity
            scores = img_emb @ text_features.T
            best_idx = np.argmax(scores)
            best_score = scores[best_idx]
            
            # Threshold to avoid random guesses (0.2 is conservative for CLIP)
            if best_score > 0.22:
                predicted_color = color_labels[best_idx]
                item['attributes']['color'] = predicted_color.lower()
                # print(f"   Dataset: {item['title'][:30]}... -> {predicted_color} ({best_score:.2f})")
                inferred += 1
                
    print(f"   ✅ Inferred colors for {inferred} items")
    return items


# ─────────────────────────────────────────────────────────────────
# STEP 3: Embedding Fusion
# ─────────────────────────────────────────────────────────────────

def fuse_embeddings(items: list) -> list:
    """Fuse text, style, and image embeddings into a single embedding vector."""
    print(f"\n🔀 Fusing embeddings...")

    stats = {
        'text_style_image': 0,
        'text_style': 0,
        'text_image': 0,
        'style_image': 0,
        'text_only': 0,
        'style_only': 0,
        'image_only': 0,
        'none': 0,
    }

    for item in items:
        text_vec = item.get('embedding')
        style_vec = item.get('embedding_style')
        img_vec = item.get('image_embedding')

        hybrid = None

        if text_vec and style_vec and img_vec:
            # All three available
            v = W_TEXT * np.array(text_vec) + W_STYLE * np.array(style_vec) + W_IMAGE * np.array(img_vec)
            norm = np.linalg.norm(v)
            hybrid = (v / norm).tolist() if norm > 0 else v.tolist()
            stats['text_style_image'] += 1

        elif text_vec and style_vec:
            v = 0.6 * np.array(text_vec) + 0.4 * np.array(style_vec)
            norm = np.linalg.norm(v)
            hybrid = (v / norm).tolist() if norm > 0 else v.tolist()
            stats['text_style'] += 1

        elif text_vec and img_vec:
            v = 0.5 * np.array(text_vec) + 0.5 * np.array(img_vec)
            norm = np.linalg.norm(v)
            hybrid = (v / norm).tolist() if norm > 0 else v.tolist()
            stats['text_image'] += 1

        elif style_vec and img_vec:
            v = 0.5 * np.array(style_vec) + 0.5 * np.array(img_vec)
            norm = np.linalg.norm(v)
            hybrid = (v / norm).tolist() if norm > 0 else v.tolist()
            stats['style_image'] += 1

        elif text_vec:
            hybrid = text_vec
            stats['text_only'] += 1

        elif style_vec:
            hybrid = style_vec
            stats['style_only'] += 1

        elif img_vec:
            hybrid = img_vec
            stats['image_only'] += 1

        else:
            stats['none'] += 1

        if hybrid:
            item['embedding'] = hybrid

    print("   Fusion stats:")
    for k, v in stats.items():
        if v > 0:
            print(f"     {k}: {v}")

    return items


# ─────────────────────────────────────────────────────────────────
# STEP 4: Archetype Scoring
# ─────────────────────────────────────────────────────────────────

def generate_archetype_scores(items: list, model, processor, device) -> list:
    """Generate archetype scores using CLIP Zero-Shot Classification."""
    import torch
    from scipy.special import softmax

    # Load archetype config
    if not os.path.exists(ARCHETYPES_CONFIG):
        print(f"   ⚠️  Archetype config not found: {ARCHETYPES_CONFIG}, skipping.")
        return items

    with open(ARCHETYPES_CONFIG, 'r', encoding='utf-8') as f:
        archetypes = json.load(f)

    print(f"\n🏷️  Generating archetype scores ({len(archetypes)} archetypes)...")

    # Pre-compute anchor vectors (ensemble of prompts per archetype)
    archetype_vectors = {}
    for name, prompts in archetypes.items():
        if not isinstance(prompts, list):
            prompts = [prompts]

        embeddings = []
        for prompt in prompts:
            inputs = processor(text=[prompt], return_tensors="pt",
                               padding=True, truncation=True).to(device)
            with torch.no_grad():
                features = model.get_text_features(**inputs)
                
                # Handle potential object return type
                if hasattr(features, 'text_embeds'):
                    features = features.text_embeds
                elif hasattr(features, 'pooler_output'):
                    features = features.pooler_output

                features = features / features.norm(p=2, dim=-1, keepdim=True)
                embeddings.append(features.cpu().numpy()[0])

        avg = np.mean(embeddings, axis=0)
        norm = np.linalg.norm(avg)
        archetype_vectors[name] = avg / norm if norm > 0 else avg
        print(f"   ✓ {name}: {len(prompts)} prompts → anchor vector")

    # Score each product
    scored = 0
    for item in tqdm(items, desc="   Archetype scoring"):
        try:
            # Use 80% image + 20% text for style detection
            img_emb = item.get('image_embedding')
            text_emb = item.get('embedding')

            if img_emb and text_emb:
                img_v = np.array(img_emb)
                txt_v = np.array(text_emb)
                img_v = img_v / (np.linalg.norm(img_v) or 1)
                txt_v = txt_v / (np.linalg.norm(txt_v) or 1)
                product_vec = 0.8 * img_v + 0.2 * txt_v
                product_vec = product_vec / (np.linalg.norm(product_vec) or 1)
            elif text_emb:
                product_vec = np.array(text_emb)
                product_vec = product_vec / (np.linalg.norm(product_vec) or 1)
            elif img_emb:
                product_vec = np.array(img_emb)
                product_vec = product_vec / (np.linalg.norm(product_vec) or 1)
            else:
                continue

            # Cosine similarities
            raw_scores = {
                name: float(np.dot(product_vec, anchor))
                for name, anchor in archetype_vectors.items()
            }

            # Temperature-scaled softmax
            values = np.array(list(raw_scores.values()))
            normalized = softmax(values / ARCHETYPE_TEMPERATURE)

            norm_dict = {
                name: float(score)
                for name, score in zip(raw_scores.keys(), normalized)
            }

            # Keep top K above threshold
            sorted_scores = sorted(norm_dict.items(), key=lambda x: x[1], reverse=True)
            top = {}
            for name, score in sorted_scores[:ARCHETYPE_TOP_K]:
                if score > ARCHETYPE_THRESHOLD:
                    top[name] = round(score, 4)

            # Ensure at least one archetype
            if not top and sorted_scores:
                top[sorted_scores[0][0]] = round(sorted_scores[0][1], 4)

            item['archetype_scores'] = top
            scored += 1

        except Exception as e:
            continue

    print(f"   ✅ Scored {scored}/{len(items)} items with archetypes")
    return items


# ─────────────────────────────────────────────────────────────────
# STEP 5: Cleanup & Output
# ─────────────────────────────────────────────────────────────────

def cleanup_and_write(items: list, output_path: str):
    """Remove temporary fields and write final JSON."""
    print(f"\n📦 Cleaning up and writing output...")

    # Remove internal/temporary fields not needed by the app
    temp_fields = ['image_embedding', 'embedding_style',
                   'embedding_text', 'embedding_text_style']

    for item in items:
        for field in temp_fields:
            item.pop(field, None)

    # Write JSON
    with open(output_path, 'w', encoding='utf-8') as f:
        json.dump(items, f, indent=2, ensure_ascii=False)

    size_mb = os.path.getsize(output_path) / (1024 * 1024)
    print(f"   ✅ Written {len(items)} items to {output_path} ({size_mb:.1f} MB)")


# ─────────────────────────────────────────────────────────────────
# MAIN PIPELINE
# ─────────────────────────────────────────────────────────────────

def main():
    parser = argparse.ArgumentParser(
        description="Awin CSV → SwipeFit products.json Pipeline",
        formatter_class=argparse.RawDescriptionHelpFormatter,
        epilog="""
Examples:
  python awin_pipeline.py feed.csv                        # Full pipeline
  python awin_pipeline.py feed.csv --output products.json # Custom output path
  python awin_pipeline.py feed.csv --skip-embeddings      # CSV parsing only (fast)
  python awin_pipeline.py feed.csv --skip-images          # Text embeddings only (faster)
  python awin_pipeline.py feed.csv --include-out-of-stock # Include out-of-stock items
        """
    )

    parser.add_argument("csv_file", help="Path to Awin CSV feed file")
    parser.add_argument("--output", "-o", default=None,
                        help="Output JSON path (default: products.json in same dir as CSV)")
    parser.add_argument("--skip-embeddings", action="store_true",
                        help="Skip CLIP embedding generation (fast test run)")
    parser.add_argument("--skip-images", action="store_true",
                        help="Skip image embedding generation (text only)")
    parser.add_argument("--skip-archetypes", action="store_true",
                        help="Skip archetype score generation")
    parser.add_argument("--include-out-of-stock", action="store_true",
                        help="Include out-of-stock products")
    parser.add_argument("--max-items", type=int, default=None,
                        help="Limit number of items to process (for testing)")

    args = parser.parse_args()

    # Resolve output path
    if args.output:
        output_path = args.output
    else:
        csv_dir = os.path.dirname(os.path.abspath(args.csv_file))
        output_path = os.path.join(csv_dir, "products.json")

    print("=" * 60)
    print("  Awin CSV → SwipeFit products.json Pipeline")
    print("=" * 60)
    print(f"  Input:  {args.csv_file}")
    print(f"  Output: {output_path}")
    print(f"  Mode:   {'CSV only' if args.skip_embeddings else 'Text+Image' if not args.skip_images else 'Text only'}")
    print("=" * 60)

    # ── Step 1: Parse CSV ──
    items = parse_csv(args.csv_file, filter_in_stock=not args.include_out_of_stock)

    if not items:
        print("\n❌ No items parsed. Check your CSV file.")
        sys.exit(1)

    # Optional limit
    if args.max_items:
        items = items[:args.max_items]
        print(f"\n⚡ Limited to {len(items)} items (--max-items)")

    if args.skip_embeddings:
        print("\n⏭️  Skipping embeddings (--skip-embeddings)")
        cleanup_and_write(items, output_path)
        print("\n✅ Done! (no embeddings)")
        return

    # ── Step 2: Load CLIP model ──
    model, processor, device = load_clip_model()

    # ── Step 3: Text embeddings ──
    items = generate_text_embeddings(items, model, processor, device)

    # ── Step 4: Image embeddings ──
    if not args.skip_images:
        items = generate_image_embeddings(items, model, processor, device)
        # Infer missing colors from images
        items = predict_missing_colors(items, model, processor, device)

    # ── Step 5: Fuse embeddings ──
    items = fuse_embeddings(items)

    # ── Step 6: Archetype scoring ──
    if not args.skip_archetypes:
        items = generate_archetype_scores(items, model, processor, device)

    # ── Step 7: Cleanup & write ──
    cleanup_and_write(items, output_path)

    print("\n" + "=" * 60)
    print("  ✅ Pipeline complete!")
    print("=" * 60)
    print(f"\n  Copy {output_path} to your Xcode project:")
    print(f"  cp {output_path} /path/to/swiffit/swiffit/products.json")


if __name__ == "__main__":
    main()
