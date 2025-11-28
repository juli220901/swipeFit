import json
import time
import pandas as pd
import requests # Für Ollama Check
from selenium import webdriver
from selenium.webdriver.chrome.options import Options
from selenium.webdriver.common.by import By
from bs4 import BeautifulSoup
from langchain_ollama import ChatOllama
from langchain_core.prompts import PromptTemplate
from langchain_core.output_parsers import JsonOutputParser
from pydantic import BaseModel, Field
import re

# --- KONFIGURATION ---
INPUT_FILE = "../data/urls.txt"
OUTPUT_FILE = "../data/1_raw_scraped.csv"
MODEL_NAME = "llama3.1"
OLLAMA_URL = "http://localhost:11434"
# ---------------------

# Datenstruktur für das LLM (nur für fehlende Infos)
class ProductInfo(BaseModel):
    material: str = Field(description="Materialzusammensetzung (z.B. 100% Baumwolle) oder N/A")
    gender: str = Field(description="Geschlecht (Men, Women, Kids, Unisex)")
    category: str = Field(description="Kategorie (Hose, T-Shirt, Jacke)")
    color: str = Field(description="Hauptfarbe")

llm = ChatOllama(model=MODEL_NAME, temperature=0, format="json")
parser = JsonOutputParser(pydantic_object=ProductInfo)

prompt = PromptTemplate(
    template="""Analysiere diesen Produkttext von Uniqlo.
    Ergänze fehlende Informationen.
    
    Titel des Produkts: {title}
    
    TEXT:
    {context}
    
    ANTWORTE NUR IM JSON FORMAT:
    {format_instructions}
    """,
    input_variables=["title", "context"],
    partial_variables={"format_instructions": parser.get_format_instructions()},
)

chain = prompt | llm | parser

def setup_driver():
    options = webdriver.ChromeOptions()
    # options.add_argument("--headless") # Zum Testen auskommentiert lassen
    options.add_argument("--window-size=1920,1080")
    options.add_argument("--disable-blink-features=AutomationControlled")
    
    # --- NEU: Anti-Absturz Einstellungen ---
    options.add_argument("--no-sandbox")
    options.add_argument("--disable-dev-shm-usage") # Hilft enorm bei Speicherproblemen!
    options.add_argument("--disable-gpu") # Manchmal hilft das bei Grafik-Glitches
    
    return webdriver.Chrome(options=options)

def extract_json_ld(soup):
    """Sucht nach strukturierten Daten für Google (JSON-LD)"""
    data = {"title": None, "price": None, "image": None, "description": None}
    
    scripts = soup.find_all('script', type='application/ld+json')
    for script in scripts:
        try:
            js = json.loads(script.string)
            # Manchmal ist es eine Liste oder ein Graph
            nodes = js if isinstance(js, list) else (js.get("@graph", [js]) if "@graph" in js else [js])
            
            for node in nodes:
                if node.get("@type") == "Product":
                    data["title"] = node.get("name")
                    data["image"] = node.get("image")
                    if isinstance(data["image"], list): data["image"] = data["image"][0]
                    data["description"] = node.get("description")
                    
                    # Preis suchen
                    offers = node.get("offers")
                    if isinstance(offers, list): offers = offers[0]
                    if offers:
                        data["price"] = f"{offers.get('price')} {offers.get('priceCurrency', 'EUR')}"
                    return data # Treffer!
        except:
            continue
    return data

