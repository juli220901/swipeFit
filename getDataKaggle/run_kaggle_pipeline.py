#!/usr/bin/env python3
"""
Master Pipeline Script for Kaggle Dataset Processing
Orchestrates the complete transformation and embedding generation process.
"""
import os
import sys
import subprocess
import argparse
import shutil

# Get script directory
SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
DATA_DIR = os.path.join(SCRIPT_DIR, "data")
KAGGLE_STYLES_DIR = os.path.join(SCRIPT_DIR, "data", "raw", "fashion-dataset", "styles")
GETDATA_SCRIPTS_DIR = os.path.join(os.path.dirname(SCRIPT_DIR), "getData", "scripts")

# Notebook paths
KAGGLE_NOTEBOOK = os.path.join(SCRIPT_DIR, "sortDataKaggle.ipynb")
EXECUTED_NOTEBOOK = os.path.join(SCRIPT_DIR, "sortDataKaggle-executed.ipynb")

# Data products
PROCESSED_FILE = os.path.join(DATA_DIR, "kaggle_processed_structure.json")
CLEANED_FILE = os.path.join(DATA_DIR, "kaggle_cleaned_data.json")
TEXT_EMB_FILE = os.path.join(DATA_DIR, "kaggle_cleaned_with_text_embeddings.json")
ALL_EMB_FILE = os.path.join(DATA_DIR, "kaggle_cleaned_with_all_embeddings.json")
FUSED_EMB_FILE = os.path.join(DATA_DIR, "kaggle_fused_embeddings.json")
ARCHETYPE_SCORES_FILE = os.path.join(DATA_DIR, "kaggle_with_archetype_scores.json")

# Pipeline steps
STEPS = {
    1: {
        "name": "Transform Kaggle Data",
        "script": "transform_kaggle_data.py",
        "input": None,
        "output": PROCESSED_FILE,
        "description": "Transforms Kaggle JSON files to app format"
    },
    2: {
        "name": "Execute Cleaning Notebook",
        "script": None,
        "input": PROCESSED_FILE,
        "output": CLEANED_FILE,
        "description": "Runs sortDataKaggle.ipynb to clean data (no embeddings)"
    },
    3: {
        "name": "Generate Text Embeddings",
        "script": "generate_embeddings.py",
        "input": CLEANED_FILE,
        "output": TEXT_EMB_FILE,
        "description": "Generates CLIP text embeddings on cleaned data"
    },
    4: {
        "name": "Generate Image Embeddings",
        "script": "generate_image_embeddings.py",
        "input": TEXT_EMB_FILE,
        "output": ALL_EMB_FILE,
        "description": "Generates CLIP image embeddings (optional)"
    },
    5: {
        "name": "Fuse Text and Image Embeddings",
        "script": None,
        "input": ALL_EMB_FILE,
        "output": FUSED_EMB_FILE,
        "description": "Combines text and image embeddings into hybrid embeddings"
    },
    6: {
        "name": "Generate Archetype Scores",
        "script": "generate_archetype_scores.py",
        "input": ALL_EMB_FILE,
        "output": ARCHETYPE_SCORES_FILE,
        "description": "Generates archetype scores using CLIP Zero-Shot Classification"
    },
    7: {
        "name": "Create Final products.json",
        "script": None,
        "input": ARCHETYPE_SCORES_FILE,
        "output": os.path.join(SCRIPT_DIR, "products.json"),
        "description": "Copies final file to products.json"
    }
}

def run_command(command, cwd=None):
    """Runs a shell command and handles errors."""
    print(f"\n🔹 Running: {command}")
    try:
        result = subprocess.run(command, shell=True, cwd=cwd, check=True, 
                              capture_output=False, text=True)
        print("✅ Step completed successfully.")
        return True
    except subprocess.CalledProcessError as e:
        print(f"❌ Error: Step failed with exit code {e.returncode}")
        return False
    except Exception as e:
        print(f"❌ Error: {e}")
        return False

