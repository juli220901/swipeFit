#!/usr/bin/env python3
"""
Erzeugt erfundene Beispieldaten für die App, damit sie ohne echten Produkt-Feed
vorführbar ist:

- 20 Produkte als products.json (gleiches Format wie die Daten-Pipelines)
- je Produkt eine flache Illustration als PNG (Hochformat 3:4)
- 512-dimensionale Embeddings, die Ähnlichkeit nachbilden: Produkte derselben
  Kategorie, Farbe und Stilrichtung liegen nah beieinander. So reagiert der
  Empfehlungsalgorithmus beim Swipen nachvollziehbar.

Alle Produkte, Marken und Bilder sind frei erfunden.

Aufruf (macOS, nutzt qlmanage und sips zum Rendern der Bilder):
    python3 sample-data/generate_sample_data.py
"""

import json
import math
import random
import shutil
import subprocess
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
OUT_DIR = ROOT / "swiffit" / "swiffit" / "SampleData"
DIM = 512
random.seed(42)

COLORS = {
    "schwarz": ("#2B2B2E", "#111113"),
    "weiss": ("#F7F7F5", "#B9B9B4"),
    "blau": ("#2F5DA8", "#1D3D72"),
    "dunkelblau": ("#1F2F55", "#0F1A33"),
    "beige": ("#D9C7A7", "#A8946F"),
    "olivgrün": ("#6B7547", "#454C2B"),
    "rosa": ("#E8A6B8", "#B5717F"),
    "grau": ("#9A9DA3", "#64676C"),
    "rot": ("#C2413B", "#842823"),
}

# Silhouetten auf einer 800×800-Fläche
SHAPES = {
    "tshirt": [
        '<path d="M310 190 L240 215 L150 330 L220 380 L265 325 L265 650 L535 650 L535 325 L580 380 L650 330 L560 215 L490 190 Q400 260 310 190 Z" fill="{f}" stroke="{s}" stroke-width="7" stroke-linejoin="round"/>',
        '<path d="M345 200 Q400 245 455 200" fill="none" stroke="{s}" stroke-width="7"/>',
    ],
    "hemd": [
        '<path d="M310 180 L240 205 L170 420 L240 440 L275 330 L275 660 L525 660 L525 330 L560 440 L630 420 L560 205 L490 180 L400 230 Z" fill="{f}" stroke="{s}" stroke-width="7" stroke-linejoin="round"/>',
        '<path d="M310 180 L355 260 L400 230 L445 260 L490 180" fill="none" stroke="{s}" stroke-width="7" stroke-linejoin="round"/>',
        '<line x1="400" y1="232" x2="400" y2="660" stroke="{s}" stroke-width="5"/>',
        '<circle cx="415" cy="320" r="7" fill="{s}"/><circle cx="415" cy="410" r="7" fill="{s}"/><circle cx="415" cy="500" r="7" fill="{s}"/><circle cx="415" cy="590" r="7" fill="{s}"/>',
    ],
    "pullover": [
        '<path d="M310 180 L230 205 L165 470 L235 485 L270 330 L270 630 L530 630 L530 330 L565 485 L635 470 L570 205 L490 180 Q400 235 310 180 Z" fill="{f}" stroke="{s}" stroke-width="7" stroke-linejoin="round"/>',
        '<path d="M270 600 L530 600 M172 445 L240 460 M628 445 L560 460" stroke="{s}" stroke-width="6"/>',
        '<path d="M335 190 Q400 240 465 190" fill="none" stroke="{s}" stroke-width="7"/>',
    ],
    "jacke": [
        '<path d="M300 170 L225 200 L160 500 L235 515 L265 340 L265 670 L535 670 L535 340 L565 515 L640 500 L575 200 L500 170 L400 250 Z" fill="{f}" stroke="{s}" stroke-width="7" stroke-linejoin="round"/>',
        '<path d="M300 170 L340 280 L400 250 L460 280 L500 170" fill="none" stroke="{s}" stroke-width="7" stroke-linejoin="round"/>',
        '<line x1="400" y1="250" x2="400" y2="670" stroke="{s}" stroke-width="6"/>',
        '<rect x="295" y="480" width="70" height="10" rx="5" fill="{s}"/><rect x="435" y="480" width="70" height="10" rx="5" fill="{s}"/>',
    ],
    "hose": [
        '<path d="M290 140 L510 140 L545 680 L430 680 L400 330 L370 680 L255 680 Z" fill="{f}" stroke="{s}" stroke-width="7" stroke-linejoin="round"/>',
        '<line x1="290" y1="185" x2="510" y2="185" stroke="{s}" stroke-width="6"/>',
    ],
    "shorts": [
        '<path d="M280 230 L520 230 L560 540 L425 560 L400 400 L375 560 L240 540 Z" fill="{f}" stroke="{s}" stroke-width="7" stroke-linejoin="round"/>',
        '<line x1="280" y1="275" x2="520" y2="275" stroke="{s}" stroke-width="6"/>',
    ],
    "kleid": [
        '<path d="M340 150 L330 240 Q300 300 330 360 L200 680 L600 680 L470 360 Q500 300 470 240 L460 150 Q400 200 340 150 Z" fill="{f}" stroke="{s}" stroke-width="7" stroke-linejoin="round"/>',
        '<path d="M330 360 Q400 385 470 360" fill="none" stroke="{s}" stroke-width="6"/>',
    ],
    "rock": [
        '<path d="M300 220 L500 220 L600 610 L200 610 Z" fill="{f}" stroke="{s}" stroke-width="7" stroke-linejoin="round"/>',
        '<line x1="300" y1="262" x2="500" y2="262" stroke="{s}" stroke-width="6"/>',
        '<path d="M330 262 L290 610 M400 262 L400 610 M470 262 L510 610" stroke="{s}" stroke-width="3" opacity="0.5"/>',
    ],
    "cap": [
        '<path d="M230 470 Q230 250 400 250 Q570 250 570 470 Z" fill="{f}" stroke="{s}" stroke-width="7" stroke-linejoin="round"/>',
        '<path d="M230 470 L650 470 Q660 520 560 520 L230 520 Z" fill="{f}" stroke="{s}" stroke-width="7" stroke-linejoin="round"/>',
        '<circle cx="400" cy="250" r="14" fill="{s}"/>',
    ],
    "tasche": [
        '<path d="M320 320 Q320 170 400 170 Q480 170 480 320" fill="none" stroke="{s}" stroke-width="14"/>',
        '<path d="M230 300 L570 300 L600 650 L200 650 Z" fill="{f}" stroke="{s}" stroke-width="7" stroke-linejoin="round"/>',
    ],
}

