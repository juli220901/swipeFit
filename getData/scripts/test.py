import json
import numpy as np
from typing import List, Dict
import os

# --- 1. DATENBANK LADEN ---

def load_db_from_json(filepath: str = "products.json") -> List[Dict]:
    """
    Lädt die Produktdatenbank aus einer externen JSON-Datei.
    """
    if not os.path.exists(filepath):
        print(f"⚠️ Datei '{filepath}' nicht gefunden.")
        return []
        
    try:
        with open(filepath, 'r', encoding='utf-8') as f:
            items = json.load(f)
            print(f"✅ Datenbank geladen: {len(items)} Artikel aus '{filepath}'")
            return items
    except json.JSONDecodeError:
        print(f"❌ Fehler: '{filepath}' ist kein gültiges JSON.")
        return []
    except Exception as e:
        print(f"❌ Ein Fehler ist aufgetreten: {e}")
        return []

class HybridRecommender:
    def __init__(self, items):
        self.items = items
        # User Profil
        self.user_vector = None
        self.user_preferences = {
            "likes_sustainable": True, # User mag Nachhaltigkeit
            "current_season": "Sommer" # Es ist aktuell Sommer
        }

    def calculate_cosine_similarity(self, vec_a, vec_b):
        a = np.array(vec_a)
        b = np.array(vec_b)
        if np.linalg.norm(a) == 0 or np.linalg.norm(b) == 0: return 0.0
        return np.dot(a, b) / (np.linalg.norm(a) * np.linalg.norm(b))

    def get_season_score(self, item_seasons: List[str]) -> float:
        """
        Prüft, ob das Item zur aktuellen Jahreszeit passt.
        """
        current = self.user_preferences["current_season"]
        if not item_seasons: return 0.8 # Keine Angabe = Neutral
        
        if current in item_seasons:
            return 1.0 # Volle Punktzahl
        return 0.5 # Strafe (Winterjacke im Sommer anzeigen ist schlecht)

    def get_material_score(self, materials: Dict) -> float:
        """
        Gibt Bonus, wenn User nachhaltige Mode mag und Item nachhaltig ist.
        """
        if self.user_preferences["likes_sustainable"]:
            if materials.get("is_sustainable", False):
                return 1.2 # 20% Boost!
        return 1.0

    def calculate_hybrid_score(self, item):
        # 1. Visuelle Ähnlichkeit (Basis)
        # Wenn User noch keinen Vektor hat (Cold Start), nehmen wir Zufall oder Beliebtheit
        if self.user_vector is None:
            visual_score = 0.5 
        else:
            visual_score = self.calculate_cosine_similarity(self.user_vector, item["embedding"])
        
        # 2. Logik-Scores (Business Rules)
        season_factor = self.get_season_score(item["attributes"].get("season", []))
        material_factor = self.get_material_score(item["materials"])
        
        # 3. Formel: Vektor * Saison * Material
        final_score = visual_score * season_factor * material_factor
        
        return {
            "final": final_score,
            "visual": visual_score,
            "season": season_factor,
            "material": material_factor
        }

    def swipe_right(self, item_id):
        # User liked ein Item -> Vektor updaten
        item = next((i for i in self.items if i["id"] == item_id), None)
        if item:
            print(f"👍 User liked: {item['title']} (ID: {item_id})")
            item_vec = np.array(item["embedding"])
            if self.user_vector is None:
                self.user_vector = item_vec
            else:
                # User Profil nähert sich dem Item an (80% alt, 20% neu)
                self.user_vector = (self.user_vector * 0.8) + (item_vec * 0.2)
        else:
            print(f"⚠️ Item ID '{item_id}' nicht gefunden! User Profil wurde NICHT aktualisiert.")

    def recommend(self):
        print("\n--- HYBRID EMPFEHLUNGEN (Sommer & Eco-Fan) ---")
        ranked_items = []
        
        for item in self.items:
            scores = self.calculate_hybrid_score(item)
            ranked_items.append({
                "title": item["title"],
                "category": item["categories"]["sub"],
                "scores": scores
            })
        
        # Sortieren nach Final Score
        ranked_items.sort(key=lambda x: x["scores"]["final"], reverse=True)
        
        print(f"{'TITEL':<40} | {'KAT':<15} | {'FINAL':<6} | {'VISUAL':<6} | {'SAISON':<6} | {'MAT'}")
        print("-" * 100)
        for r in ranked_items[:20]: # Zeige nur Top 20
            s = r["scores"]
            print(f"{r['title'][:40]:<40} | {r['category'][:15]:<15} | {s['final']:.3f}  | {s['visual']:.3f}  | {s['season']:.1f}    | {s['material']:.1f}")

# --- HELPER: Dummy JSON (Falls keine Datei da ist) ---
def create_dummy_json_file(filename="products.json"):
    # ... (Code wie zuvor, gekürzt für Übersicht) ...
    pass 

# --- AUSFÜHRUNG ---
if __name__ == "__main__":
    # 1. Daten laden
    db = load_db_from_json("/Users/julius/Documents/Projekte/swipeFit/getData/data/products_with_embeddings.json")
    
    if db:
        # 2. Engine starten
        engine = HybridRecommender(db)
        
        # 3. DYNAMISCHES SWIPEN (Der Fix!)
        # Wir nehmen einfach das allererste Item aus der geladenen Liste
        # Egal ob es "item_1" oder "item_471028" heißt.
        first_item_id = db[0]["id"]
        
        engine.swipe_right(first_item_id)
        
        # 4. Empfehlung abrufen
        engine.recommend()
    else:
        print("Keine Daten geladen. Bitte products.json prüfen.")