def step_1_transform(max_files=None, random_selection=False):
    """Step 1: Transform Kaggle data."""
    print("\n" + "="*60)
    print("STEP 1: Transform Kaggle Data")
    print("="*60)
    
    script_path = os.path.join(SCRIPT_DIR, "transform_kaggle_data.py")
    input_dir = KAGGLE_STYLES_DIR
    output_file = STEPS[1]["output"]
    
    # Ensure data directory exists
    os.makedirs(DATA_DIR, exist_ok=True)
    
    cmd = f"python3 {script_path} --input_dir {input_dir} --output_file {output_file}"
    if max_files is not None:
        cmd += f" --max-files {max_files}"
    if random_selection:
        cmd += " --random"
    
    if not run_command(cmd, cwd=SCRIPT_DIR):
        return False
    
    # Verify output file exists
    if not os.path.exists(output_file):
        print(f"❌ Error: Output file not created: {output_file}")
        return False
    
    print(f"✅ Created: {output_file}")
    return True

def step_2_run_notebook():
    """Step 2: Execute cleaning notebook to produce cleaned data without embeddings."""
    print("\n" + "="*60)
    print("STEP 2: Execute Cleaning Notebook")
    print("="*60)

    if not os.path.exists(KAGGLE_NOTEBOOK):
        print(f"❌ Error: Notebook not found: {KAGGLE_NOTEBOOK}")
        return False

    # Ensure the processed file exists (produced by step 1)
    if not os.path.exists(PROCESSED_FILE):
        print(f"❌ Error: Input file not found: {PROCESSED_FILE}")
        return False

    # Execute notebook using nbconvert
    cmd = (
        "python3 -m jupyter nbconvert "
        f"--to notebook --execute \"{KAGGLE_NOTEBOOK}\" "
        f"--output \"{os.path.basename(EXECUTED_NOTEBOOK)}\" "
        "--ExecutePreprocessor.timeout=1800"
    )

    if not run_command(cmd, cwd=SCRIPT_DIR):
        print("❌ Notebook execution failed. Hint: install jupyter/nbconvert via pip if missing.")
        return False

    if not os.path.exists(CLEANED_FILE):
        print(f"❌ Error: Cleaned output file not created: {CLEANED_FILE}")
        return False

    print(f"✅ Created cleaned data: {CLEANED_FILE}")
    return True

def step_2_text_embeddings():
    """Step 3: Generate text embeddings on cleaned data."""
    print("\n" + "="*60)
    print("STEP 3: Generate Text Embeddings")
    print("="*60)
    
    script_path = os.path.join(GETDATA_SCRIPTS_DIR, "generate_embeddings.py")
    input_file = STEPS[3]["input"]
    output_file = STEPS[3]["output"]
    
    if not os.path.exists(input_file):
        print(f"❌ Error: Input file not found: {input_file}")
        return False
    
    # Ensure data directory exists
    os.makedirs(DATA_DIR, exist_ok=True)
    
    # Call generate_embeddings.py with custom paths
    cmd = f"python3 {script_path} --input_file {input_file} --output_file {output_file}"
    
    if not run_command(cmd, cwd=GETDATA_SCRIPTS_DIR):
        return False
    
    # Verify output file exists
    if not os.path.exists(output_file):
        print(f"❌ Error: Output file not created: {output_file}")
        return False
    
    print(f"✅ Created: {output_file}")
    return True

