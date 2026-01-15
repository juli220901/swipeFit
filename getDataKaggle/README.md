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

Dies führt automatisch alle 7 Schritte aus:
1. Transformation der Kaggle JSON-Dateien
2. Datenbereinigung (Notebook: `sortDataKaggle.ipynb`)
3. Generierung von Text-Embeddings
4. Generierung von Image-Embeddings (optional)
5. Fusion von Text- und Image-Embeddings
6. Generierung von Archetype Scores (CLIP Zero-Shot Classification)
7. Erstellung der finalen `products.json`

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
python run_kaggle_pipeline.py --start-at 2  # Startet bei Schritt 2 (1-7 möglich)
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
- **Schritt 6**: Archetype Scores generieren (`getData/scripts/generate_archetype_scores.py`)
- **Schritt 7**: Erstellung der finalen `products.json`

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

## Datenaufbereitung (Data Preparation)

Die Pipeline durchläuft 7 Schritte, um die rohen Kaggle-Daten in das finale App-Format zu transformieren:

### Schritt 1: Transformation (`transform_kaggle_data.py`)

**Input:** Rohe Kaggle JSON-Dateien aus `data/raw/fashion-dataset/styles/`

**Prozess:**
- Konvertiert Kaggle-Datenstruktur in App-Format
- Extrahiert und strukturiert Produktinformationen (Titel, Preis, Kategorien, Attribute)
- Konvertiert Preise von INR zu EUR (Standard: 0.011)
- Erstellt `embedding_text` Feld (siehe unten)
- Prüft Bild-URLs auf Verfügbarkeit (optional, standardmäßig aktiviert)
- Konvertiert HTTP-URLs zu HTTPS

**Output:** `data/kaggle_processed_structure.json`

### Schritt 2: Datenbereinigung (`sortDataKaggle.ipynb`)

**Input:** `data/kaggle_processed_structure.json`

**Prozess:**
- **Farbnormalisierung:** Standardisiert Farbwerte über ein Mapping (z.B. "navy blue" → "Blue", "off white" → "White")
- **Kategoriefilterung:** Entfernt unerwünschte Kategorien:
  - Main Categories: "Free gifts", "Suspenders", "Churidar", "Salwar", "Patiala"
  - Sub Categories: Beauty-Produkte, Bags, Home Furnishing, etc.
- **Datenvalidierung:** Entfernt Produkte mit fehlenden kritischen Feldern

**Output:** `data/kaggle_cleaned_data.json`

**Hinweis:** In diesem Schritt werden noch keine Embeddings generiert - nur die Datenstruktur wird bereinigt.

### Schritt 3: Text-Embeddings generieren (`getData/scripts/generate_embeddings.py`)

**Input:** `data/kaggle_cleaned_data.json`

**Prozess:**
- Verwendet **CLIP Model** (OpenAI CLIP via HuggingFace Transformers)
- Generiert **zwei verschiedene Text-Embeddings**:
  1. **Standard Embedding** (`embedding`): Aus `embedding_text` Feld (enthält Gender, Title, Color, Style, Materials, Fit)
  2. **Style-Only Embedding** (`embedding_style`): Aus `embedding_text_style` Feld (nur Color, Style, Fit, Materials - ohne Gender/Title/Kategorie)
- Jeder Text wird in einen normalisierten Vektor der Dimension 512 (CLIP Standard) umgewandelt
- Embeddings werden L2-normalisiert (Einheitsvektor)
- Bei fehlendem `embedding_text` wird der `title` als Fallback verwendet
- Das Style-Only Embedding reduziert Kategorie-Bias (z.B. "T-Shirt", "Jersey") und fokussiert auf ästhetische/Stil-Aspekte

**Output:** `data/kaggle_cleaned_with_text_embeddings.json` (enthält `embedding` und `embedding_style` Felder)

### Schritt 4: Image-Embeddings generieren (`getData/scripts/generate_image_embeddings.py`, optional)

**Input:** `data/kaggle_cleaned_with_text_embeddings.json`

