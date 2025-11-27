import pandas as pd
import requests
import json
import time
import sys
import os

# Konfiguration
INPUT_FILE = '../data/daten_bereinigt.csv'
OUTPUT_FILE = '../data/uniqlo_final_with_new_desc.csv'
OLLAMA_API_URL = "http://localhost:11434/api/generate"
MODEL_NAME = "llama3.1" # Oder ein anderes Modell wie 'mistral', 'gemma', etc.

def generate_description(row):
    """
    Generiert eine neue Produktbeschreibung basierend auf den Zeilendaten.
    """
    
    # Daten aus der Zeile extrahieren
    title = row.get('title', '')
    category = row.get('category', '')
    gender = row.get('gender', '')
    material = row.get('material', '')
    color = row.get('color', '')
    original_description = row.get('description', '')
    
    # Prompt erstellen
    prompt = f"""
    Erstelle eine neue, passende Produktbeschreibung für dieses Kleidungsstück.
    Die Beschreibung soll maximal 4 Sätze lang sein, ansprechend klingen und die wichtigsten Merkmale hervorheben.
    Antworte NUR mit der Beschreibung, kein Einleitungstext.

    Produktdetails:
    Titel: {title}
    Kategorie: {category}
    Geschlecht: {gender}
    Material: {material}
    Farbe: {color}
    Originalbeschreibung: {original_description}
    
    Neue Beschreibung:
    """
    
    payload = {
        "model": MODEL_NAME,
        "prompt": prompt,
        "stream": False,
        "options": {
            "temperature": 0.7
        }
    }
    
    try:
        response = requests.post(OLLAMA_API_URL, json=payload)
        response.raise_for_status()
        result = response.json()
        return result.get('response', '').strip()
    except requests.exceptions.HTTPError as e:
        print(f"HTTP Fehler bei '{title}': {e}")
        if response is not None:
             print(f"Server Antwort: {response.text}")
        return None
    except Exception as e:
        print(f"Fehler bei der Generierung für '{title}': {e}")
        return None

def main():
    # Prüfen ob Eingabedatei existiert
    if not os.path.exists(INPUT_FILE):
        print(f"Fehler: Datei {INPUT_FILE} nicht gefunden.")
        # Versuch absoluter Pfad basierend auf Skript-Ort
        script_dir = os.path.dirname(os.path.abspath(__file__))
        abs_input_path = os.path.join(script_dir, INPUT_FILE)
        if os.path.exists(abs_input_path):
            input_path = abs_input_path
            print(f"Datei gefunden unter: {input_path}")
        else:
            return
    else:
        input_path = INPUT_FILE

    print(f"Lade Daten aus {input_path}...")
    try:
        df = pd.read_csv(input_path)
    except Exception as e:
        print(f"Fehler beim Laden der CSV: {e}")
        return

    print(f"Starte Generierung für {len(df)} Produkte mit Modell '{MODEL_NAME}'...")
    print("Dies kann eine Weile dauern.")

    # Neue Spalte initialisieren
    new_descriptions = []
    
    start_time = time.time()
    
    for index, row in df.iterrows():
        print(f"Bearbeite Produkt {index + 1}/{len(df)}: {row.get('title', 'Unbekannt')}")
        
        desc = generate_description(row)
        new_descriptions.append(desc)
        
        # Kleines Delay um Rate Limits (falls vorhanden) zu vermeiden, bei lokalem Ollama meist nicht nötig aber gut fürs Debugging
        # time.sleep(0.1) 

    df['description_new'] = new_descriptions
    
    # Speichern
    output_path = os.path.join(os.path.dirname(input_path), 'uniqlo_final_with_new_desc.csv')
    try:
        df.to_csv(output_path, index=False)
        print(f"Fertig! Datei gespeichert unter: {output_path}")
    except Exception as e:
        print(f"Fehler beim Speichern: {e}")

    end_time = time.time()
    print(f"Dauer: {end_time - start_time:.2f} Sekunden")

if __name__ == "__main__":
    main()

