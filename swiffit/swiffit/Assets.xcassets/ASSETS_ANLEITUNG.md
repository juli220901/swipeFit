# Assets.xcassets - Anleitung für Swift/iOS

## Wo müssen Assets hin?

**Korrekter Pfad:**
```
swiffit/swiffit/Assets.xcassets/
```

## Struktur von Assets.xcassets

```
Assets.xcassets/
├── Contents.json                    # Root-Config
├── AppIcon.appiconset/              # App-Icon (wichtig!)
│   ├── Contents.json
│   └── *.png                        # Alle Icon-Größen
├── AccentColor.colorset/            # Farben
│   └── Contents.json
└── [dein-asset].imageset/           # Eigene Bilder
    ├── Contents.json
    └── *.png                        # 1x, 2x, 3x Varianten
```

## App-Icon Setup

**Pfad:** `Assets.xcassets/AppIcon.appiconset/`

**Wichtig:**
- Alle PNG-Dateien müssen direkt im `AppIcon.appiconset/` Ordner sein
- Die `Contents.json` muss alle Icon-Größen referenzieren
- Mindestens ein 1024x1024 Icon für App Store erforderlich

## Eigene Bilder hinzufügen

### 1. Neues Image Set erstellen

**In Xcode:**
1. Rechtsklick auf `Assets.xcassets`
2. "New Image Set" wählen
3. Name vergeben (z.B. "logo")

**Oder manuell:**
```bash
mkdir -p Assets.xcassets/logo.imageset
```

### 2. Bilder hinzufügen

```
logo.imageset/
├── Contents.json
├── logo.png        # 1x
├── logo@2x.png     # 2x (optional)
└── logo@3x.png     # 3x (optional)
```

### 3. Contents.json erstellen

```json
{
  "images" : [
    {
      "filename" : "logo.png",
      "idiom" : "universal",
      "scale" : "1x"
    },
    {
      "filename" : "logo@2x.png",
      "idiom" : "universal",
      "scale" : "2x"
    },
    {
      "filename" : "logo@3x.png",
      "idiom" : "universal",
      "scale" : "3x"
    }
  ],
  "info" : {
    "author" : "xcode",
    "version" : 1
  }
}
```

## In Swift verwenden

### Images
```swift
Image("logo")              // Name des Image Sets
    .resizable()
    .scaledToFit()
```

### Colors
```swift
Color("AccentColor")       // Name des Color Sets
```

### System Icons
```swift
Image(systemName: "heart.fill")
```

## Xcode Target Membership

**Wichtig:** Alle Assets müssen im Xcode-Projekt sein:

1. Dateien in Xcode ziehen
2. "Copy items if needed" aktivieren
3. Target Membership prüfen (rechts im File Inspector)
4. Haupt-Target muss aktiviert sein

## Troubleshooting

**Problem:** "CompileAssetCatalogVariant failed"
- Lösung: Prüfe, ob alle referenzierten PNG-Dateien existieren
- Lösung: Prüfe `Contents.json` Syntax
- Lösung: Stelle sicher, dass Assets im richtigen Ordner sind

**Problem:** Assets werden nicht gefunden
- Lösung: Prüfe Target Membership
- Lösung: Clean Build Folder (Cmd+Shift+K)
- Lösung: Prüfe, ob Asset-Name in Swift korrekt ist (Groß-/Kleinschreibung beachten)

**Problem:** App-Icon fehlt
- Lösung: Stelle sicher, dass Bilder in `AppIcon.appiconset/` sind (nicht in `Assets/AppIcon.appiconset/`)
- Lösung: Prüfe `ASSETCATALOG_COMPILER_APPICON_NAME` in Build Settings