**Prozess:**
- Lädt Produktbilder von `image_link` URLs
- Verwendet **CLIP Model** zur Generierung von Bild-Embeddings
- Jedes Bild wird in einen normalisierten Vektor der Dimension 512 umgewandelt
- Embeddings werden L2-normalisiert
- Bei fehlender oder ungültiger URL wird das Produkt übersprungen (behält Text-Embedding)

**Output:** `data/kaggle_cleaned_with_all_embeddings.json` (enthält zusätzlich `image_embedding` Feld)

**Hinweis:** Dieser Schritt kann mit `--skip-image-embeddings` übersprungen werden.

### Schritt 5: Embedding-Fusion

**Input:** `data/kaggle_cleaned_with_all_embeddings.json` (oder Text-Embeddings nur, falls Schritt 4 übersprungen)

**Prozess:**
- **Multi-Embedding Fusion:** Kombiniert Text-, Style- und Image-Embeddings intelligent:
  - **Alle drei vorhanden:** `hybrid = 0.4 * text + 0.3 * style + 0.3 * image`
  - **Text + Style:** `hybrid = 0.6 * text + 0.4 * style`
  - **Text + Image:** `hybrid = 0.5 * text + 0.5 * image` (Original-Verhalten)
  - **Style + Image:** `hybrid = 0.5 * style + 0.5 * image`
  - **Fallback:** Falls nur ein Embedding vorhanden, wird dieses verwendet
- Alle Fusionen werden L2-normalisiert
- Das finale `embedding` Feld wird mit dem Hybrid-Embedding überschrieben
- Zwischenfelder (`image_embedding`, `embedding_style`) werden entfernt (Platzersparnis)

**Output:** `data/kaggle_fused_embeddings.json`

**Vorteil der Style-Only Integration:**
- Reduziert Kategorie-Bias (z.B. "T-Shirt" wird weniger stark gewichtet)
- Fokussiert auf ästhetische/Stil-Aspekte für bessere Stil-basierte Empfehlungen
- Kombiniert semantische (Text), stilistische (Style) und visuelle (Image) Informationen

### Schritt 6: Archetype Scores generieren (`getData/scripts/generate_archetype_scores.py`)

**Input:** `data/kaggle_cleaned_with_all_embeddings.json` (oder `kaggle_fused_embeddings.json` als Fallback)

**Prozess:**
- Verwendet **CLIP Zero-Shot Classification** zur Generierung von Archetype Scores
- Für jedes Produkt werden Ähnlichkeiten zu 8 definierten Archetypes berechnet:
  - `streetwear`, `goth`, `casual_minimalist`, `vintage_retro`, `sport_performance`, `elegant_formal`, `bohemian`, `preppy`
- **Ensemble-Methode**: Jeder Archetype wird durch mehrere Prompt-Varianten repräsentiert (siehe `archetypes_config.json`)
- **Embedding-Quelle**: Verwendet Image-Embedding (80%) + Text-Embedding (20%) für Stil-Erkennung, mit Fallback auf Hybrid-Embedding
- **Temperature Scaling**: Anwendung von Temperature Scaling (default: 0.01) + Softmax-Normalisierung zur Verstärkung von Unterschieden
- **Sparse Storage**: Nur Top 3 Scores oder Scores > 0.1 werden gespeichert (Platzersparnis)

**Output:** `data/kaggle_with_archetype_scores.json` (enthält `archetype_scores` Feld pro Produkt)

**Zweck:** Ermöglicht stilbasierte Empfehlungen über Kategorien hinweg (z.B. Streetwear-T-Shirt wird mit Streetwear-Jacke empfohlen, auch wenn Kategorien unterschiedlich sind).

### Schritt 7: Finale Ausgabe

**Input:** `data/kaggle_with_archetype_scores.json`

**Prozess:**
- Kopiert die Datei nach `products.json` im `getDataKaggle` Verzeichnis
- Datei ist bereit für die iOS-App

**Output:** `products.json`

## Embedding-Zusammensetzung

### Embedding-Text (`embedding_text`)

