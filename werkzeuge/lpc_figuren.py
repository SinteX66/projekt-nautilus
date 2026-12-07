# Baut aus dem Figuren-Baukasten von „LPC Revised“ (github.com/ElizaWy/LPC,
# CC-BY 3.0 / OGA-BY 3.0) je Ebene ein Bewegungs-Blatt für das Spiel.
# Ein Blatt: 8 Spalten × (9 Bewegungen × 4 Richtungen) Zeilen, je Bild 64 × 64 px.
# Richtungen je Bewegung: oben, links, unten, rechts.
# Aufruf: python3 werkzeuge/lpc_figuren.py <Pfad zum LPC-Ordner>
import os, sys
from PIL import Image

SRC = os.path.join(sys.argv[1], "Characters")
DST = os.path.join(os.path.dirname(__file__), "..", "assets", "lpc", "figur")

# Reihenfolge muss zu scripts/lpc_look.gd passen
ANIMS = [("Idle", 3), ("Walk", 8), ("Run", 8), ("Combat 1h - Idle", 2), ("Combat 1h - Slash", 7),
         ("Combat 1h - Halfslash", 6), ("Jump", 6), ("Sitting", 3), ("Emotes", 3)]
COLS = 8
F = 64


def sheet(folder, F=F):
    # Waffen-Bilder sind größer (128 × 128), damit die Klinge beim Schlag Platz hat
    out = Image.new("RGBA", (COLS * F, len(ANIMS) * 4 * F), (0, 0, 0, 0))
    found = False
    for ai, (name, n) in enumerate(ANIMS):
        p = os.path.join(folder, name + ".png")
        if not os.path.exists(p):
            continue
        im = Image.open(p).convert("RGBA")
        found = True
        n = min(n, im.width // F, COLS)
        for d in range(4):
            for f in range(n):
                cell = im.crop((f * F, d * F, f * F + F, d * F + F))
                out.paste(cell, (f * F, (ai * 4 + d) * F))
    return out if found else None


def save(img, rel):
    if img is None:
        print("fehlt:", rel)
        return
    path = os.path.join(DST, rel + ".png")
    os.makedirs(os.path.dirname(path), exist_ok=True)
    bb = img.getbbox()
    if bb is None:
        print("leer:", rel)
        return
    img.save(path, optimize=True)


GENDER = {"m": ("Body 02 - Masculine, Thin", "Head 02 - Masculine", "Masculine, Thin"),
          "w": ("Body 01 - Feminine, Thin", "Head 01 - Feminine", "Feminine, Thin")}
SKINS = {"hell": "Ivory", "warm": "Peach", "gebraeunt": "Tan", "oliv": "Honey", "dunkel": "Bronze",
         "tief": "Coffee", "ork": "_Alternate Colors/Olivine", "goblin": "_Alternate Colors/Fern"}
HAIR = {"kurz": "Short 02 - Parted", "zerzaust": "Short 04 - Cowlick", "lang": "Medium 01 - Page",
        "zopf": "Medium 03 - Idol", "dutt": "Medium 04 - Bangs & Bun", "bob": "Medium 07 - Bob, Side Part",
        "irokese": "Short 07 - Flat Top"}
HAIR_COLORS = ["Brown", "Raven", "Chestnut", "Red", "Blonde", "Platinum", "Gray", "White", "Blue"]
BEARDS = {"stoppel": "Facial Hair 02 - Chevron Mustache", "kurz": "Facial Hair 06 - Trimmed Beard",
          "voll": "Facial Hair 07 - Medium Beard"}
EYES = ["Blue", "Green", "Brown", "Gray", "Hazel", "Purple"]
SHIRTS = ["Wine", "Forest", "Royal", "Charcoal", "Leather", "Plum", "Ochre", "Gray"]
PANTS = ["Umber", "Charcoal", "Leather"]
SHOES = ["Leather", "Charcoal"]

for g, (body, head, cloth) in GENDER.items():
    for key, col in SKINS.items():
        save(sheet(os.path.join(SRC, "Body", body, col)), "koerper_%s/%s" % (g, key))
        save(sheet(os.path.join(SRC, "Head", head, col)), "kopf_%s/%s" % (g, key))
    for i, c in enumerate(SHIRTS):
        save(sheet(os.path.join(SRC, "Clothing", cloth, "Torso", "Shirt 01 - Longsleeve Shirt", c)), "hemd_%s/%d" % (g, i))
    for i, c in enumerate(PANTS):
        save(sheet(os.path.join(SRC, "Clothing", cloth, "Legs", "Pants 03 - Pants", c)), "hose_%s/%d" % (g, i))
    for i, c in enumerate(SHOES):
        save(sheet(os.path.join(SRC, "Clothing", cloth, "Feet", "Shoes 01 - Shoes", c)), "schuhe_%s/%d" % (g, i))
for i, c in enumerate(EYES):
    save(sheet(os.path.join(SRC, "Head", "Head Overlay - Eyes", c)), "augen/%d" % i)
for k, folder in HAIR.items():
    for i, c in enumerate(HAIR_COLORS):
        save(sheet(os.path.join(SRC, "Hair", folder, c)), "haar_%s/%d" % (k, i))
for k, folder in BEARDS.items():
    for i, c in enumerate(HAIR_COLORS):
        save(sheet(os.path.join(SRC, "Hair", folder, c)), "bart_%s/%d" % (k, i))
save(sheet(os.path.join(SRC, "Head Accessories", "Helm 03 - Norman", "Iron")), "helm/norman")
save(sheet(os.path.join(SRC, "Head Accessories", "Helm 04 - Chainmail Hood", "Iron")), "helm/kettenhaube")
save(sheet(os.path.join(SRC, "Head Accessories", "Helm 05 - Kettle Helm", "Iron")), "helm/kesselhut")
for m in ["Iron", "Steel", "Gold"]:
    save(sheet(os.path.join(SRC, "Props", "Sword 01 - Arming Sword", m), 128), "schwert/%s" % m.lower())
    save(sheet(os.path.join(SRC, "Props", "Sword 01 - Arming Sword", "_Behind", m), 128), "schwert_hinten/%s" % m.lower())
print("fertig")