# (Titel, Marke, Kategorie, Unterkategorie, Form, Farbe, Preis, Geschlecht, Materialien, Stile, Anlässe, Saison, Beschreibung)
PRODUCTS = [
    ("Basic T-Shirt", "Nordlicht", "T-Shirt/Top", "T-Shirt", "tshirt", "weiss", 14.90, "Unisex", ["Baumwolle"], ["Casual", "Minimalistisch"], ["Alltag"], ["Sommer"], "Klassisches T-Shirt mit Rundhalsausschnitt aus weicher Baumwolle."),
    ("Oversized Tee", "Nordlicht", "T-Shirt/Top", "T-Shirt", "tshirt", "schwarz", 19.90, "Unisex", ["Baumwolle"], ["Streetwear", "Casual"], ["Alltag"], ["Sommer"], "Lässiges Oversized-Shirt mit überschnittenen Schultern."),
    ("Rippshirt", "Sommerfeld", "T-Shirt/Top", "Top", "tshirt", "rosa", 17.90, "Damen", ["Baumwolle", "Elasthan"], ["Casual"], ["Alltag"], ["Sommer"], "Figurbetontes Rippshirt mit kurzen Ärmeln."),
    ("Leinenhemd", "Küstenwerk", "Hemd/Bluse", "Hemd", "hemd", "beige", 39.90, "Herren", ["Leinen"], ["Casual", "Elegant"], ["Urlaub", "Alltag"], ["Sommer"], "Luftiges Hemd aus Leinen mit Kentkragen."),
    ("Oxford-Hemd", "Küstenwerk", "Hemd/Bluse", "Hemd", "hemd", "blau", 44.90, "Herren", ["Baumwolle"], ["Business", "Elegant"], ["Büro"], ["Ganzjährig"], "Zeitloses Oxford-Hemd für Büro und Freizeit."),
    ("Satinbluse", "Atelier Mira", "Hemd/Bluse", "Bluse", "hemd", "weiss", 49.90, "Damen", ["Viskose"], ["Elegant", "Business"], ["Büro", "Abend"], ["Ganzjährig"], "Fließende Bluse mit leichtem Glanz."),
    ("Strickpullover", "Wollhaus", "Pullover/Sweatshirt", "Pullover", "pullover", "grau", 59.90, "Unisex", ["Wolle"], ["Casual", "Minimalistisch"], ["Alltag"], ["Winter"], "Warmer Pullover aus Merinowolle mit Rippbündchen."),
    ("Hoodie College", "Nordlicht", "Pullover/Sweatshirt", "Sweatshirt", "pullover", "dunkelblau", 49.90, "Unisex", ["Baumwolle", "Polyester"], ["Streetwear", "Sportlich"], ["Alltag", "Sport"], ["Herbst"], "Kuscheliger Sweatpullover mit angerauter Innenseite."),
    ("Kaschmir-Pullover", "Wollhaus", "Pullover/Sweatshirt", "Pullover", "pullover", "beige", 129.00, "Damen", ["Kaschmir"], ["Elegant", "Minimalistisch"], ["Abend", "Büro"], ["Winter"], "Feiner Pullover aus reinem Kaschmir."),
    ("Steppjacke", "Bergkamm", "Jacke/Mantel", "Jacke", "jacke", "olivgrün", 89.90, "Herren", ["Nylon", "Daunen"], ["Outdoor", "Casual"], ["Alltag"], ["Winter"], "Leichte Steppjacke mit Daunenfüllung."),
    ("Trenchcoat", "Atelier Mira", "Jacke/Mantel", "Mantel", "jacke", "beige", 149.00, "Damen", ["Baumwolle", "Polyester"], ["Elegant", "Business"], ["Büro"], ["Frühling"], "Klassischer Trenchcoat mit Bindegürtel."),
    ("Jeansjacke", "Denimwerk", "Jacke/Mantel", "Jacke", "jacke", "blau", 69.90, "Unisex", ["Baumwolle"], ["Casual", "Streetwear"], ["Alltag"], ["Frühling"], "Robuste Jeansjacke im Used-Look."),
    ("Chino Slim", "Küstenwerk", "Hose", "Chino", "hose", "beige", 49.90, "Herren", ["Baumwolle", "Elasthan"], ["Business", "Casual"], ["Büro", "Alltag"], ["Ganzjährig"], "Schmale Chino mit etwas Stretch."),
    ("Straight Jeans", "Denimwerk", "Hose", "Jeans", "hose", "dunkelblau", 59.90, "Unisex", ["Baumwolle"], ["Casual"], ["Alltag"], ["Ganzjährig"], "Gerade geschnittene Jeans in dunkler Waschung."),
    ("Jogginghose", "Nordlicht", "Hose", "Jogger", "hose", "grau", 34.90, "Unisex", ["Baumwolle", "Polyester"], ["Sportlich", "Streetwear"], ["Sport", "Alltag"], ["Ganzjährig"], "Bequeme Jogginghose mit Tunnelzug."),
    ("Leinenshorts", "Küstenwerk", "Shorts", "Shorts", "shorts", "olivgrün", 29.90, "Herren", ["Leinen"], ["Casual"], ["Urlaub"], ["Sommer"], "Leichte Shorts für warme Tage."),
    ("Sommerkleid", "Sommerfeld", "Kleid/Jumpsuit", "Kleid", "kleid", "rot", 54.90, "Damen", ["Viskose"], ["Romantisch", "Casual"], ["Urlaub", "Alltag"], ["Sommer"], "Schwingendes Midikleid mit schmalen Trägern."),
    ("Etuikleid", "Atelier Mira", "Kleid/Jumpsuit", "Kleid", "kleid", "schwarz", 79.90, "Damen", ["Polyester", "Elasthan"], ["Elegant", "Business"], ["Abend", "Büro"], ["Ganzjährig"], "Taillierte Silhouette, knielang."),
    ("Plisseerock", "Sommerfeld", "Rock", "Rock", "rock", "rosa", 44.90, "Damen", ["Polyester"], ["Romantisch", "Elegant"], ["Alltag", "Abend"], ["Frühling"], "Fließender Midirock mit feinen Falten."),
    ("Canvas Cap", "Bergkamm", "Accessoires", "Cap", "cap", "schwarz", 19.90, "Unisex", ["Baumwolle"], ["Streetwear", "Sportlich"], ["Alltag", "Sport"], ["Sommer"], "Sechs-Panel-Cap mit verstellbarem Riemen."),
]


