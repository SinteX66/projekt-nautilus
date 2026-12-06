# Erzeugt die Bausteine für den Charakter-Editor (Ordner assets/hero/).
# Jede Datei ist ein Streifen mit 4 Laufbildern à 26 x 36 Pixel.
# Graue Ebenen (Haut, Haare, Bart, Augen, Umhang) werden im Spiel eingefärbt:
# Grauwert 180 = Grundfarbe, heller = Lichtkante, dunkler = Schatten.
# Aufruf:  python3 werkzeuge/gen_hero.py assets
import os, sys
from PIL import Image, ImageDraw

OUT = os.path.join(sys.argv[1] if len(sys.argv) > 1 else 'assets', 'hero')
T = (0, 0, 0, 0)
W, H, FR = 26, 36, 4


def g(v, a=255):
    return (v, v, v, a)


def rgb(h):
    h = h.lstrip('#')
    return (int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16), 255)


def shade(c, f):
    return tuple(max(0, min(255, int(v * f))) for v in c[:3]) + (c[3],)


def autoshade(img, light=1.2, dark=0.74):
    w, h = img.size
    px = img.load()
    src = img.copy().load()
    for y in range(h):
        for x in range(w):
            c = src[x, y]
            if c[3] == 0:
                continue
            up = src[x, y - 1] if y > 0 else T
            lf = src[x - 1, y] if x > 0 else T
            dn = src[x, y + 1] if y < h - 1 else T
            rt = src[x + 1, y] if x < w - 1 else T
            if up[3] == 0 or lf[3] == 0:
                px[x, y] = shade(c, light)
            elif dn[3] == 0 or rt[3] == 0:
                px[x, y] = shade(c, dark)
    return img


def frame_params(frame):
    lo = [(0, 0), (-1, 1), (0, 0), (1, -1)][frame]
    bob = 1 if frame in (1, 3) else 0
    return lo, bob


# Körperbau je Rasse und Geschlecht
BUILDS = {
    # dy = Kopf tiefer (Zwerg kleiner, Elf größer), x0/x1 = Rumpfbreite, tl = Rumpflänge
    ('mensch', 'm'): dict(dy=0, x0=8, x1=17, tl=14, hip=0),
    ('mensch', 'w'): dict(dy=1, x0=9, x1=16, tl=13, hip=1),
    ('elf', 'm'): dict(dy=-1, x0=9, x1=16, tl=15, hip=0),
    ('elf', 'w'): dict(dy=0, x0=9, x1=16, tl=14, hip=1),
    ('zwerg', 'm'): dict(dy=4, x0=7, x1=18, tl=12, hip=0),
    ('zwerg', 'w'): dict(dy=4, x0=7, x1=18, tl=12, hip=1),
}


