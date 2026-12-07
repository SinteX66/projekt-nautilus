# Erzeugt Pflanzen für die neuen Landschaften: Kaktus, Schnee-Tanne, Schilf, Dschungelbaum.
# Aufruf im Projektordner: python3 werkzeuge/gen_welt.py
from PIL import Image
import random

random.seed(7)
OUT = "assets/"


def px(im, x, y, c):
    if 0 <= x < im.width and 0 <= y < im.height:
        im.putpixel((x, y), c)


def cactus():
    im = Image.new("RGBA", (26, 42), (0, 0, 0, 0))
    g, d, l = (62, 128, 70, 255), (36, 84, 46, 255), (110, 170, 96, 255)
    def col(x0, y0, w, h):
        for y in range(y0, y0 + h):
            for x in range(x0, x0 + w):
                c = d if x == x0 or x == x0 + w - 1 else (l if x == x0 + 1 else g)
                px(im, x, y, c)
        for x in range(x0 + 1, x0 + w - 1):
            px(im, x, y0 - 1, d)
    col(10, 6, 7, 36)          # Stamm
    col(3, 14, 5, 10)          # linker Arm
    for x in range(5, 11):
        px(im, x, 23, g); px(im, x, 24, d)
    col(19, 10, 5, 12)
    for x in range(16, 21):
        px(im, x, 21, g); px(im, x, 22, d)
    for i in range(14):        # Stacheln
        px(im, random.randint(10, 16), random.randint(7, 40), (230, 225, 190, 255))
    px(im, 13, 4, (230, 90, 120, 255)); px(im, 12, 4, (240, 140, 160, 255))   # Blüte
    im.save(OUT + "cactus.png")


def snowpine():
    for k in range(3):
        src = Image.open(OUT + "pine%d.png" % k).convert("RGBA")
        im = src.copy()
        w, h = im.size
        for x in range(w):
            top = None
            for y in range(h):
                a = src.getpixel((x, y))[3]
                if a > 0 and top is None:
                    top = y
                # Schnee auf oberen Kanten der Äste
                if a > 0 and y > 0 and src.getpixel((x, y - 1))[3] == 0 and y < h * 0.85:
                    for dy in range(2):
                        r, g, b, aa = src.getpixel((x, y + dy)) if y + dy < h else (0, 0, 0, 0)
                        if aa > 0:
                            px(im, x, y + dy, (235, 242, 250, 255) if dy == 0 else (200, 214, 230, 255))
        # Nadeln bläulich-dunkel
        for y in range(h):
            for x in range(w):
                r, g, b, a = im.getpixel((x, y))
                if a > 0 and not (r > 190 and g > 200):
                    im.putpixel((x, y), (int(r * 0.7), int(g * 0.85), int(b * 1.0 + 20) if b < 230 else b, a))
        im.save(OUT + "snowpine%d.png" % k)


def reed():
    im = Image.new("RGBA", (16, 22), (0, 0, 0, 0))
    for i in range(6):
        x = 2 + i * 2 + random.randint(0, 1)
        hgt = random.randint(12, 20)
        for y in range(22 - hgt, 22):
            px(im, x, y, (96, 120, 64, 255) if y > 22 - hgt + 3 else (120, 140, 70, 255))
        if i % 2 == 0:
            for y in range(22 - hgt, 22 - hgt + 4):
                px(im, x, y, (110, 72, 40, 255)); px(im, x + 1, y, (90, 58, 32, 255))
    im.save(OUT + "reed.png")


def jungletree():
    # Dschungel-Riese: hoher heller Stamm, breite flache Kronen in Etagen
    im = Image.new("RGBA", (64, 84), (0, 0, 0, 0))
    for y in range(30, 84):
        for x in range(28, 36):
            c = (120, 96, 70, 255) if x < 30 else ((150, 124, 92, 255) if x < 33 else (98, 76, 56, 255))
            px(im, x, y, c)
    for y in range(74, 84):   # Brettwurzeln
        k = y - 74
        for x in range(28 - k, 28):
            px(im, x, y, (98, 76, 56, 255))
        for x in range(36, 36 + k):
            px(im, x, y, (88, 68, 50, 255))
    def blob(cx, cy, rx, ry):
        for y in range(cy - ry, cy + ry + 1):
            for x in range(cx - rx, cx + rx + 1):
                dx, dy = (x - cx) / rx, (y - cy) / ry
                dd = dx * dx + dy * dy
                if dd <= 1.0 + random.uniform(-0.12, 0.05):
                    shade = 0.75 + 0.35 * (-dy * 0.6 - dx * 0.3)
                    g = (int(40 * shade), int(120 * shade), int(48 * shade), 255)
                    if random.random() < 0.08:
                        g = (70, 160, 70, 255)
                    px(im, x, y, g)
    blob(32, 40, 30, 9)
    blob(32, 26, 24, 9)
    blob(32, 13, 16, 9)
    for _ in range(18):   # Lianen
        x = random.randint(8, 56)
        for y in range(44, 44 + random.randint(4, 16)):
            px(im, x, y, (50, 110, 50, 255))
    im.save(OUT + "jungletree.png")