Das `embedding_text` Feld wird in Schritt 1 erstellt und enthält eine optimierte Textrepräsentation für CLIP:

**Zusammensetzung (in dieser Reihenfolge):**
1. **Gender** (z.B. "Men", "Women", "Unisex")
2. **Title** (Produkttitel)
3. **Color** (Farbe aus `attributes.color`)
4. **Style Tags** (aus `attributes.style` - Liste wird erweitert)
5. **Materials** (aus `materials.list` - Liste wird erweitert)
6. **Fit Tags** (aus `attributes.fit` - Liste wird erweitert)

**Beispiel:**
```
"Men Blue T-Shirt Casual Cotton Regular Fit"
```

**Deduplizierung:** Wörter werden dedupliziert (case-insensitive), um Redundanz zu vermeiden.

### Style-Only Embedding-Text (`embedding_text_style`)

Das `embedding_text_style` Feld wird in Schritt 1 erstellt und enthält eine **kategorie-freie** Textrepräsentation für CLIP:

**Zusammensetzung (in dieser Reihenfolge):**
1. **Color** (Farbe aus `attributes.color`)
2. **Style Tags** (aus `attributes.style` - Liste wird erweitert)
3. **Fit Tags** (aus `attributes.fit` - Liste wird erweitert)
4. **Materials** (aus `materials.list` - Liste wird erweitert)
5. **"Fashion aesthetic"** (allgemeiner Stil-Deskriptor)

**Wichtig:** Gender und Title werden **bewusst weggelassen**, um Kategorie-Bias zu vermeiden (z.B. "T-Shirt", "Jersey", "Pant" werden nicht im Embedding-Text enthalten).

**Beispiel:**
```
"Blue Casual Regular Fit Cotton Fashion aesthetic"
```

**Deduplizierung:** Wörter werden dedupliziert (case-insensitive), um Redundanz zu vermeiden.

### Text-Embedding (`embedding`)

- **Modell:** CLIP (OpenAI CLIP via HuggingFace)
- **Dimension:** 512 (CLIP Standard)
- **Normalisierung:** L2-normalisiert (Einheitsvektor)
- **Input:** `embedding_text` Feld (oder `title` als Fallback)
- **Token-Limit:** Maximal 77 Tokens (CLIP Limit, automatisch getrunkt)
- **Enthält:** Gender, Title, Color, Style, Materials, Fit (vollständige Produktinformation)

### Style-Only Embedding (`embedding_style`)

- **Modell:** CLIP (gleiches Modell wie Text)
- **Dimension:** 512 (CLIP Standard)
- **Normalisierung:** L2-normalisiert (Einheitsvektor)
- **Input:** `embedding_text_style` Feld
- **Token-Limit:** Maximal 77 Tokens (CLIP Limit, automatisch getrunkt)
- **Enthält:** Nur Color, Style, Fit, Materials (ohne Gender/Title/Kategorie)
- **Zweck:** Reduziert Kategorie-Bias und fokussiert auf ästhetische/Stil-Aspekte

### Image-Embedding (`image_embedding`)

- **Modell:** CLIP (gleiches Modell wie Text)
- **Dimension:** 512 (CLIP Standard)
- **Normalisierung:** L2-normalisiert (Einheitsvektor)
- **Input:** Produktbild von `image_link` URL
- **Format:** RGB-Bild, automatisch konvertiert

### Finales Hybrid-Embedding (`embedding`)

Das finale `embedding` Feld im Output ist ein **Multi-Modal Hybrid-Embedding**, das Text-, Style- und Bildinformationen intelligent kombiniert:

**Fusion-Strategien (priorisiert):**

1. **Alle drei Embeddings vorhanden (Text + Style + Image):**
   ```
   hybrid = 0.4 * text_embedding + 0.3 * embedding_style + 0.3 * image_embedding
   hybrid = L2_normalize(hybrid)
   ```
   - Text erhält höchstes Gewicht (0.4) für semantische Information
   - Style und Image erhalten je 0.3 für ausgewogene Stil- und visuelle Repräsentation

