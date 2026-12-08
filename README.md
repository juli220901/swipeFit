# SwipeFit

**Mode entdecken mit einem Swipe.**
iOS-App im Stil von Tinder, nur für Kleidung: Nach rechts gefällt mir, nach links nicht.
Mit jedem Swipe lernt ein Empfehlungsalgorithmus auf Basis von CLIP-Embeddings
deinen Stil und zeigt dir Teile, die wirklich zu dir passen.

> **Hinweis:** SwipeFit wird nicht mehr weiterentwickelt. Die App läuft mit
> erfundenen Beispieldaten im Demo-Modus, ganz ohne Konto oder Backend.

![Swift](https://img.shields.io/badge/Swift-F05138?logo=swift&logoColor=white)
![SwiftUI](https://img.shields.io/badge/SwiftUI-iOS_26-0A84FF)
![Firebase](https://img.shields.io/badge/Firebase-Auth_·_Firestore-FFCA28?logo=firebase&logoColor=black)
![CLIP](https://img.shields.io/badge/CLIP-ViT--B%2F32-412991)
![Python](https://img.shields.io/badge/Python-Daten--Pipeline-3776AB?logo=python&logoColor=white)

<p align="center">
  <img src="docs/images/feed.png" width="230" alt="Feed mit Produktkarte">
  <img src="docs/images/favoriten.png" width="230" alt="Favoriten">
  <img src="docs/images/einstellungen.png" width="230" alt="Einstellungen mit Algorithmus-Status">
</p>

<p align="center"><em>Screenshots mit den erfundenen Beispieldaten aus dem Demo-Modus.</em></p>

## Landingpage

Für den geplanten Launch gab es eine eigene Landingpage mit Live-Demo und
Erklärung der KI-Technologie (Tailwind, GSAP). Der Code liegt im Branch
[`kaggledatanewalgo`](https://github.com/juli220901/swipeFit/tree/kaggledatanewalgo/swipfitLandingPage).

<p align="center">
  <img src="docs/images/landingpage.png" width="100%" alt="SwipeFit-Landingpage">
</p>

## So funktioniert die Empfehlung

```mermaid
flowchart LR
    A[Produkt-Katalog<br/>mit CLIP-Embeddings] --> B[Harte Filter<br/>Geschlecht · Kategorie · Farbe]
    B --> C[Ranking<br/>Kosinus-Ähnlichkeit + Soft Boosts]
    C --> D[Mix aus 10 Karten<br/>60 % passend · 30 % Entdecken · 10 % Wildcard]
    D --> E[Swipe]
    E -->|gewichtetes Signal| F[Nutzerprofil<br/>512-dim. Vektor]
    F --> C
```

- **Embeddings:** Jedes Produkt wird mit CLIP (`openai/clip-vit-base-patch32`) aus
  Bild und Text in einen 512-dimensionalen Vektor übersetzt. Das Nutzerprofil ist
  ein Vektor im selben Raum. Die Kosinus-Ähnlichkeit bestimmt die Reihenfolge.
- **Soft Boosts:** Material, Anlass und Marke, die du oft likest, geben einen
  Bonus, ohne andere Teile ganz auszuschließen.
- **Nicht nur links oder rechts:** Wie du swipest, zählt mit.

  | Aktion | Gewicht |
  | --- | ---: |
  | Like nach Blick in die Details | +1,5 |
  | Langsames Like (> 3 s) | +1,2 |
  | Like | +1,0 |
  | Dislike nach Blick in die Details | −0,2 |
  | Dislike | −0,5 |
  | Schnelles Dislike (< 0,8 s) | −0,8 |
  | Rückgängig | −1,5 |

- **Profil mit Gedächtnis:** Vor jedem Update wird das Profil mit 0,99 multipliziert.
  Alte Vorlieben verblassen so langsam, und der Feed passt sich an.
- **Gegen die Filterblase:** Nur 60 % der Karten sind Top-Treffer. 30 % kommen aus
  dem erweiterten Umfeld, 10 % sind bewusst zufällig.

Alle Details: [ALGO_README.md](ALGO_README.md)

## Funktionen

- Swipe-Feed mit Detailansicht, Rückgängig und Teilen
- Filter nach Kategorie, Farbe und Geschlecht
- Favoriten, auch in eigenen Gruppen
- Konto mit E-Mail oder Sign in with Apple, Profil und Favoriten werden in Firestore synchronisiert
- Einstellungen mit Live-Status des Algorithmus und Feed-Reset
- **Demo-Modus** ohne Konto: Daten bleiben nur auf dem Gerät

## Technik

| Bereich | Umsetzung |
| --- | --- |
| App | SwiftUI, MVVM (`FeedViewModel`), iOS 26 |
| Empfehlung | `RecommendationService`: Vektorrechnung und Scoring direkt auf dem Gerät |
| Backend | Firebase Auth, Cloud Firestore (Profilvektor, Präferenzen, Favoriten) |
| Daten-Pipeline | Python: Scraping mit Selenium, Bereinigung mit pandas, Embeddings mit CLIP (PyTorch, Hugging Face) |

### Aufbau

| Ordner | Inhalt |
| --- | --- |
| `swiffit/` | iOS-App: Models, Services, ViewModels, Views |
| `swiffit/swiffit/SampleData/` | Bilder der Beispielprodukte |
| `getData/` | Daten-Pipeline: Produktdaten sammeln, aufbereiten, Embeddings berechnen ([README](getData/README.md)) |
| `sample-data/` | Generator für die Beispieldaten |
| `docs/images/` | Screenshots für dieses README |

### Branches

| Branch | Stand |
| --- | --- |
| `main` | Diese Version: App mit Daten-Pipeline aus `getData/` |
| `kaggledatanewalgo` | Weiterentwicklung mit neuer Pipeline für Affiliate-Produktfeeds, Archetyp-Scores und Landingpage |

## Selbst ausprobieren

1. `swiffit/swiffit.xcodeproj` in Xcode öffnen. Die Swift-Pakete lädt Xcode automatisch.
2. Unter *Signing & Capabilities* das eigene Team auswählen.
3. Starten. Ohne Firebase-Konfiguration startet die App direkt im **Demo-Modus**
   mit den Beispieldaten.

Mit eigenem Firebase-Projekt funktionieren auch Konten und Synchronisierung (siehe unten).
Den Demo-Modus erreicht man dann über **„Ohne Konto ausprobieren“** auf dem
Login-Bildschirm oder mit dem Startargument `-demo`.

## Was in diesem Repo fehlt

| Was fehlt | Wofür | Wo es hingehört | Woher |
| --- | --- | --- | --- |
| `GoogleService-Info.plist` | Verbindung zu Firebase (Konten, Synchronisierung). Ohne die Datei läuft die App im Demo-Modus. | `swiffit/swiffit/`, neben `GoogleService-Info.example.plist` | Firebase-Konsole → Projekteinstellungen → Deine Apps → iOS-App. Die Vorlage zeigt den Aufbau. |
| Echte Produktdaten | Der ursprüngliche Katalog stammte aus Händler-Websites und Produktfeeds. Deren Daten und Bilder dürfen nicht weitergegeben werden. | `swiffit/swiffit/products.json` (ersetzt die Beispieldaten) | Mit der Pipeline in `getData/` selbst erzeugen |
| Zwischenstände der Pipeline | Gescrapte Rohdaten und Embeddings | `getData/data/` (per `.gitignore` ausgeschlossen) | Entstehen beim Ausführen der Pipeline |

### Beispieldaten

`swiffit/swiffit/products.json` enthält 20 **erfundene** Produkte mit gezeichneten
Illustrationen. Ihre Embeddings sind nicht mit CLIP berechnet, sondern so
konstruiert, dass sich Teile derselben Kategorie, Farbe und Stilrichtung ähneln.
Dadurch reagiert der Algorithmus nachvollziehbar.

```bash
python3 sample-data/generate_sample_data.py   # erzeugt products.json und SampleData/ neu
```
