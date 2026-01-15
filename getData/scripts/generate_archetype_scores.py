import torch
from transformers import CLIPProcessor, CLIPModel
import json
import os
import argparse
from tqdm import tqdm
import numpy as np

# Try to import scipy for softmax, fallback to torch
try:
    from scipy.special import softmax as scipy_softmax
    HAS_SCIPY = True
except ImportError:
    HAS_SCIPY = False
    import torch.nn.functional as F

def generate_archetype_scores(input_file=None, output_file=None, config_file=None, temperature=0.01):
    """
    Generates archetype scores for products using CLIP Zero-Shot Classification.
    
    For each product, calculates similarity to archetype anchor vectors (ensemble prompts).
    Uses Image-Embedding (80%) + Text-Embedding (20%) for style detection, with fallback to Hybrid.
    Applies Temperature Scaling + Softmax normalization to amplify differences between scores.
    Stores only Top 3 scores or scores > 0.1.
    
    Args:
        temperature: Temperature scaling factor (default: 0.01). Lower values create sharper distributions.
                     For CLIP embeddings, 0.01 is recommended to overcome the "all scores are similar" problem.
    """
    # Configuration
    BASE_DIR = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    KAGGLE_DIR = os.path.join(os.path.dirname(BASE_DIR), "getDataKaggle")
    
    # Use provided paths or defaults
    if input_file is None:
        # Try to use file before fusion (has image_embedding and embedding_style)
        input_file = os.path.join(KAGGLE_DIR, "data", "kaggle_cleaned_with_all_embeddings.json")
        if not os.path.exists(input_file):
            # Fallback to fused embeddings
            input_file = os.path.join(KAGGLE_DIR, "data", "kaggle_fused_embeddings.json")
    else:
        input_file = input_file if os.path.isabs(input_file) else os.path.join(BASE_DIR, input_file)
    
    if output_file is None:
        output_file = os.path.join(KAGGLE_DIR, "data", "kaggle_with_archetype_scores.json")
    else:
        output_file = output_file if os.path.isabs(output_file) else os.path.join(BASE_DIR, output_file)
    
    if config_file is None:
        config_file = os.path.join(KAGGLE_DIR, "archetypes_config.json")
    else:
        config_file = config_file if os.path.isabs(config_file) else os.path.join(KAGGLE_DIR, config_file)
    
    MODEL_ID = "openai/clip-vit-base-patch32"
    
    # Device setup
    if torch.backends.mps.is_available():
        device = "mps"
    elif torch.cuda.is_available():
        device = "cuda"
    else:
        device = "cpu"
    
    print(f"Using device: {device}")
    
    # Load archetype configuration
    print(f"Loading archetype config from {config_file}...")
    try:
        with open(config_file, 'r', encoding='utf-8') as f:
            archetypes_config = json.load(f)
    except FileNotFoundError:
        print(f"Error: Config file not found: {config_file}")
        return
    except json.JSONDecodeError as e:
        print(f"Error: Invalid JSON in config file: {e}")
        return
    
    print(f"Found {len(archetypes_config)} archetypes: {list(archetypes_config.keys())}")
    
    # Load CLIP Model
    print(f"Loading CLIP model: {MODEL_ID}...")
    try:
        model = CLIPModel.from_pretrained(MODEL_ID).to(device)
        processor = CLIPProcessor.from_pretrained(MODEL_ID)
        model.eval()
    except Exception as e:
        import traceback
        traceback.print_exc()
        print(f"Error loading model: {e}")
        return
    
    # Generate anchor vectors for each archetype (ensemble method)
    print("Generating anchor vectors for archetypes (ensemble method)...")
    archetype_vectors = {}
    
    for archetype_name, prompts in archetypes_config.items():
        if not isinstance(prompts, list):
            prompts = [prompts]  # Convert single string to list
        
        # Generate embeddings for all prompts
        prompt_embeddings = []
        for prompt in prompts:
            inputs = processor(text=[prompt], return_tensors="pt", padding=True, truncation=True).to(device)
            with torch.no_grad():
                text_features = model.get_text_features(**inputs)
                # Normalize
                text_features = text_features / text_features.norm(p=2, dim=-1, keepdim=True)
                prompt_embeddings.append(text_features.cpu().numpy()[0])
        
        # Average all prompt embeddings (ensemble)
        if prompt_embeddings:
            avg_vector = np.mean(prompt_embeddings, axis=0)
            # Normalize the averaged vector
            norm = np.linalg.norm(avg_vector)
            if norm > 0:
                avg_vector = avg_vector / norm
            archetype_vectors[archetype_name] = avg_vector
            print(f"  ✓ {archetype_name}: {len(prompts)} prompts → averaged vector")
    
    print(f"Generated {len(archetype_vectors)} anchor vectors")
    print(f"🌡️  Using temperature scaling: {temperature} (lower = sharper distributions)")
    
    # Load product data
    print(f"Loading product data from {input_file}...")
    try:
        with open(input_file, 'r', encoding='utf-8') as f:
            items = json.load(f)
    except FileNotFoundError:
        print(f"Error: Input file not found: {input_file}")
        return
    except json.JSONDecodeError as e:
        print(f"Error: Invalid JSON in input file: {e}")
        return
    
    print(f"Processing {len(items)} items...")
    
    # Process each item
    processed_count = 0
    stats = {
        'image_text_80_20': 0,
        'hybrid_fallback': 0,
        'image_only': 0,
        'text_only': 0,
        'no_embedding': 0
    }
    
    for item in tqdm(items):
        try:
            # Get available embeddings
            image_emb = item.get('image_embedding')
            text_emb = item.get('embedding')  # This might be the text embedding or hybrid
            style_emb = item.get('embedding_style')
            hybrid_emb = None
            
            # Determine which embedding to use for style detection
            # Priority: Image (80%) + Text (20%) > Hybrid > Image only > Text only
            product_embedding = None
            
            if image_emb and text_emb:
                # Use Image (80%) + Text (20%) for style detection
                img_vec = np.array(image_emb)
                txt_vec = np.array(text_emb)
                
                # Normalize if not already normalized
                img_norm = np.linalg.norm(img_vec)
                txt_norm = np.linalg.norm(txt_vec)
                if img_norm > 0:
                    img_vec = img_vec / img_norm
                if txt_norm > 0:
                    txt_vec = txt_vec / txt_norm
                
                # Weighted combination: 80% image, 20% text
                combined = 0.8 * img_vec + 0.2 * txt_vec
                norm = np.linalg.norm(combined)
                if norm > 0:
                    product_embedding = (combined / norm).tolist()
                else:
                    product_embedding = combined.tolist()
                
                stats['image_text_80_20'] += 1
            elif item.get('embedding'):
                # Fallback: Use hybrid embedding (if it exists and is already fused)
                # Check if this looks like a fused embedding by checking if image_embedding was removed
                if 'image_embedding' not in item or not image_emb:
                    # This is likely a fused file, use the hybrid embedding
                    hybrid_emb = np.array(item['embedding'])
                    norm = np.linalg.norm(hybrid_emb)
                    if norm > 0:
                        product_embedding = (hybrid_emb / norm).tolist()
                    else:
                        product_embedding = hybrid_emb.tolist()
                    stats['hybrid_fallback'] += 1
                else:
                    # Has embedding but no image - use text embedding
                    text_emb = np.array(item['embedding'])
                    norm = np.linalg.norm(text_emb)
                    if norm > 0:
                        product_embedding = (text_emb / norm).tolist()
                    else:
                        product_embedding = text_emb.tolist()
                    stats['text_only'] += 1
            elif image_emb:
                # Image only
                img_vec = np.array(image_emb)
                norm = np.linalg.norm(img_vec)
                if norm > 0:
                    product_embedding = (img_vec / norm).tolist()
                else:
                    product_embedding = img_vec.tolist()
                stats['image_only'] += 1
            else:
                stats['no_embedding'] += 1
                print(f"Warning: Item {item.get('id')} has no embeddings. Skipping archetype scores.")
                continue
            
            if product_embedding is None:
                continue
            
            # Calculate cosine similarity with each archetype anchor vector
            product_vec = np.array(product_embedding)
            scores = {}
            
            for archetype_name, anchor_vec in archetype_vectors.items():
                # Cosine similarity = dot product (both vectors are normalized)
                similarity = np.dot(product_vec, anchor_vec)
                scores[archetype_name] = float(similarity)
            
            # Convert to array for processing
            score_values = np.array(list(scores.values()))
            
            # TEMPERATURE SCALING: Amplify differences before softmax
            # This is critical for CLIP embeddings where raw scores are often very similar (0.124-0.138)
            # Lower temperature = sharper distribution (winner takes more)
            # For CLIP, 0.01 is recommended to overcome the "all scores are similar" problem
            scaled_scores = score_values / temperature
            
            # Apply Softmax normalization on scaled scores
            if HAS_SCIPY:
                normalized_scores = scipy_softmax(scaled_scores)
            else:
                # Use torch softmax
                score_tensor = torch.from_numpy(scaled_scores)
                normalized_scores = F.softmax(score_tensor, dim=0).numpy()
            
            # Create normalized scores dictionary
            normalized_scores_dict = {
                archetype_name: float(score)
                for archetype_name, score in zip(scores.keys(), normalized_scores)
            }
            
            # Keep only Top 3 scores AND scores > 0.1 (sparse storage)
            # After temperature scaling, we should see clearer separation
            sorted_scores = sorted(normalized_scores_dict.items(), key=lambda x: x[1], reverse=True)
            top_scores = {}
            
            # Take top 3, but only if they're above threshold
            # This ensures we don't store noise (scores < 0.1)
            for name, score in sorted_scores[:3]:
                if score > 0.1:  # Threshold: only store meaningful scores
                    top_scores[name] = score
            
            # If top 3 are all below threshold, still take the top one (at least one archetype per product)
            if len(top_scores) == 0 and sorted_scores:
                top_scores[sorted_scores[0][0]] = sorted_scores[0][1]
            
            # Store archetype scores
            item['archetype_scores'] = top_scores
            processed_count += 1
            
        except Exception as e:
            print(f"Error processing item {item.get('id')}: {e}")
            import traceback
            traceback.print_exc()
            continue
    
    # Save results
    print(f"\nSaving {len(items)} items to {output_file}...")
    print(f"Processed {processed_count} items with archetype scores")
    print("\nStatistics:")
    for key, count in stats.items():
        print(f"  {key}: {count}")
    
    try:
        with open(output_file, 'w', encoding='utf-8') as f:
            json.dump(items, f, indent=2, ensure_ascii=False)
        print(f"\n✅ Done! Saved to {output_file}")
    except Exception as e:
        print(f"Error saving file: {e}")
        return

if __name__ == "__main__":
    parser = argparse.ArgumentParser(description="Generate archetype scores using CLIP Zero-Shot Classification")
    parser.add_argument("--input_file", type=str, default=None,
                       help="Input JSON file path (default: kaggle_cleaned_with_all_embeddings.json or kaggle_fused_embeddings.json)")
    parser.add_argument("--output_file", type=str, default=None,
                       help="Output JSON file path (default: kaggle_with_archetype_scores.json)")
    parser.add_argument("--config_file", type=str, default=None,
                       help="Archetype config JSON file path (default: getDataKaggle/archetypes_config.json)")
    parser.add_argument("--temperature", type=float, default=0.01,
                       help="Temperature scaling factor for softmax (default: 0.01). Lower = sharper distributions.")
    
    args = parser.parse_args()
    generate_archetype_scores(args.input_file, args.output_file, args.config_file, args.temperature)



