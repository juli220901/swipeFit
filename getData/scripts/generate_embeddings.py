import torch
from transformers import CLIPProcessor, CLIPModel
from PIL import Image
import requests
import pandas as pd
import json
import os
from io import BytesIO
from tqdm import tqdm

def generate_embeddings():
    # Configuration
    DATA_PATH = "getData/data/daten_bereinigt.csv"
    OUTPUT_PATH = "getData/data/products_with_embeddings.json"
    MODEL_ID = "openai/clip-vit-base-patch32"
    
    # Device setup
    if torch.backends.mps.is_available():
        device = "mps"
    elif torch.cuda.is_available():
        device = "cuda"
    else:
        device = "cpu"
    
    print(f"Using device: {device}")

    # Load Model
    print(f"Loading CLIP model: {MODEL_ID}...")
    model = CLIPModel.from_pretrained(MODEL_ID).to(device)
    processor = CLIPProcessor.from_pretrained(MODEL_ID)

    # Load Data
    print("Loading data...")
    df = pd.read_csv(DATA_PATH)
    
    results = []
    
    # Process each item
    print(f"Processing {len(df)} items...")
    
    for index, row in tqdm(df.iterrows(), total=len(df)):
        try:
            image_url = row['image_link']
            
            # Skip if no URL
            if pd.isna(image_url) or not isinstance(image_url, str):
                continue
                
            # Download image
            response = requests.get(image_url, timeout=10)
            response.raise_for_status()
            image = Image.open(BytesIO(response.content)).convert("RGB")
            
            # Prepare inputs
            inputs = processor(images=image, return_tensors="pt").to(device)
            
            # Generate embedding
            with torch.no_grad():
                image_features = model.get_image_features(**inputs)
            
            # Convert to list for JSON serialization
            # Normalize the vector (important for cosine similarity later)
            image_features = image_features / image_features.norm(p=2, dim=-1, keepdim=True)
            embedding = image_features.cpu().numpy().tolist()[0]
            
            # Construct Item Profile
            item_profile = {
                "item_id": str(index), # Using index as ID for now
                "brand": row.get('brand', ''),
                "title": row.get('title', ''),
                "price": row.get('price', ''),
                "price_numeric": float(row.get('price_numeric', 0)) if pd.notna(row.get('price_numeric')) else 0.0,
                "original_image_url": image_url,
                "link": row.get('link', ''),
                
                # Explicit Metadata
                "category": row.get('category', ''),
                "category_specific": row.get('category_specifc', ''), # Note typo in CSV header 'category_specifc'
                "gender": row.get('gender', ''),
                "color_primary": row.get('color', ''),
                "material": row.get('material', ''),
                "description": row.get('description', ''),
                "description_new": row.get('description_new', ''),
                
                # Embedding
                "image_embedding": embedding
            }
            
            results.append(item_profile)
            
        except Exception as e:
            print(f"Error processing item {index}: {e}")
            continue

    # Save to JSON
    print(f"Saving {len(results)} items to {OUTPUT_PATH}...")
    with open(OUTPUT_PATH, 'w', encoding='utf-8') as f:
        json.dump(results, f, indent=2, ensure_ascii=False)
    
    print("Done!")

if __name__ == "__main__":
    generate_embeddings()