cactus()
snowpine()
reed()
jungletree()
print("fertig")


# ---------- Orte: Truhe, Zelt, Schrein ----------
def rect(im, x0, y0, x1, y1, c):
    for y in range(y0, y1):
        for x in range(x0, x1):
            px(im, x, y, c)


def chest(open_=False):
    im = Image.new("RGBA", (24, 20), (0, 0, 0, 0))
    wood, dark, gold = (130, 82, 42, 255), (72, 44, 24, 255), (230, 190, 70, 255)
    rect(im, 2, 9, 22, 19, wood)
    for x in range(2, 22):
        px(im, x, 18, dark); px(im, x, 9, dark)
    for y in range(9, 19):
        px(im, 2, y, dark); px(im, 21, y, dark); px(im, 7, y, gold); px(im, 16, y, gold)
    if open_:
        rect(im, 3, 4, 21, 9, (40, 26, 16, 255))
        rect(im, 4, 6, 20, 9, (250, 210, 80, 255))   # Gold innen
        for x in range(5, 19, 3):
            px(im, x, 6, (255, 245, 170, 255))
        rect(im, 2, 0, 22, 4, wood)
        for x in range(2, 22):
            px(im, x, 0, dark)
    else:
        rect(im, 2, 3, 22, 9, (150, 96, 50, 255))
        for x in range(3, 21):
            px(im, x, 2, dark)
        for y in range(3, 9):
            px(im, 7, y, gold); px(im, 16, y, gold)
        rect(im, 10, 8, 14, 12, gold)
        px(im, 11, 10, dark); px(im, 12, 10, dark)
    im.save(OUT + ("chest_open.png" if open_ else "chest.png"))


def tent():
    im = Image.new("RGBA", (48, 34), (0, 0, 0, 0))
    for y in range(4, 34):
        k = (y - 4) / 30.0
        half = int(4 + k * 20)
        for x in range(24 - half, 24 + half):
            side = x < 24
            c = (122, 92, 64, 255) if side else (98, 72, 50, 255)
            if (x + y) % 9 == 0:
                c = (88, 64, 44, 255)
            px(im, x, y, c)
    for y in range(16, 34):   # Eingang
        k = (y - 16) / 18.0
        half = int(1 + k * 6)
        for x in range(24 - half, 24 + half):
            px(im, x, y, (30, 20, 14, 255))
    for y in range(0, 6):
        px(im, 24, y, (70, 50, 30, 255))
    rect(im, 25, 0, 31, 4, (150, 40, 30, 255))   # Fahne
    im.save(OUT + "tent.png")


def shrine():
    im = Image.new("RGBA", (30, 44), (0, 0, 0, 0))
    g = Image.new("RGBA", (30, 44), (0, 0, 0, 0))
    stone, dark, light = (150, 146, 140, 255), (90, 86, 82, 255), (190, 186, 178, 255)
    rect(im, 3, 36, 27, 44, dark)
    rect(im, 5, 34, 25, 38, stone)
    rect(im, 10, 8, 20, 34, stone)
    for y in range(8, 34):
        px(im, 10, y, light); px(im, 19, y, dark)
    rect(im, 8, 4, 22, 9, stone)
    for x in range(8, 22):
        px(im, x, 4, light)
    # leuchtende Rune (eigene Leucht-Ebene)
    for y in range(13, 29):
        px(g, 15, y, (255, 220, 120, 255))
    for d in range(4):
        px(g, 15 - d, 18 + d, (255, 220, 120, 255)); px(g, 15 + d, 18 + d, (255, 220, 120, 255))
    for (x, y) in [(13, 12), (17, 12), (15, 10)]:
        px(g, x, y, (255, 240, 180, 255))
    for y in range(44):
        for x in range(30):
            if g.getpixel((x, y))[3] > 0:
                im.putpixel((x, y), (255, 214, 120, 255))
    im.save(OUT + "shrine.png")
    g.save(OUT + "shrine_glow.png")


chest(False)
chest(True)
tent()
shrine()
print("Orte fertig")