def process_url(driver, url):
    print(f"\n🔍 Analysiere: {url}")
    try:
        driver.get(url)
        time.sleep(3) # Basis Wartezeit
        
        # 1. Scrollen (Pflicht bei Uniqlo)
        driver.execute_script("window.scrollTo(0, document.body.scrollHeight/3);")
        time.sleep(1)
        
        # 2. Material-Details öffnen (Versuche verschiedene Selektoren)
        try:
            # Suche nach allem was wie ein Button aussieht und "Material" enthält
            buttons = driver.find_elements(By.XPATH, "//*[contains(text(), 'Material')]")
            for btn in buttons:
                try: driver.execute_script("arguments[0].click();", btn)
                except: pass
        except: pass
        time.sleep(1)

        soup = BeautifulSoup(driver.page_source, "html.parser")
        
        # --- PHASE 1: HARTE FAKTEN (JSON-LD) ---
        hard_data = extract_json_ld(soup)
        
        # Fallback: Wenn JSON-LD leer, versuche CSS Selektoren
        if not hard_data["title"]:
            h1 = soup.find("h1")
            if h1: hard_data["title"] = h1.get_text(strip=True)
            
        if not hard_data["price"]:
            # Suche nach Klassen, die oft Preise enthalten
            price_tag = soup.find(class_=re.compile("price", re.I))
            if price_tag: hard_data["price"] = price_tag.get_text(strip=True)

        print(f"   📊 Basis-Daten gefunden: {hard_data['title']} | {hard_data['price']}")

        # --- PHASE 2: CONTEXT FÜR LLM ---
        # Wir geben dem LLM nur Text, wenn wir noch Material/Gender brauchen
        # Text bereinigen
        for tag in soup(["script", "style", "nav", "footer", "header"]):
            tag.decompose()
        
        raw_text = soup.get_text(separator="\n")
        # Leerzeilen weg & kürzen
        clean_text = "\n".join([line.strip() for line in raw_text.splitlines() if line.strip() and len(line) > 3])
        clean_text = clean_text[:6000]

        # --- PHASE 3: KI ANALYSE ---
        ai_data = {}
        try:
            print(f"   🧠 KI analysiert Material & Co... (Textlänge: {len(clean_text)} Zeichen)")
            
            if len(clean_text) < 100:
                print("   ⚠️ Warnung: Sehr wenig Text extrahiert. Scraping eventuell unvollständig.")

            # Invoke Chain
            ai_data = chain.invoke({"title": hard_data["title"] or "", "context": clean_text})
            print(f"   ✅ KI Erfolg: {ai_data}")
            
        except Exception as e:
            print(f"   ❌ KI Fehler: {type(e).__name__}: {e}")
            # Optional: Fallback auf leere Werte
            ai_data = {"material": "N/A", "gender": "N/A", "category": "N/A", "color": "N/A"}

        # ZUSAMMENFÜHREN
        final_row = {
            "brand": "Uniqlo", # Wissen wir sicher
            "title": hard_data["title"] or "N/A",
            "price": hard_data["price"] or "N/A",
            "image_link": hard_data["image"] or "N/A",
            "description": hard_data["description"] or "N/A",
            "link": url,
            # KI Daten
            "category": ai_data.get("category", "N/A"),
            "gender": ai_data.get("gender", "N/A"),
            "material": ai_data.get("material", "N/A"),
            "color": ai_data.get("color", "N/A")
        }
        
        return final_row

    except Exception as e:
        print(f"❌ Kritischer Fehler: {e}")
        return None

def check_ollama():
    """Prüft, ob Ollama läuft und das Modell verfügbar ist."""
    try:
        print(f"Prüfe Ollama Verbindung auf {OLLAMA_URL}...")
        response = requests.get(f"{OLLAMA_URL}/api/tags")
        if response.status_code == 200:
            models = [m['name'] for m in response.json()['models']]
            print(f"✅ Ollama läuft. Verfügbare Modelle: {models}")
            if MODEL_NAME not in models and f"{MODEL_NAME}:latest" not in models:
                print(f"⚠️ ACHTUNG: Modell '{MODEL_NAME}' nicht gefunden! Bitte 'ollama pull {MODEL_NAME}' ausführen.")
        else:
            print(f"⚠️ Ollama antwortet mit Status {response.status_code}")
    except Exception as e:
        print(f"❌ Konnte Ollama nicht erreichen: {e}")
        print("   -> Stelle sicher, dass Ollama läuft ('ollama serve' oder App starten).")

def main():
    check_ollama()
    driver = setup_driver()
    results = []
    
    with open(INPUT_FILE, "r") as f:
        urls = [line.strip() for line in f.readlines() if line.strip()]

    for i, url in enumerate(urls):
        res = process_url(driver, url)
        if res:
            results.append(res)
            # Zwischenspeichern
            pd.DataFrame(results).to_csv(OUTPUT_FILE, index=False)
            
    driver.quit()
    print("Fertig!")

if __name__ == "__main__":
    main()