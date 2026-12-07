# Holt die benötigten Bilder aus dem freien Grafik-Paket „LPC Revised“
# (https://github.com/ElizaWy/LPC, Lizenz CC-BY 3.0 / OGA-BY 3.0, Namensnennung nötig)
# und legt sie zugeschnitten in assets/lpc/ ab.
# Aufruf: python3 werkzeuge/lpc_import.py <Pfad zum LPC-Ordner>
import os, shutil, sys
from PIL import Image

SRC = sys.argv[1]
DST = os.path.join(os.path.dirname(__file__), "..", "assets", "lpc")
os.makedirs(os.path.join(DST, "boden"), exist_ok=True)
os.makedirs(os.path.join(DST, "obj"), exist_ok=True)

for s in ["spring", "summer", "autumn", "winter", "winter_ice"]:
    shutil.copy(os.path.join(SRC, "Terrain", "terrain_%s.png" % s), os.path.join(DST, "boden", "terrain_%s.png" % s))
shutil.copy(os.path.join(SRC, "Terrain", "cliff_summer.png"), os.path.join(DST, "boden", "cliff_summer.png"))
shutil.copy(os.path.join(SRC, "Terrain", "cliff_winter.png"), os.path.join(DST, "boden", "cliff_winter.png"))


def crop(sheet, name, x, y, w, h):
    im = Image.open(os.path.join(SRC, sheet)).convert("RGBA").crop((x, y, x + w, y + h))
    bb = im.getbbox()
    if bb:
        im = im.crop(bb)
    im.save(os.path.join(DST, "obj", name + ".png"))


# Bäume (gleiche Lage in allen Jahreszeiten-Blättern)
TREES = {"baum1": (129, 16, 94, 93), "baum2": (225, 16, 94, 100), "baum3": (321, 16, 94, 125),
         "baum4": (417, 112, 94, 125), "baum5": (129, 144, 94, 93), "baum6": (225, 144, 94, 100),
         "baum7": (129, 272, 94, 93), "baum8": (225, 272, 94, 100), "baum9": (321, 272, 94, 125),
         "tanne1": (420, 357, 85, 136), "tanne2": (132, 389, 85, 104), "tanne3": (228, 389, 85, 111),
         "tanne4": (324, 421, 85, 91), "kahl": (3, 274, 90, 123), "stumpf": (26, 437, 43, 31),
         "schatten": (16, 25, 64, 31), "schatten_k": (19, 153, 59, 30)}
for season, pre in [("summer", ""), ("autumn", "herbst_"), ("winter", "winter_")]:
    for n, r in TREES.items():
        if pre and n.startswith("schatten"):
            continue
        crop("Terrain/trees_%s.png" % season, pre + n, *r)

P = "Terrain/plants_summer.png"
for i, (x, y) in enumerate([(0, 0), (32, 0), (0, 32), (32, 32)]):
    crop(P, "busch%d" % i, x, y, 32, 32)
crop(P, "klee", 64, 0, 32, 32)
for i, x in enumerate([96, 128, 160]):
    crop(P, "blattpflanze%d" % i, x, 0, 32, 32)
crop(P, "beerenbusch", 192, 0, 32, 32)
crop(P, "beerenbusch2", 224, 0, 32, 32)
for i, x in enumerate([2, 32, 67]):
    crop(P, "zypresse%d" % i, x, 64, 31 if i < 2 else 28, 64)
crop(P, "farn", 99, 77, 55, 51)
crop(P, "farn_gross", 160, 76, 87, 52)
for i, x in enumerate([259, 291, 324]):
    crop(P, "schilf%d" % i, x, 63, 28, 44)
for i, x in enumerate([355, 386, 418]):
    crop(P, "hohesgras%d" % i, x, 0, 28, 53)
for i, x in enumerate([263, 295, 327]):
    crop(P, "gras%d" % i, x, 23, 22, 28)
crop(P, "seerose0", 386, 74, 26, 16)
crop(P, "seerose1", 419, 74, 25, 17)
for season, pre in [("autumn", "herbst_"), ("winter", "winter_")]:
    for i, (x, y) in enumerate([(0, 0), (32, 0)]):
        crop("Terrain/plants_%s.png" % season, pre + "busch%d" % i, x, y, 32, 32)
    for i, x in enumerate([263, 295]):
        crop("Terrain/plants_%s.png" % season, pre + "gras%d" % i, x, 23, 22, 28)

R = "Terrain/Rocks, Grasslands.png"
for pre, oy in [("fels_", 0), ("sandfels_", 128), ("grfels_", 256)]:
    crop(R, pre + "gross", 0, oy, 64, 91 if oy < 256 else 91)
    crop(R, pre + "hoch", 64, oy, 64, 64)
    crop(R, pre + "breit", 128, oy, 64, 64)
    crop(R, pre + "flach", 64, oy + 64, 64, 32)
    crop(R, pre + "klein", 128, oy + 64, 32, 32)
    crop(R, pre + "kiesel", 160, oy + 64, 32, 32)

O = "Objects"
crop(O + "/Furniture/Chest.png", "truhe", 64, 0, 32, 32)
crop(O + "/Furniture/Chest.png", "truhe_offen", 64, 64, 32, 32)
crop(O + "/Furniture/Barrel.png", "fass", 0, 0, 32, 64)
crop(O + "/Furniture/Crate.png", "kiste", 0, 0, 32, 32)
for i in range(4):
    crop(O + "/Small Items/Fire, Camp.png", "feuer%d" % i, i * 32, 32, 32, 32)
crop(O + "/Small Items/Fire, Camp.png", "feuerholz", 0, 0, 32, 32)
crop(O + "/Furniture/Lighting, Outdoors.png", "laterne", 0, 0, 32, 96)
crop(O + "/Small Items/Skeletons A.png", "knochen", 0, 32, 32, 32)
crop(O + "/Small Items/Skeletons A.png", "schaedel", 0, 0, 32, 32)
crop(O + "/Furniture/Stone Slab.png", "steinplatte", 0, 0, 64, 64)
crop(O + "/Furniture/Wolf Stone.png", "wolfstein", 0, 0, 64, 64)
crop(O + "/Small Items/Hay & Straw.png", "heu", 0, 0, 64, 64)
crop("Structure/Structures/Paneled House A.png", "haus_a", 0, 0, 160, 160)
crop("Structure/Structures/Brick House B.png", "haus_b", 0, 0, 192, 192)
crop("Structure/Structures/Brick House A.png", "haus_c", 0, 0, 256, 224)
crop("Structure/Fences/Plain Fence A.png", "zaun", 0, 96, 96, 32)
crop("Structure/Fences/Plain Fence A.png", "zaunpfahl", 96, 96, 32, 32)
shutil.copy(os.path.join(SRC, "Credits.txt"), os.path.join(DST, "Credits_LPC_gesamt.txt"))
print("fertig")
