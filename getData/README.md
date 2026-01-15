# Data Processing Pipeline

This folder contains the complete pipeline for scraping, processing, and preparing data for the Swiffit iOS App.

## Pipeline Overview

You can run the entire pipeline or start from any specific step using the master script:

```bash
# Start from the beginning (Step 1)
python3 scripts/run_pipeline.py

# Start from Step 3 (Enhancement) if you already have cleaned data
python3 scripts/run_pipeline.py --start-at 3
```

The data flows through the scripts in this specific order. All output files are numbered to reflect their stage in the pipeline.

```mermaid
graph TD
    A[getLinks.py] -->|0_products_selenium.json| B[extractData.py]
    B -->|1_raw_scraped.csv| C[sortData.ipynb]
    C -->|2_cleaned_data.csv| D[generate_descriptions.py]
    D -->|3_data_with_descriptions.csv| E[process_data_to_json.py]
    E -->|4_processed_structure.json| F[generate_embeddings.py]
    F -->|5_final_app_data.json| G[generate_image_embeddings.py]
    G -->|6_final_app_data_with_images.json| H[iOS App]
```

---

## Step-by-Step Instructions

### 1. Scraping (Optional)
If you need fresh data from the website.

*   **Script:** `scripts/getLinks.py`
    *   Crawls Uniqlo category pages to find product URLs.
    *   **Output:** `data/0_products_selenium.json`
*   **Script:** `scripts/extractData.py`
    *   **Input:** List of URLs.
    *   **Action:** Visits every product page, scrapes title, price, images, and uses **Ollama (LLM)** to extract material and fit details.
    *   **Output:** `data/1_raw_scraped.csv`

### 2. Cleaning (Notebook)
We clean the data **before** generating descriptions to avoid wasting AI tokens on duplicate or broken items.

*   **File:** `sortData.ipynb`
    *   **Input:** `data/1_raw_scraped.csv`
    *   **Action:** Run all cells to clean up prices, remove duplicates, and standardize formats.
    *   **Output:** `data/2_cleaned_data.csv`

### 3. Enhancement (Marketing Copy)
Generates better product descriptions using AI.

*   **Script:** `scripts/generate_descriptions.py`
    *   **Input:** `data/2_cleaned_data.csv`
    *   **Action:** Uses local LLM to write "description_new".
    *   **Output:** `data/3_data_with_descriptions.csv`

### 4. JSON Conversion
Prepares the data structure for the iOS App.

*   **Script:** `scripts/process_data_to_json.py`
    *   **Input:** `data/3_data_with_descriptions.csv`
    *   **Action:** Creates the complex nested JSON structure (categories, attributes, embedding_text).
    *   **Output:** `data/4_processed_structure.json`

### 5. Text Embeddings
Generates semantic vectors for the text descriptions.

*   **Script:** `scripts/generate_embeddings.py`
    *   **Input:** `data/4_processed_structure.json`
    *   **Action:** Uses **CLIP Model** (PyTorch) to convert `embedding_text` into vector arrays.
    *   **Output:** `data/5_final_app_data.json`

### 6. Image Embeddings (Optional)
Generates semantic vectors for the product images (if downloaded or linked).

*   **Script:** `scripts/generate_image_embeddings.py`
    *   **Input:** `data/5_final_app_data.json`
    *   **Action:** Uses **CLIP Model** (PyTorch) to download images and generate vectors.
    *   **Output:** `data/6_final_app_data_with_images.json`

### 7. Deployment
*   Copy `data/6_final_app_data_with_images.json` (or `data/5_final_app_data.json` if skipping images) to `swiffit/swiffit/products.json`.
*   The iOS app will automatically load it on launch.

---

## Scripts Reference

| Script | Purpose | Key Dependencies |
|--------|---------|------------------|
| `run_pipeline.py` | Master Script | None (Orchestrator) |
| `getLinks.py` | URL Collection | Selenium |
| `extractData.py` | Scraping | Selenium, BeautifulSoup, LangChain |
| `sortData.ipynb` | Cleaning | Pandas, Jupyter |
| `generate_descriptions.py` | Copywriting | Ollama, Requests |
| `process_data_to_json.py` | Formatting | JSON, Pandas |
| `generate_embeddings.py` | Text Vectorization | PyTorch, Transformers (HuggingFace) |
| `generate_image_embeddings.py` | Image Vectorization | PyTorch, PIL, Requests |
| `generate_archetype_scores.py` | Archetype Classification | PyTorch, Transformers (HuggingFace), CLIP |
| `generate_local_data.py` | Local Data Generation | - |