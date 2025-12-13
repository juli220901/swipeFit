# Kaggle Dataset Transformation Pipeline

Dieses Verzeichnis enthält Scripts zur Transformation des Kaggle Fashion Datasets (Myntra) in das App-Format.

Kopieren in die App: cp getDataKaggle/products.json swiffit/swiffit/products.json

## Installation

Installiere die benötigten Python-Module:

```bash
pip install -r requirements.txt
```

## Verwendung

### Komplette Pipeline ausführen

```bash
python run_kaggle_pipeline.py
```

Dies führt automatisch alle 6 Schritte aus:
1. Transformation der Kaggle JSON-Dateien
2. Datenbereinigung (Notebook: `sortDataKaggle.ipynb`)
3. Generierung von Text-Embeddings
4. Generierung von Image-Embeddings (optional)
5. Fusion von Text- und Image-Embeddings
6. Erstellung der finalen `products.json`

### Einzelne Schritte

#### 1. Nur Transformation

```bash
python transform_kaggle_data.py --input_dir data/raw/fashion-dataset/styles --output_file data/kaggle_processed_structure.json
python transform_kaggle_data.py --max-files 100  # Nur die ersten 100 Dateien verarbeiten
```

Optionen:
- `--input_dir`: Verzeichnis mit Kaggle JSON-Dateien (default: `data/raw/fashion-dataset/styles`)
- `--output_file`: Ausgabe-Datei (default: `data/kaggle_processed_structure.json`)
- `--inr_to_eur`: Wechselkurs INR zu EUR (default: 0.011)
- `--no-url-check`: Deaktiviert URL-Verfügbarkeitsprüfung
- `--max-files`: Begrenzt die Anzahl der zu verarbeitenden JSON-Dateien (nützlich zum Testen)
- `--random`: Wählt Dateien zufällig aus statt alphabetisch (nur mit `--max-files`)

#### URL-Check (Option A: Die schnelle, unsichere Methode)

Standardmäßig aktiviert. Das Script prüft, ob die Myntra-Bild-URLs (`http://assets.myntassets.com/...`) noch funktionieren:

- **Vorgehen**: Schneller "Ping" (HEAD Request) an die URL
- **200 OK**: Produkt wird behalten
- **404 oder anderer Fehler**: Produkt wird aus dem Datensatz entfernt

Verwende `--no-url-check` um die Prüfung zu deaktivieren (z.B. für schnelleres Testen).

#### 2. Pipeline-Optionen

```bash
python run_kaggle_pipeline.py --start-at 2  # Startet bei Schritt 2 (1-6 möglich)
python run_kaggle_pipeline.py --skip-image-embeddings  # Überspringt Image-Embeddings (Schritt 4)
python run_kaggle_pipeline.py --max-files 100  # Verarbeitet nur die ersten 100 JSON-Dateien (nützlich zum Testen)
python run_kaggle_pipeline.py --max-files 100 --random  # Wählt 100 Dateien zufällig aus
```

**Pipeline-Schritte:**
- **Schritt 1**: Transformation der Kaggle JSON-Dateien (`transform_kaggle_data.py`)
- **Schritt 2**: Datenbereinigung (Notebook `sortDataKaggle.ipynb`)
- **Schritt 3**: Text-Embeddings generieren (`getData/scripts/generate_embeddings.py`)
- **Schritt 4**: Image-Embeddings generieren (`getData/scripts/generate_image_embeddings.py`, optional)
- **Schritt 5**: Fusion von Text- und Image-Embeddings
- **Schritt 6**: Erstellung der finalen `products.json`

**Hinweis:** Die Pipeline nutzt Scripts aus dem `getData/scripts/` Verzeichnis für die Embedding-Generierung.

## Ausgabe

Die finale `products.json` wird im `getDataKaggle` Ordner erstellt und kann direkt von der iOS-App verwendet werden.

## Datenstruktur

Das Output-Format entspricht dem bestehenden App-Format:
- `id`, `title`, `price`, `description`, `gender`
- `categories`: `{main, sub}`
- `attributes`: `{color, fit, style, occasion, season}`
- `materials`: `{list, is_breathable, is_sustainable}`
- `embedding_text`, `image_link`, `link`, `embedding`

Zusätzliche Felder:
- `brand`, `year`, `rating`, `pattern`, `neck_type`, `sleeve_length`, `age_group`, `additional_images`