def step_3_image_embeddings():
    """Step 4: Generate image embeddings."""
    print("\n" + "="*60)
    print("STEP 4: Generate Image Embeddings")
    print("="*60)
    
    script_path = os.path.join(GETDATA_SCRIPTS_DIR, "generate_image_embeddings.py")
    input_file = STEPS[4]["input"]
    output_file = STEPS[4]["output"]
    
    if not os.path.exists(input_file):
        print(f"❌ Error: Input file not found: {input_file}")
        return False
    
    # Ensure data directory exists
    os.makedirs(DATA_DIR, exist_ok=True)
    
    # Call generate_image_embeddings.py with custom paths
    cmd = f"python3 {script_path} --input_file {input_file} --output_file {output_file}"
    
    if not run_command(cmd, cwd=GETDATA_SCRIPTS_DIR):
        return False
    
    # Verify output file exists
    if not os.path.exists(output_file):
        print(f"❌ Error: Output file not created: {output_file}")
        return False
    
    print(f"✅ Created: {output_file}")
    return True

def step_4_fuse_embeddings():
    """Step 5: Fuse text and image embeddings."""
    print("\n" + "="*60)
    print("STEP 5: Fuse Text and Image Embeddings")
    print("="*60)
    
    input_file = STEPS[5]["input"]  # Use output from step 4 (ALL_EMB_FILE)
    output_file = STEPS[5]["output"]
    
    # If step 4 output doesn't exist (image embeddings skipped), use step 3 output (text only)
    if not os.path.exists(input_file):
        input_file = STEPS[3]["output"]
        print(f"⚠️  Step 4 output not found, using Step 3 output (text embeddings only): {input_file}")
        print("⚠️  Note: Fusion will only use text embeddings (no image embeddings to fuse)")
    
    if not os.path.exists(input_file):
        print(f"❌ Error: Input file not found: {input_file}")
        return False
    
    # Import the fusion function
    try:
        # Add getData/scripts to path to import the module
        sys.path.insert(0, GETDATA_SCRIPTS_DIR)
        from process_data_to_json import fuse_embeddings
    except ImportError as e:
        print(f"❌ Error importing fuse_embeddings: {e}")
        print("Make sure getData/scripts/process_data_to_json.py exists and has fuse_embeddings function")
        return False
    
    # Ensure data directory exists
    os.makedirs(DATA_DIR, exist_ok=True)
    
    # Run fusion
    try:
        fuse_embeddings(input_file, output_file)
        
        # Verify output file exists
        if not os.path.exists(output_file):
            print(f"❌ Error: Output file not created: {output_file}")
            return False
        
        print(f"✅ Created fused embeddings: {output_file}")
        return True
    except Exception as e:
        print(f"❌ Error during fusion: {e}")
        import traceback
        traceback.print_exc()
        return False

def step_6_generate_archetype_scores():
    """Step 6: Generate archetype scores using CLIP Zero-Shot Classification."""
    print("\n" + "="*60)
    print("STEP 6: Generate Archetype Scores")
    print("="*60)
    
    script_path = os.path.join(GETDATA_SCRIPTS_DIR, "generate_archetype_scores.py")
    input_file = STEPS[6]["input"]  # Use output from step 4 (ALL_EMB_FILE)
    output_file = STEPS[6]["output"]
    config_file = os.path.join(SCRIPT_DIR, "archetypes_config.json")
    
    # Fallback chain: all_emb -> fused -> text_emb
    if not os.path.exists(input_file):
        input_file = STEPS[5]["output"]  # Try step 5 output (fused)
        print(f"⚠️  Step 4 output not found, trying Step 5 output (fused): {input_file}")
        if not os.path.exists(input_file):
            input_file = STEPS[3]["output"]  # Try step 3 output (text only)
            print(f"⚠️  Step 5 output not found, using Step 3 output: {input_file}")
    
    if not os.path.exists(input_file):
        print(f"❌ Error: Input file not found: {input_file}")
        return False
    
    if not os.path.exists(config_file):
        print(f"❌ Error: Archetype config file not found: {config_file}")
        return False
    
    # Ensure data directory exists
    os.makedirs(DATA_DIR, exist_ok=True)
    
    # Call generate_archetype_scores.py with custom paths
    cmd = f"python3 {script_path} --input_file {input_file} --output_file {output_file} --config_file {config_file}"
    
    if not run_command(cmd, cwd=GETDATA_SCRIPTS_DIR):
        return False
    
    # Verify output file exists
    if not os.path.exists(output_file):
        print(f"❌ Error: Output file not created: {output_file}")
        return False
    
    print(f"✅ Created: {output_file}")
    return True

