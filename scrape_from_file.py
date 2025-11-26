import json
import time
from concurrent.futures import ThreadPoolExecutor
from selenium import webdriver
from selenium.webdriver.chrome.service import Service
from selenium.webdriver.chrome.options import Options
from selenium.webdriver.common.by import By
from selenium.webdriver.support.ui import WebDriverWait
from selenium.webdriver.support import expected_conditions as EC
from webdriver_manager.chrome import ChromeDriverManager

# ==========================================
# --- DEINE KONFIGURATION ---
# ==========================================

MAX_WORKERS = 3       # Wie viele Browser gleichzeitig? (3-5 empfohlen)

START_INDEX = 0       # Bei welchem Link starten? (0 = Der erste Link)
LIMIT       = 5      # Wie viele Links sollen bearbeitet werden? (z.B. 20)

# Beispiel:
# START_INDEX = 0, LIMIT = 10  -> Macht Link 1 bis 10
# START_INDEX = 50, LIMIT = 50 -> Macht Link 51 bis 100 (gut zum Fortsetzen)
# ==========================================


def scrape_single_product(url):
    """Hybrid-Methode: Nutzt Selenium um JSON-LD (SEO Daten) auszulesen"""
    
    chrome_options = Options()
    chrome_options.add_argument("--headless") 
    chrome_options.add_argument("--window-size=1920,1080") # Wichtig für Desktop-Ansicht
    chrome_options.add_argument("--disable-blink-features=AutomationControlled")
    # Wichtig: Deutsche Sprache erzwingen, damit wir nach "Material" suchen können
    chrome_options.add_argument("--lang=de-DE") 
    chrome_options.add_argument("user-agent=Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36")
    chrome_options.add_argument("--log-level=3")

    driver = webdriver.Chrome(service=Service(ChromeDriverManager().install()), options=chrome_options)
    
    # Standard-Werte (leer)
    product_data = {
        "id": url.split('products/')[1].split('/')[0] if 'products/' in url else "Unknown",
        "title": "",
        "price": 0.0,
        "description": "",
        "material": "",
        "image": "",
        "url": url,
        "status": "Unknown"
    }
    
    try:
        print(f"🚀 Lade: {product_data['id']}...")
        driver.get(url)
        time.sleep(2) # Kurz warten

        # --- SCHRITT 1: PREIS & STATUS (Live vom HTML) ---
        # Der Preis steht selten im JSON-LD korrekt, wenn er reduziert ist, daher holen wir ihn aus dem HTML
        try:
            price_elem = WebDriverWait(driver, 5).until(
                EC.presence_of_element_located((By.CLASS_NAME, "fr-ec-price-text"))
            )
            price_text = price_elem.text.replace("€", "").replace(",", ".").strip()
            product_data['price'] = float(price_text)
        except:
            product_data['price'] = 0.0

        src = driver.page_source
        if any(x in src for x in ["Ausverkauft", "Out of stock", "Nicht verfügbar"]):
            product_data['status'] = "Out of Stock"
        else:
            product_data['status'] = "In Stock"

        # --- SCHRITT 2: JSON-LD AUSLESEN (Der "Magic Trick") ---
        # Wir holen die strukturierten Daten, die Uniqlo für Google bereitstellt
        try:
            script_content = driver.find_element(By.XPATH, '//script[@type="application/ld+json"]').get_attribute("innerHTML")
            json_data = json.loads(script_content)
            
            # Manchmal ist es eine Liste, manchmal ein Dictionary mit @graph
            nodes = []
            if isinstance(json_data, dict) and "@graph" in json_data:
                nodes = json_data["@graph"]
            elif isinstance(json_data, list):
                nodes = json_data
            else:
                nodes = [json_data]

            for node in nodes:
                if node.get("@type") == "Product":
                    # Titel
                    product_data['title'] = node.get("name", "")
                    
                    # Beschreibung (Ist hier oft sauberer als im HTML)
                    raw_desc = node.get("description", "")
                    # HTML Tags entfernen falls vorhanden & sauber machen
                    product_data['description'] = raw_desc.replace("&nbsp;", " ").strip()
                    
                    # Bild (Hohe Qualität)
                    if not product_data['image']:
                        product_data['image'] = node.get("image", "")
                    
                    break # Fertig, wenn Produkt gefunden

        except Exception as e:
            print(f"  ⚠️ JSON-LD Fehler: {e}")

        # --- SCHRITT 3: FALLBACKS & MATERIAL (HTML Scraping) ---
        
        # Wenn Titel immer noch fehlt (Fallback HTML)
        if not product_data['title']:
            try: product_data['title'] = driver.find_element(By.TAG_NAME, "h1").text
            except: pass

        # Material (Steht fast nie im JSON-LD, müssen wir suchen)
        # Wir suchen nach dem Accordion Button und versuchen den Textinhalt zu erzwingen
        try:
            # Versuch 1: Direkt über ID (oft versteckt)
            mat_elem = driver.find_element(By.ID, "productMaterialDescription-content")
            mat_text = driver.execute_script("return arguments[0].textContent;", mat_elem).strip()
            product_data['material'] = " ".join(mat_text.split())
        except:
            # Versuch 2: Suche nach Text "Material" und nimm das Element danach
            try:
                # Finde alle Divs, nimm das, das lang genug ist und "%" enthält
                # Das ist eine "Brute Force" Methode, wenn IDs versagen
                elements = driver.find_elements(By.XPATH, "//div[contains(text(), '%')]")
                for el in elements:
                    txt = el.text
                    if "Baumwolle" in txt or "Polyester" in txt or "Elasthan" in txt:
                        product_data['material'] = txt
                        break
            except:
                product_data['material'] = ""

        # Debug Ausgabe
        t_short = product_data['title'][:15]
        print(f"✅ Fertig: {t_short}.. | {product_data['price']}€ | Mat: {len(product_data['material'])} Zeichen")

    except Exception as e:
        print(f"❌ Kritischer Fehler bei {url}: {e}")
        return None
    finally:
        driver.quit() 
        
    return product_data