def body(frame, race, gender):
    b = BUILDS[(race, gender)]
    lo, bob = frame_params(frame)
    o = 2 + bob + b['dy']
    x0, x1, tl = b['x0'], b['x1'], b['tl']
    skin = Image.new('RGBA', (W, H), T)
    outfit = Image.new('RGBA', (W, H), T)
    cape = Image.new('RGBA', (W, H), T)
    ds, do, dc = ImageDraw.Draw(skin), ImageDraw.Draw(outfit), ImageDraw.Draw(cape)
    boots, pants = rgb('#3a2a22'), rgb('#2e3040')
    steel, steel_d, steel_l = rgb('#8a93a6'), rgb('#5a6276'), rgb('#c9d0de')
    top = 12 + o
    bot = top + tl                     # Unterkante Rumpf
    leg_top = bot + 1
    # Beine
    do.rectangle([x0 + 1 + lo[0], leg_top, x0 + 3 + lo[0], 33], fill=pants)
    do.rectangle([x1 - 3 + lo[1], leg_top, x1 - 1 + lo[1], 33], fill=pants)
    do.rectangle([x0 + lo[0], 32, x0 + 3 + lo[0], 34], fill=boots)
    do.rectangle([x1 - 3 + lo[1], 32, x1 + lo[1], 34], fill=boots)
    # Umhang hinten
    dc.polygon([(x0 - 1, top), (x1 + 1, top), (x1 + 4, min(33, bot + 4)), (x0 - 4, min(34, bot + 5))], fill=g(180))
    # Rumpf
    do.rectangle([x0, top, x1, bot - 3], fill=steel)
    if b['hip']:
        # schmalere Schultern, Rüstung unten etwas breiter (Hüfte)
        do.rectangle([x0 - 1, bot - 6, x1 + 1, bot - 3], fill=steel)
    do.rectangle([x0 + 2, top + 1, x0 + 5, top + 4], fill=steel_l)
    do.rectangle([x0, bot - 5, x1, bot - 4], fill=rgb('#5b3b22'))
    mid = (x0 + x1) // 2
    do.rectangle([mid, bot - 5, mid + 1, bot - 4], fill=rgb('#d6ad55'))
    do.rectangle([x0 - b['hip'], bot - 3, x1 + b['hip'], bot], fill=steel_d)
    # Arme
    arm_len = 8 if race != 'zwerg' else 7
    do.rectangle([x0 - 3, top + 1, x0 - 1, top + arm_len], fill=steel_d)
    do.rectangle([x1 + 1, top + 1, x1 + 3, top + arm_len], fill=steel)
    ds.rectangle([x0 - 3, top + arm_len + 1, x0 - 1, top + arm_len + 2], fill=g(180))
    ds.rectangle([x1 + 1, top + arm_len + 1, x1 + 3, top + arm_len + 2], fill=g(180))
    # Schwert in der Hand
    hx, hy = x1 + 3, top + arm_len + 2
    do.line([(hx, hy + 1), (hx + 4, min(35, hy + 10))], fill=rgb('#e4e8f0'), width=1)
    do.line([(hx + 1, hy + 1), (hx + 5, min(35, hy + 10))], fill=rgb('#aab2c2'), width=1)
    do.rectangle([hx - 3, hy, hx + 2, hy], fill=rgb('#d6ad55'))
    # Kragen (gehört zum Umhang, wird mit eingefärbt)
    dc.rectangle([x0, top - 2, x1, top], fill=g(150))
    # Kopf (Haut) – für alle Körper an derselben Stelle, nur dy verschiebt
    ds.ellipse([8, o, 17, 10 + o], fill=g(180))
    ds.point([(16, 8 + o)], fill=g(140))           # Nase
    if gender == 'w':
        ds.point([(14, 5 + o)], fill=g(70))        # Wimper
    if race != 'elf':
        ds.point([(9, 5 + o), (9, 6 + o)], fill=g(150))                 # Ohr
    return autoshade(skin), autoshade(outfit), autoshade(cape)


# Haare, Bart, Augen: gezeichnet für dy = 0, im Spiel um dy verschoben
def hair(frame, style):
    lo, bob = frame_params(frame)
    o = 2 + bob
    img = Image.new('RGBA', (W, H), T)
    d = ImageDraw.Draw(img)
    c, dk = g(180), g(130)
    def cap():
        d.ellipse([7, -2 + o, 17, 5 + o], fill=c)
        d.rectangle([7, 2 + o, 10, 7 + o], fill=c)
        d.point([(14, 3 + o), (16, 3 + o), (12, 4 + o)], fill=c)
    if style == 'kurz':
        cap()
        d.rectangle([7, 2 + o, 10, 9 + o], fill=c)
    elif style == 'zerzaust':
        cap()
        for x, y in [(8, -3), (10, -4), (12, -3), (14, -4), (16, -2), (6, 1)]:
            d.polygon([(x, y + o), (x + 2, y + 2 + o), (x - 1, y + 2 + o)], fill=c)
    elif style == 'lang':
        cap()
        d.polygon([(6, 1 + o), (11, 1 + o), (11, 17 + o), (8, 19 + o), (5, 16 + o)], fill=c)
        d.line([(8, 4 + o), (8, 17 + o)], fill=dk)
        d.rectangle([16, 3 + o, 17, 7 + o], fill=c)
    elif style == 'zopf':
        cap()
        d.ellipse([5, 0 + o, 9, 4 + o], fill=dk)
        d.polygon([(5, 2 + o), (7, 2 + o), (5, 13 + o), (3, 15 + o), (3, 11 + o)], fill=c)
        d.point([(4, 15 + o)], fill=dk)
    elif style == 'dutt':
        cap()
        d.ellipse([4, -3 + o, 9, 2 + o], fill=c)
        d.point([(6, -1 + o)], fill=dk)
    elif style == 'bob':
        cap()
        d.polygon([(6, 1 + o), (11, 1 + o), (11, 11 + o), (6, 11 + o)], fill=c)
        d.rectangle([15, 2 + o, 17, 7 + o], fill=c)
    elif style == 'irokese':
        d.polygon([(9, 0 + o), (16, -1 + o), (15, -4 + o), (11, -5 + o), (8, -3 + o)], fill=c)
        d.rectangle([7, 2 + o, 9, 6 + o], fill=dk)
    elif style == 'glatze':
        pass
    return autoshade(img)