def unit(v):
    n = math.sqrt(sum(x * x for x in v)) or 1.0
    return [x / n for x in v]


def rand_vec():
    return unit([random.gauss(0, 1) for _ in range(DIM)])


def build_embeddings():
    """Summe gewichteter Richtungsvektoren je Merkmal plus etwas Rauschen."""
    cache = {}

    def direction(key):
        if key not in cache:
            cache[key] = rand_vec()
        return cache[key]

    embeddings = []
    for p in PRODUCTS:
        _, brand, cat, _, _, color, _, gender, mats, styles, occasions, seasons, _ = p
        parts = [(direction(f"cat:{cat}"), 1.0), (direction(f"color:{color}"), 0.6),
                 (direction(f"gender:{gender}"), 0.3), (direction(f"brand:{brand}"), 0.3),
                 (rand_vec(), 0.25)]
        parts += [(direction(f"style:{s}"), 0.7 / len(styles)) for s in styles]
        parts += [(direction(f"mat:{m}"), 0.3 / len(mats)) for m in mats]
        parts += [(direction(f"occ:{o}"), 0.3 / len(occasions)) for o in occasions]
        parts += [(direction(f"season:{s}"), 0.2) for s in seasons]
        v = [0.0] * DIM
        for vec, w in parts:
            for i in range(DIM):
                v[i] += w * vec[i]
        embeddings.append([round(x, 5) for x in unit(v)])
    return embeddings