def run_scraper():
    # 1. Datei lesen
    try:
        with open("uniqlo_produkte.txt", "r") as f:
            all_urls = [line.strip() for line in f.readlines() if line.strip()]
    except:
        print("❌ Datei 'uniqlo_produkte.txt' nicht gefunden!")
        return

    total_links = len(all_urls)
    
    # 2. Links beschneiden (Slicing)
    # Wir berechnen den End-Index. Wenn er größer als die Liste ist, nimmt Python automatisch das Ende.
    end_index = START_INDEX + LIMIT
    urls_to_scrape = all_urls[START_INDEX:end_index]

    print(f"\n--- SCRAPER START ---")
    print(f"Gesamt in Datei: {total_links}")
    print(f"Modus: Starte bei {START_INDEX + 1}, verarbeite {len(urls_to_scrape)} Stück.")
    print(f"Parallele Browser: {MAX_WORKERS}\n")
    
    start_time = time.time()
    results = []
    
    # 3. Parallel ausführen
    with ThreadPoolExecutor(max_workers=MAX_WORKERS) as executor:
        futures = executor.map(scrape_single_product, urls_to_scrape)
        
        for result in futures:
            if result:
                results.append(result)

    # 4. Speichern
    # Dateiname enthält jetzt Start+Limit, damit du Dateien nicht überschreibst
    filename = f"uniqlo_products_{START_INDEX}_bis_{START_INDEX + len(results)}.json"
    
    with open(filename, "w", encoding="utf-8") as f:
        json.dump(results, f, indent=2, ensure_ascii=False)

    duration = time.time() - start_time
    print(f"\n🎉 Fertig! {len(results)} Produkte in '{filename}' gespeichert.")
    print(f"Dauer: {duration:.2f} Sekunden")

if __name__ == "__main__":
    run_scraper()