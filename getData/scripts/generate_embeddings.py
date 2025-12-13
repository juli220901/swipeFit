import torch
from transformers import CLIPProcessor, CLIPModel
import json
import os
import argparse
from tqdm import tqdm

def generate_embeddings(input_file=None, output_file=None):
    # Configuration
    BASE_DIR = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    
    # Use provided paths or defaults
    if input_file is None:
        DATA_PATH = os.path.join(BASE_DIR, "data", "4_processed_structure.json")
    else:
        DATA_PATH = input_file if os.path.isabs(input_file) else os.path.join(BASE_DIR, input_file)
    
    if output_file is None:
        OUTPUT_PATH = os.path.join(BASE_DIR, "data", "5_final_app_data.json")
    else:
        OUTPUT_PATH = output_file if os.path.isabs(output_file) else os.path.join(BASE_DIR, output_file)
    
    MODEL_ID = "openai/clip-vit-base-patch32"
    
    # Device setup
    if torch.backends.mps.is_available():
        device = "mps"
    elif torch.cuda.is_available():
        device = "cuda"
    else:
        device = "cpu"
    
    print(f"Using device: {device}")

    # Check internet connection to Hugging Face
    try:
        import requests
        print("Checking connection to huggingface.co...")
        response = requests.get("https://huggingface.co", timeout=5)
        print(f"Connection status: {response.status_code}")
    except Exception as e:
        print(f"Warning: Could not connect to huggingface.co: {e}")
        print("Model loading may fail if not cached locally.")

    # Load Model
    print(f"Loading CLIP model: {MODEL_ID}...")
    try:
        model = CLIPModel.from_pretrained(MODEL_ID).to(device)
        processor = CLIPProcessor.from_pretrained(MODEL_ID)
    except Exception as e:
        import traceback
        traceback.print_exc()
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
    
    # Batch processing for efficiency (optional, but good for text)
    # processing one by one for simplicity and progress bar
    
    results = []
    
    for item in tqdm(items):
        try:
            # Generate standard embedding from embedding_text
            text_input = item.get('embedding_text', '')
            
            if not text_input:
                # Fallback to title if empty
                text_input = item.get('title', '')
            
            if text_input:
                # Prepare inputs
                # Truncation is important as CLIP has a max context length (77 tokens usually)
                inputs = processor(text=[text_input], return_tensors="pt", padding=True, truncation=True).to(device)
                
                # Generate embedding
                with torch.no_grad():
                    text_features = model.get_text_features(**inputs)
                
                # Normalize
                text_features = text_features / text_features.norm(p=2, dim=-1, keepdim=True)
                embedding = text_features.cpu().numpy().tolist()[0]
                
                # Add embedding to item
                item['embedding'] = embedding
            else:
                print(f"Warning: Item {item.get('id')} has no embedding_text or title for standard embedding.")
            
            # Generate style-only embedding from embedding_text_style (if available)
            style_text_input = item.get('embedding_text_style', '')
            
            if style_text_input:
                # Prepare inputs for style embedding
                style_inputs = processor(text=[style_text_input], return_tensors="pt", padding=True, truncation=True).to(device)
                
                # Generate style embedding
                with torch.no_grad():
                    style_text_features = model.get_text_features(**style_inputs)
                
                # Normalize
                style_text_features = style_text_features / style_text_features.norm(p=2, dim=-1, keepdim=True)
                style_embedding = style_text_features.cpu().numpy().tolist()[0]
                
                # Add style embedding to item
                item['embedding_style'] = style_embedding
            
            results.append(item)
            
        except Exception as e:
            print(f"Error processing item {item.get('id')}: {e}")
            results.append(item) # Keep item even if embedding failed
            continue

    # Save to JSON
    print(f"Saving {len(results)} items to {OUTPUT_PATH}...")
    with open(OUTPUT_PATH, 'w', encoding='utf-8') as f:
        json.dump(results, f, indent=2, ensure_ascii=False)
    
    print("Done!")

if __name__ == "__main__":
    parser = argparse.ArgumentParser(description="Generate CLIP text embeddings")
    parser.add_argument("--input_file", type=str, default=None,
                       help="Input JSON file path (default: data/4_processed_structure.json)")
    parser.add_argument("--output_file", type=str, default=None,
                       help="Output JSON file path (default: data/5_final_app_data.json)")
    
    args = parser.parse_args()
    generate_embeddings(args.input_file, args.output_file)
