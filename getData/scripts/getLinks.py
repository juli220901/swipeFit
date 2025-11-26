import json
import time
from selenium import webdriver
from selenium.webdriver.chrome.service import Service
from selenium.webdriver.chrome.options import Options
from selenium.webdriver.common.by import By
from selenium.webdriver.support.ui import WebDriverWait
from selenium.webdriver.support import expected_conditions as EC
from webdriver_manager.chrome import ChromeDriverManager

def get_uniqlo_data_selenium():
    # --- 1. Browser konfigurieren ---
    chrome_options = Options()
    # "--headless" bedeutet: Browser läuft unsichtbar im Hintergrund. 
    # Wenn du sehen willst, was passiert, entferne die nächste Zeile (auskommentieren).
    chrome_options.add_argument("--headless") 
    chrome_options.add_argument("--disable-blink-features=AutomationControlled")
    chrome_options.add_argument("user-agent=Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36")
    
    print("Starte Browser...")
    driver = webdriver.Chrome(service=Service(ChromeDriverManager().install()), options=chrome_options)
    
    # URLs laden
    try:
        with open("../data/uniqlo_produkte.txt", "r") as f:
            urls = [line.strip() for line in f.readlines() if line.strip()]
    except FileNotFoundError:
        print("Datei '../data/uniqlo_produkte.txt' fehlt.")
        return

    # Teste erst mal 5 URLs, damit es schnell geht
    urls = urls[:5] 
    products = []

    for url in urls:
        print(f"\nLade: {url}")
        try:
            driver.get(url)
            
            # --- 2. Warten, bis der Preis geladen ist (WICHTIG!) ---
            # Wir warten bis zu 10 Sekunden, dass ein Element mit der Klasse 'fr-ec-price-text' erscheint
            try:
                WebDriverWait(driver, 10).until(
                    EC.presence_of_element_located((By.CLASS_NAME, "fr-ec-price-text"))
                )
            except:
                print("  -> Timeout: Preis konnte nicht geladen werden (Evtl. ausverkauft/404).")
                continue

            # --- 3. Daten extrahieren ---
            
            # Titel (H1 Tag)
            try:
                title = driver.find_element(By.TAG_NAME, "h1").text
            except:
                title = "Unbekannt"

            # Preis (Klasse aus deinem HTML Code: fr-ec-price-text)
            try:
                # Sucht alle Preiselemente
                price_elements = driver.find_elements(By.CLASS_NAME, "fr-ec-price-text")
                # Nimm das erste Element, das Text enthält
                price_text = "0.0"
                for p in price_elements:
                    if "€" in p.text:
                        price_text = p.text
                        break
                
                # Bereinigen: "19,90 €" -> 19.90
                price_clean = price_text.replace("€", "").replace(",", ".").strip()
                price = float(price_clean)
            except:
                price = 0.0

            # Bild
            try:
                # Wir suchen das Hauptbild im Meta-Tag (zuverlässiger als IMG tags)
                image_url = driver.find_element(By.XPATH, "//meta[@property='og:image']").get_attribute("content")
            except:
                image_url = ""

            # Verfügbarkeit prüfen
            try:
                # Suche nach dem Button "In den Warenkorb" oder "Ausverkauft" Text
                page_source = driver.page_source
                if "Ausverkauft" in page_source or "Out of Stock" in page_source:
                    status = "Out of Stock"
                else:
                    status = "In Stock"
            except:
                status = "Unknown"

            print(f"  ✅ {title}")
            print(f"     Preis: {price} € | Status: {status}")

            products.append({
                "url": url,
                "title": title,
                "price": price,
                "status": status,
                "image": image_url
            })

        except Exception as e:
            print(f"  ❌ Fehler bei URL: {e}")

    # Browser schließen
    driver.quit()

    # --- 4. Speichern (mit Encoding Fix für ä, ü, ö) ---
    with open("../data/products_selenium.json", "w", encoding="utf-8") as f:
        # ensure_ascii=False sorgt dafür, dass 'für' als 'für' gespeichert wird und nicht als '\u00fc'
        json.dump(products, f, indent=2, ensure_ascii=False)
    
    print(f"\nFertig! {len(products)} Produkte gespeichert in '../data/products_selenium.json'.")

if __name__ == "__main__":
    get_uniqlo_data_selenium()