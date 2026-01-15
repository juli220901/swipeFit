# SwipeFit

Eine iOS-App für personalisierte Mode-Empfehlungen basierend auf Swipe-Interaktionen und Machine Learning.

## 📱 Überblick

SwipeFit ist eine Tinder-ähnliche App für Mode, die Nutzer durch Swipe-Gesten Produkte vorschlägt und dabei aus jedem Swipe lernt. Die App verwendet:

- **Vector Embeddings** (CLIP) für visuelle und semantische Ähnlichkeitsberechnung
- **Archetype Scores** für stilbasierte Empfehlungen über Kategorien hinweg
- **Soft Boosts** für Material-, Occasion- und Brand-Präferenzen
- **Echtzeit-Lernen** durch gewichtete Interaktionsanalyse (Dwell Time, Detail-Ansicht)

## 🏗️ Projektstruktur

```
swipeFit/
├── swiffit/                    # iOS App (SwiftUI)
│   └── swiffit/
│       ├── Models/             # Datenmodelle (Product, UserPreferences, etc.)
│       ├── Services/           # RecommendationService, AuthManager, DataService
│       ├── Views/              # UI-Komponenten
│       └── ViewModels/         # FeedViewModel
│
├── getData/                    # Web-Scraping Pipeline (Uniqlo)
│   ├── scripts/                # Python-Scripts für Datenverarbeitung
│   └── data/                   # Verarbeitete Daten
│
├── getDataKaggle/              # Kaggle Dataset Transformation Pipeline
│   ├── transform_kaggle_data.py
│   ├── run_kaggle_pipeline.py  # Master Pipeline (7 Schritte)
│   ├── archetypes_config.json  # Archetype-Definitionen
│   └── data/                   # Verarbeitete Kaggle-Daten
│
├── ALGO_README.md              # Detaillierte Algorithmus-Dokumentation
└── README.md                   # Diese Datei
```

## 🚀 Schnellstart

### iOS App

1. Öffne `swiffit/swiffit.xcodeproj` in Xcode
2. Stelle sicher, dass `GoogleService-Info.plist` vorhanden ist (Firebase)
3. Kopiere `products.json` in `swiffit/swiffit/` (siehe Daten-Pipelines unten)
4. Build & Run

### Daten-Pipelines

#### Option 1: Kaggle Dataset (Empfohlen)

```bash
cd getDataKaggle
pip install -r requirements.txt
python run_kaggle_pipeline.py
cp products.json ../swiffit/swiffit/products.json
```

Siehe [getDataKaggle/README.md](getDataKaggle/README.md) für Details.

#### Option 2: Web-Scraping (Uniqlo)

```bash
cd getData
python3 scripts/run_pipeline.py
cp data/6_final_app_data_with_images.json ../swiffit/swiffit/products.json
```

Siehe [getData/README.md](getData/README.md) für Details.

## 🧠 Empfehlungsalgorithmus

Der Algorithmus verwendet:

1. **Vector Similarity**: Cosine Similarity zwischen User Profile Vector und Product Embeddings
2. **Archetype Boosts**: Stilbasierte Empfehlungen über Kategorien hinweg (Streetwear, Minimalist, etc.)
3. **Soft Boosts**: Material-, Occasion- und Brand-Präferenzen
4. **Bucket Strategy**: 60/30/10 Mix aus Core Relevance, Discovery und Wildcards
5. **Temporal Decay**: Alte Präferenzen verblassen langsam (Faktor 0.99)

Siehe [ALGO_README.md](ALGO_README.md) für die vollständige Dokumentation.

## 📊 Datenformat

Die App erwartet `products.json` mit folgender Struktur:

```json
{
  "products": [
    {
      "id": "...",
      "title": "...",
      "price": 29.99,
      "description": "...",
      "gender": "Men",
      "categories": { "main": "...", "sub": "..." },
      "attributes": { "color": "...", "fit": "...", "style": [...], ... },
      "materials": { "list": [...], "is_breathable": true, ... },
      "embedding": [0.123, 0.456, ...],  // 512-dim CLIP Vector
      "archetype_scores": {              // Optional: Top 3 Archetypes
        "streetwear": 0.85,
        "casual_minimalist": 0.12
      },
      "image_link": "https://...",
      "link": "https://..."
    }
  ]
}
```

## 🔧 Technologien

- **iOS**: SwiftUI, Firebase Authentication
- **ML**: CLIP (OpenAI) für Embeddings, Zero-Shot Classification für Archetypes
- **Data Processing**: Python, PyTorch, Transformers (HuggingFace)
- **Data Sources**: Kaggle Fashion Dataset (Myntra), Web-Scraping (Uniqlo)

## 📚 Dokumentation

- [ALGO_README.md](ALGO_README.md) - Empfehlungsalgorithmus im Detail
- [getData/README.md](getData/README.md) - Web-Scraping Pipeline
- [getDataKaggle/README.md](getDataKaggle/README.md) - Kaggle Dataset Pipeline

## 🎯 Features

- ✅ Swipe-basierte Interaktion (Like/Dislike)
- ✅ Echtzeit-Lernen aus User-Verhalten
- ✅ Archetype-basierte Stil-Empfehlungen
- ✅ Favoriten-System
- ✅ Filter (Gender, Category, Color)
- ✅ Firebase Authentication
- ✅ Persistente User-Präferenzen

## 📝 Lizenz

Privat / Proprietär


