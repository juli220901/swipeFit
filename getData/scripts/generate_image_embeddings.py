import torch
from transformers import CLIPProcessor, CLIPModel
from PIL import Image
import requests
import json
import os
from tqdm import tqdm
from io import BytesIO

def generate_image_embeddings():
    # Configuration
    BASE_DIR = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    # Input file: the one that already has text embeddings (Step 5 output)
    DATA_PATH = os.path.join(BASE_DIR, "data", "5_final_app_data.json")
    # Output file
    OUTPUT_PATH = os.path.join(BASE_DIR, "data", "6_final_app_data_with_images.json")
    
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
    try:
        model = CLIPModel.from_pretrained(MODEL_ID).to(device)
        processor = CLIPProcessor.from_pretrained(MODEL_ID)
    except Exception as e:
        print(f"Error loading model: {e}")
        return

    # Load Data
    print(f"Loading data from {DATA_PATH}...")
    try:
        with open(DATA_PATH, 'r', encoding='utf-8') as f:
            items = json.load(f)
    except FileNotFoundError:
        print(f"File not found: {DATA_PATH}")
        return
    
    print(f"Processing {len(items)} items...")
    
    results = []
    
    # Create a session for connection pooling
    session = requests.Session()
    # Mock browser header to avoid some 403s
    session.headers.update({
        'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/91.0.4472.124 Safari/537.36'
    })

    for item in tqdm(items):
        try:
            image_url = item.get('image_link')
            
            # Skip if no URL or if embedding already exists (optional check)
            if not image_url:
                print(f"Skipping item {item.get('id')} - No image link")
                results.append(item)
                continue
                
            # Fetch Image
            try:
                response = session.get(image_url, timeout=10)
                if response.status_code != 200:
                    print(f"Failed to fetch image for {item.get('id')}: Status {response.status_code}")
                    results.append(item)
                    continue
                    
                image = Image.open(BytesIO(response.content)).convert("RGB")
                
            except Exception as e:
                print(f"Error loading image for {item.get('id')}: {e}")
                results.append(item)
                continue

            # Prepare inputs
            inputs = processor(images=image, return_tensors="pt").to(device)
            
            # Generate embedding
            with torch.no_grad():
                image_features = model.get_image_features(**inputs)
            
            # Normalize
            image_features = image_features / image_features.norm(p=2, dim=-1, keepdim=True)
            embedding = image_features.cpu().numpy().tolist()[0]
            
            # Add embedding to item
            item['image_embedding'] = embedding
            
            results.append(item)
            
        except Exception as e:
            print(f"Error processing item {item.get('id')}: {e}")
            results.append(item)
            continue

    # Save to JSON
    print(f"Saving {len(results)} items to {OUTPUT_PATH}...")
    with open(OUTPUT_PATH, 'w', encoding='utf-8') as f:
        json.dump(results, f, indent=2, ensure_ascii=False)
    
    print("Done!")

if __name__ == "__main__":
    generate_image_embeddings()

