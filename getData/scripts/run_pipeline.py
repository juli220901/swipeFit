import os
import sys
import subprocess
import argparse

# --- Configuration ---
BASE_DIR = os.path.dirname(os.path.abspath(__file__))
DATA_DIR = os.path.join(os.path.dirname(BASE_DIR), "data")

# Define Steps
STEPS = {
    1: {
        "name": "Scraping (getLinks + extractData)",
        "script": "extractData.py", # Simplification: assuming extractData handles scraping flow or needs getLinks first
        "description": "Crawls website and extracts raw data."
    },
    2: {
        "name": "Cleaning (sortData.ipynb)",
        "script": "sortData.ipynb",
        "type": "notebook",
        "description": "Cleans raw CSV data using Jupyter Notebook logic."
    },
    3: {
        "name": "Enhancement (generate_descriptions.py)",
        "script": "generate_descriptions.py",
        "description": "Generates AI marketing descriptions."
    },
    4: {
        "name": "Formatting (process_data_to_json.py)",
        "script": "process_data_to_json.py",
        "description": "Converts CSV to nested JSON structure."
    },
    5: {
        "name": "Text Vectorization (generate_embeddings.py)",
        "script": "generate_embeddings.py",
        "description": "Generates AI text embeddings for recommendation engine."
    },
    6: {
        "name": "Image Vectorization (generate_image_embeddings.py)",
        "script": "generate_image_embeddings.py",
        "description": "Generates AI image embeddings (optional)."
    }
}

def run_command(command):
    """Runs a shell command and handles errors."""
    print(f"\n🔹 Running: {command}")
    try:
        subprocess.check_call(command, shell=True)
        print("✅ Step completed successfully.")
        return True
    except subprocess.CalledProcessError as e:
        print(f"❌ Error: Step failed with exit code {e.returncode}")
        return False

def run_notebook(notebook_path):
    """Runs a Jupyter notebook via nbconvert."""
    print(f"\n🔹 Running Notebook: {notebook_path}")
    cmd = f"jupyter nbconvert --to notebook --execute --inplace {notebook_path}"
    return run_command(cmd)

def main():
    parser = argparse.ArgumentParser(description="Run the SwipeFit Data Pipeline.")
    parser.add_argument("--start-at", type=int, default=1, help="Step number to start at (1-5). Default: 1")
    args = parser.parse_args()

    start_step = args.start_at

    if start_step < 1 or start_step > 6:
        print("❌ Invalid start step. Please choose between 1 and 6.")
        return

    print(f"🚀 Starting Pipeline at Step {start_step}...\n")

    for step_num in range(start_step, 7):
        step_info = STEPS[step_num]
        print(f"--- Step {step_num}: {step_info['name']} ---")
        print(f"📝 {step_info['description']}")
        
        script_name = step_info['script']
        script_path = os.path.join(BASE_DIR, script_name)
        
        if not os.path.exists(script_path) and step_info.get('type') != 'notebook':
             # Try looking in parent dir for notebook if path is weird, but here everything is in scripts/ except notebook
             # Wait, sortData.ipynb is in parent dir (getData/), not scripts/
             if step_num == 2:
                 script_path = os.path.join(os.path.dirname(BASE_DIR), script_name)

        if step_info.get("type") == "notebook":
            # For notebook, we need the path relative to where we run it, or absolute
            # sortData.ipynb is in getData/ root, not scripts/
            nb_path = os.path.join(os.path.dirname(BASE_DIR), "sortData.ipynb")
            if not run_notebook(nb_path):
                break
        else:
            # Python script
            cmd = f"python3 {script_path}"
            if not run_command(cmd):
                break
                
    print("\n🎉 Pipeline finished.")

if __name__ == "__main__":
    main()