def step_7_final_output():
    """Step 7: Create final products.json."""
    print("\n" + "="*60)
    print("STEP 7: Create Final products.json")
    print("="*60)
    
    input_file = STEPS[7]["input"]  # Use output from step 6 (ARCHETYPE_SCORES_FILE)
    output_file = STEPS[7]["output"]
    
    # Fallback chain: archetype_scores -> fused -> all_emb -> text_emb
    if not os.path.exists(input_file):
        input_file = STEPS[5]["output"]  # Try step 5 output (fused)
        print(f"⚠️  Step 6 output not found, trying Step 5 output: {input_file}")
        if not os.path.exists(input_file):
            input_file = STEPS[4]["output"]  # Try step 4 output
            print(f"⚠️  Step 5 output not found, trying Step 4 output: {input_file}")
            if not os.path.exists(input_file):
                input_file = STEPS[3]["output"]  # Try step 3 output
                print(f"⚠️  Step 4 output not found, using Step 3 output: {input_file}")
    
    if not os.path.exists(input_file):
        print(f"❌ Error: Input file not found: {input_file}")
        return False
    
    # Copy file to final location
    try:
        shutil.copy2(input_file, output_file)
        print(f"✅ Created: {output_file}")
        return True
    except Exception as e:
        print(f"❌ Error copying file: {e}")
        return False

def main():
    parser = argparse.ArgumentParser(description="Run Kaggle Dataset Pipeline")
    parser.add_argument("--start-at", type=int, default=1, 
                       help="Step number to start at (1-7). Default: 1")
    parser.add_argument("--skip-image-embeddings", action="store_true",
                       help="Skip image embedding generation (Step 4). Fusion will use text embeddings only.")
    parser.add_argument("--max-files", type=int, default=None,
                       help="Limit number of JSON files to process in Step 1 (useful for testing)")
    parser.add_argument("--random", action="store_true",
                       help="Select files randomly instead of alphabetically (only with --max-files)")
    
    args = parser.parse_args()
    
    start_step = args.start_at
    
    if start_step < 1 or start_step > 7:
        print("❌ Invalid start step. Please choose between 1 and 7.")
        return
    
    print("🚀 Starting Kaggle Dataset Pipeline...")
    print(f"📁 Script directory: {SCRIPT_DIR}")
    print(f"📁 Data directory: {DATA_DIR}")
    print(f"📁 Kaggle styles directory: {KAGGLE_STYLES_DIR}")
    print(f"📁 GetData scripts directory: {GETDATA_SCRIPTS_DIR}")
    
    # Run steps
    steps_to_run = []
    
    if start_step <= 1:
        steps_to_run.append((1, lambda: step_1_transform(args.max_files, args.random)))
    if start_step <= 2:
        steps_to_run.append((2, step_2_run_notebook))
    if start_step <= 3:
        steps_to_run.append((3, step_2_text_embeddings))
    if start_step <= 4 and not args.skip_image_embeddings:
        steps_to_run.append((4, step_3_image_embeddings))
    if start_step <= 5:
        steps_to_run.append((5, step_4_fuse_embeddings))
    if start_step <= 6:
        steps_to_run.append((6, step_6_generate_archetype_scores))
    if start_step <= 7:
        steps_to_run.append((7, step_7_final_output))
    
    for step_num, step_func in steps_to_run:
        if not step_func():
            print(f"\n❌ Pipeline failed at Step {step_num}")
            print("Stopping pipeline.")
            return
    
    print("\n" + "="*60)
    print("🎉 Pipeline completed successfully!")
    print("="*60)
    print(f"📄 Final output: {STEPS[7]['output']}")

if __name__ == "__main__":
    main()