def beard(frame, style):
    lo, bob = frame_params(frame)
    o = 2 + bob
    img = Image.new('RGBA', (W, H), T)
    d = ImageDraw.Draw(img)
    c = g(180)
    if style == 'stoppel':
        for x in range(10, 17):
            d.point([(x, 9 + o)], fill=g(150, 200))
        d.point([(10, 8 + o), (16, 7 + o)], fill=g(150, 200))
    elif style == 'kurz':
        d.polygon([(10, 7 + o), (17, 8 + o), (16, 11 + o), (12, 11 + o)], fill=c)
        d.point([(15, 9 + o), (16, 9 + o)], fill=g(90))   # Mund
    elif style == 'voll':
        d.polygon([(10, 7 + o), (17, 8 + o), (16, 13 + o), (13, 16 + o), (11, 13 + o)], fill=c)
        d.line([(13, 11 + o), (13, 15 + o)], fill=g(130))
        d.point([(15, 9 + o), (16, 9 + o)], fill=g(90))
    elif style == 'zopfbart':
        d.polygon([(10, 7 + o), (17, 8 + o), (16, 11 + o), (12, 11 + o)], fill=c)
        d.polygon([(12, 11 + o), (15, 11 + o), (14, 19 + o), (13, 19 + o)], fill=c)
        d.point([(13, 15 + o), (14, 15 + o)], fill=g(220))   # Ring im Zopf
    return autoshade(img)


# Spitzes Elfenohr: eigene Ebene, liegt über den Haaren
def ears(frame):
    lo, bob = frame_params(frame)
    o = 2 + bob
    img = Image.new('RGBA', (W, H), T)
    d = ImageDraw.Draw(img)
    d.polygon([(11, 4 + o), (5, 2 + o), (5, 3 + o), (11, 6 + o)], fill=g(180))
    d.point([(9, 4 + o)], fill=g(140))
    return autoshade(img)


def eyes(frame):
    lo, bob = frame_params(frame)
    o = 2 + bob
    img = Image.new('RGBA', (W, H), T)
    d = ImageDraw.Draw(img)
    d.point([(14, 6 + o)], fill=g(255))    # Augenweiß-Glanz
    d.point([(15, 6 + o)], fill=g(180))    # Iris (wird eingefärbt)
    return img


def sheet(fn, *args):
    s = Image.new('RGBA', (W * FR, H), T)
    for i in range(FR):
        s.paste(fn(i, *args), (i * W, 0))
    return s


os.makedirs(OUT, exist_ok=True)
for (race, gender) in BUILDS:
    parts = [body(i, race, gender) for i in range(FR)]
    for k, name in enumerate(['skin', 'outfit', 'cape']):
        s = Image.new('RGBA', (W * FR, H), T)
        for i in range(FR):
            s.paste(parts[i][k], (i * W, 0))
        s.save(os.path.join(OUT, '%s_%s_%s.png' % (name, race, gender)))
for st in ['kurz', 'zerzaust', 'lang', 'zopf', 'dutt', 'bob', 'irokese']:
    sheet(hair, st).save(os.path.join(OUT, 'hair_%s.png' % st))
for st in ['stoppel', 'kurz', 'voll', 'zopfbart']:
    sheet(beard, st).save(os.path.join(OUT, 'beard_%s.png' % st))
sheet(ears).save(os.path.join(OUT, 'ears_elf.png'))
sheet(eyes).save(os.path.join(OUT, 'eyes.png'))
print('ok')