def render_png(shape, color, out_png, tmp):
    fill, stroke = COLORS[color]
    body = "".join(part.format(f=fill, s=stroke) for part in SHAPES[shape])
    svg = (f'<svg xmlns="http://www.w3.org/2000/svg" width="800" height="800" viewBox="0 0 800 800">'
           f'<rect width="800" height="800" fill="#EEF1F4"/>{body}</svg>')
    svg_path = Path(tmp) / f"{out_png.stem}.svg"
    svg_path.write_text(svg)
    subprocess.run(["qlmanage", "-t", "-s", "800", "-o", tmp, str(svg_path)],
                   check=True, capture_output=True, timeout=60)
    shutil.move(Path(tmp) / f"{svg_path.name}.png", out_png)
    # Hochformat 3:4 wie echte Produktfotos: oben und unten Hintergrund ergänzen
    subprocess.run(["sips", "-p", "1067", "800", "--padColor", "EEF1F4", str(out_png)],
                   check=True, capture_output=True, timeout=60)


def main():
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    embeddings = build_embeddings()
    products = []
    with tempfile.TemporaryDirectory() as tmp:
        for i, (p, emb) in enumerate(zip(PRODUCTS, embeddings), start=1):
            title, brand, cat, sub, shape, color, price, gender, mats, styles, occ, seasons, desc = p
            pid = f"sample-{i:02d}"
            image = f"{pid}.png"
            render_png(shape, color, OUT_DIR / image, tmp)
            products.append({
                "id": pid,
                "title": title,
                "brand": brand,
                "price": price,
                "description": desc,
                "gender": gender,
                "categories": {"main": cat, "sub": sub},
                "attributes": {"color": color, "fit": [], "style": styles,
                               "occasion": occ, "season": seasons},
                "materials": {"list": mats, "is_breathable": "Leinen" in mats,
                              "is_sustainable": False},
                "image_link": image,
                "link": "",
                "embedding": emb,
            })
    out_json = ROOT / "swiffit" / "swiffit" / "products.json"
    out_json.write_text(json.dumps(products, ensure_ascii=False, indent=1))
    print(f"{len(products)} Produkte → {out_json.relative_to(ROOT)}, Bilder → {OUT_DIR.relative_to(ROOT)}")


if __name__ == "__main__":
    main()