2. **Text + Style (kein Image):**
   ```
   hybrid = 0.6 * text_embedding + 0.4 * embedding_style
   hybrid = L2_normalize(hybrid)
   ```
   - Kombiniert vollständige Produktinformation mit Stil-Fokus

3. **Text + Image (kein Style):**
   ```
   hybrid = 0.5 * text_embedding + 0.5 * image_embedding
   hybrid = L2_normalize(hybrid)
   ```
   - Original-Verhalten für Rückwärtskompatibilität

4. **Style + Image (kein Text):**
   ```
   hybrid = 0.5 * embedding_style + 0.5 * image_embedding
   hybrid = L2_normalize(hybrid)
   ```
   - Fokus auf Stil und visuelle Aspekte

5. **Fallbacks (nur ein Embedding):**
   - Falls nur Text: `embedding = text_embedding`
   - Falls nur Style: `embedding = embedding_style`
   - Falls nur Image: `embedding = image_embedding`

**Vorteile des Multi-Modal Hybrid-Embeddings:**
- **Reduzierter Kategorie-Bias:** Style-Only Embedding fokussiert auf ästhetische Aspekte ohne Kategorie-Informationen
- **Bessere Stil-Empfehlungen:** Kombiniert semantische (Text), stilistische (Style) und visuelle (Image) Informationen
- **Flexible Gewichtung:** Unterschiedliche Gewichtungen je nach verfügbarer Information
- **Robustheit:** Funktioniert auch wenn einzelne Embeddings fehlen

**Dimension:** 512 (wie die einzelnen Embeddings)
**Normalisierung:** L2-normalisiert (Einheitsvektor)

## Archetype Scores

### Was sind Archetype Scores?

Archetype Scores sind stilbasierte Klassifikationen, die jedem Produkt zugeordnet werden. Sie ermöglichen es dem Empfehlungsalgorithmus, Produkte über Kategorien hinweg zu empfehlen, wenn sie den gleichen Stil haben (z.B. Streetwear-T-Shirt mit Streetwear-Jacke).

### Verfügbare Archetypes

Die Pipeline generiert Scores für 8 definierte Archetypes (siehe `archetypes_config.json`):

1. **streetwear**: Urban, trendy, oversized, hypebeast style
2. **goth**: Dark aesthetic, gothic style, alternative fashion
3. **casual_minimalist**: Simple, clean, basic casual wear
4. **vintage_retro**: Retro style, vintage aesthetic, classic
5. **sport_performance**: Athletic, sporty, activewear
6. **elegant_formal**: Sophisticated, business attire, professional
7. **bohemian**: Boho chic, free-spirited, boho aesthetic
8. **preppy**: Classic preppy style, preppy casual wear

### Wie werden Archetype Scores generiert?

1. **Ensemble-Prompts**: Jeder Archetype wird durch mehrere Prompt-Varianten repräsentiert (z.B. "streetwear fashion clothing", "urban aesthetic outfit", etc.)
2. **CLIP Zero-Shot Classification**: Für jedes Produkt wird die Cosine Similarity zu allen Archetype-Anchor-Vektoren berechnet
3. **Multi-Modal Input**: Verwendet Image-Embedding (80%) + Text-Embedding (20%) für bessere Stil-Erkennung
4. **Temperature Scaling**: Anwendung von Temperature Scaling (0.01) + Softmax zur Verstärkung von Unterschieden
5. **Sparse Storage**: Nur Top 3 Scores oder Scores > 0.1 werden gespeichert

### Verwendung im Empfehlungsalgorithmus

Die Archetype Scores werden im `RecommendationService` verwendet, um einen **Archetype Boost** zu berechnen:

- Wenn ein Nutzer viele Produkte mit einem bestimmten Archetype liked, wird dieser Archetype in den User-Präferenzen gespeichert
- Produkte mit hohen Scores für diesen Archetype erhalten einen Boost im Ranking
- Dies ermöglicht stilbasierte Empfehlungen über Kategorien hinweg

Siehe [ALGO_README.md](../ALGO_README.md) für Details zum Empfehlungsalgorithmus.
