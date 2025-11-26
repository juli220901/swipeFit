# getData Workflow

Dieser Ordner enthält alle Skripte und Daten, um Produktinformationen zu scrapen, zu bereinigen und für die iOS-App (`swiffit`) vorzubereiten.

## Übersicht des Workflows

Der Prozess besteht aus 3 Hauptschritten:
1. **Datenbeschaffung (Scraping)**: URLs sammeln und Produktdetails extrahieren.
2. **Datenbereinigung**: Die Rohdaten sortieren, filtern und formatieren.
3. **Swift-Code Generierung**: Die bereinigten Daten in eine Swift-Datei konvertieren, die die App nutzen kann.

---

## Schritt-für-Schritt Anleitung

### 1. Daten Scrapen (Optional)

Wenn du neue Produkte hinzufügen möchtest, musst du diese zunächst scrapen.

*   **URLs sammeln**:
    Nutze `scripts/getLinks.py`, um Produktlinks zu sammeln.
    *   Input: `data/uniqlo_produkte.txt` (Liste von Start-URLs/Kategorien)
    *   Output: `data/products_selenium.json`

*   **Details extrahieren**:
    Nutze `scripts/extractData.py`, um Details zu den URLs zu laden (benötigt eine Liste von URLs in `data/urls.txt`).
    *   Input: `data/urls.txt`
    *   Output: `data/uniqlo_final2.csv` (Rohdaten)

### 2. Daten Bereinigen (Wichtig!)

Bevor die Daten in die App kommen, müssen sie bereinigt werden (Duplikate entfernen, Formate anpassen, etc.).

1.  Öffne das Jupyter Notebook `sortData.ipynb`.
2.  Stelle sicher, dass deine Rohdaten (z.B. aus Schritt 1) im `data/`-Ordner liegen (standardmäßig erwartet das Notebook `data/uniqlo_final.csv`). Ggf. musst du die Datei aus Schritt 1 umbenennen oder den Pfad im Notebook anpassen.
3.  Führe alle Zellen ("Run All") aus.
4.  **Ergebnis**: Das Notebook erstellt die Datei **`data/daten_bereinigt.csv`**. Diese Datei ist die saubere Basis für die App.

### 3. Swift-Datei Generieren

Damit die iOS-App die neuen Daten kennt, müssen sie in Swift-Code umgewandelt werden.

1.  Öffne ein Terminal.
2.  Navigiere in den Scripts-Ordner:
    ```bash
    cd getData/scripts
    ```
3.  Führe das Generator-Skript aus:
    ```bash
    python generate_local_data.py
    ```
    *   **Was passiert hier?** Das Skript liest `../data/daten_bereinigt.csv` und überschreibt automatisch die Datei `../../swiffit/swiffit/Models/LocalData.swift`.

### 4. App Starten

1.  Öffne das Xcode-Projekt (`swiffit.xcodeproj`).
2.  Baue und starte die App (Cmd + R).
3.  Die App verwendet nun automatisch die neuen Daten aus `LocalData.swift`.

---

## Ordnerstruktur

*   **`data/`**: Enthält alle CSV, JSON und TXT Dateien (Input & Output).
*   **`scripts/`**: Enthält die Python-Skripte (`extractData.py`, `generate_local_data.py`, `getLinks.py`).
*   **`sortData.ipynb`**: Notebook zur Datenanalyse und Bereinigung.

