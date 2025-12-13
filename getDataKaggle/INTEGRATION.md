# Integration der Kaggle-Daten in die iOS-App

## Übersicht

Die generierte `products.json` aus dem Kaggle-Dataset kann direkt in die iOS-App integriert werden.

## Schritte

### 1. JSON-Datei kopieren

Kopiere die generierte `products.json` in den App-Ordner:

```bash
cp getDataKaggle/products.json swiffit/swiffit/products.json
```

Oder manuell in Xcode:
- Öffne Xcode
- Ziehe die `products.json` aus `getDataKaggle/` in den `swiffit/swiffit/` Ordner
- Stelle sicher, dass "Copy items if needed" aktiviert ist
- Wähle das richtige Target aus

### 2. Xcode Target Membership prüfen

In Xcode:
1. Wähle `products.json` im Project Navigator
2. Prüfe im File Inspector (rechts) unter "Target Membership"
3. Stelle sicher, dass das Haupt-Target (z.B. "swiffit") aktiviert ist

### 3. App neu bauen

Die App lädt die Datei automatisch beim Start über `DataService.shared.loadProducts()`.

## Kompatibilität

Das `ClothingItem` Modell wurde angepasst, um:
- ✅ `brand` Feld aus der JSON zu lesen (statt hardcodiert "Uniqlo")
- ✅ Alle Standard-Felder zu unterstützen (categories, attributes, materials, etc.)
- ✅ Zusätzliche Felder zu ignorieren (year, rating, editorial_text, etc. werden ignoriert, aber verursachen keine Fehler)

## Format-Übersicht

Die generierte JSON hat folgende Struktur:
```json
{
  "id": "item_1163",
  "title": "...",
  "price": 9.84,
  "description": "...",
  "gender": "Herren",
  "categories": { "main": "...", "sub": "..." },
  "attributes": { "color": "...", "fit": [...], "style": [...], ... },
  "materials": { "list": [...], "is_breathable": false, "is_sustainable": false },
  "image_link": "...",
  "link": "...",
  "brand": "Nike",
  "embedding": [...],
  // Zusätzliche Felder (werden ignoriert, aber verursachen keine Fehler):
  "year": "2011",
  "rating": 1,
  "editorial_text": "...",
  ...
}
```

## Troubleshooting

**Problem:** App findet `products.json` nicht
- Lösung: Prüfe Target Membership in Xcode
- Lösung: Stelle sicher, dass die Datei im `swiffit/swiffit/` Ordner liegt

**Problem:** Decoding-Fehler
- Lösung: Prüfe die JSON-Syntax (sollte valides JSON sein)
- Lösung: Stelle sicher, dass alle erforderlichen Felder vorhanden sind

**Problem:** Keine Embeddings
- Lösung: Stelle sicher, dass die Pipeline bis Schritt 2 (Text Embeddings) ausgeführt wurde
- Lösung: Prüfe, ob das `embedding` Feld in der JSON vorhanden ist



