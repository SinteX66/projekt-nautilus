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
