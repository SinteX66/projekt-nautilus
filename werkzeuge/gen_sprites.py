# Erzeugt eigene Pixel-Grafiken (keine fremden Assets nötig).
import random, sys, os
from PIL import Image, ImageDraw
OUT = sys.argv[1]
T = (0, 0, 0, 0)

def rgb(h, a=255):
    h = h.lstrip('#'); return (int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16), a)

def shade(c, f):
    return tuple(max(0, min(255, int(v * f))) for v in c[:3]) + (c[3],)

def autoshade(img, light=1.22, dark=0.72):
    w, h = img.size; px = img.load(); src = img.copy().load()
    for y in range(h):
        for x in range(w):
            c = src[x, y]
            if c[3] == 0: continue
            up = src[x, y - 1] if y > 0 else T
            lf = src[x - 1, y] if x > 0 else T
            dn = src[x, y + 1] if y < h - 1 else T
            rt = src[x + 1, y] if x < w - 1 else T
            if up[3] == 0 or lf[3] == 0: px[x, y] = shade(c, light)
            elif dn[3] == 0 or rt[3] == 0: px[x, y] = shade(c, dark)

def outline(img, col=rgb('#140f18')):
    w, h = img.size; px = img.load(); src = img.copy().load()
    for y in range(h):
        for x in range(w):
            if src[x, y][3] != 0: continue
            for dx, dy in ((1,0),(-1,0),(0,1),(0,-1)):
                nx, ny = x + dx, y + dy
                if 0 <= nx < w and 0 <= ny < h and src[nx, ny][3] != 0:
                    px[x, y] = col; break

def finish(img, sh=True):
    if sh: autoshade(img)
    outline(img)
    return img

def sheet(frames):
    w, h = frames[0].size
    s = Image.new('RGBA', (w * len(frames), h), T)
    for i, f in enumerate(frames): s.paste(f, (i * w, 0))
    return s

def save(img, name):
    img.save(os.path.join(OUT, name + '.png'))

# ---------------- Held ----------------
def hero(frame):
    img = Image.new('RGBA', (26, 36), T); d = ImageDraw.Draw(img)
    lo = [(0, 0), (-1, 1), (0, 0), (1, -1)][frame]
    bob = 1 if frame in (1, 3) else 0
    o = 2 + bob  # obere Kante
    boots, pants = rgb('#3a2a22'), rgb('#2e3040')
    # Beine
    d.rectangle([9 + lo[0], 27 + o, 11 + lo[0], 31 + 2], fill=pants)
    d.rectangle([14 + lo[1], 27 + o, 16 + lo[1], 31 + 2], fill=pants)
    d.rectangle([8 + lo[0], 32, 11 + lo[0], 34], fill=boots)
    d.rectangle([14 + lo[1], 32, 17 + lo[1], 34], fill=boots)
    # Umhang hinten
    d.polygon([(7, 12 + o), (18, 12 + o), (21, 30 + o), (4, 31 + o)], fill=rgb('#6e1b25'))
    # Rumpf
    steel, steel_d, steel_l = rgb('#8a93a6'), rgb('#5a6276'), rgb('#c9d0de')
    d.rectangle([8, 12 + o, 17, 23 + o], fill=steel)
    d.rectangle([10, 13 + o, 13, 16 + o], fill=steel_l)
    d.rectangle([8, 21 + o, 17, 22 + o], fill=rgb('#5b3b22'))
    d.rectangle([12, 21 + o, 13, 22 + o], fill=rgb('#d6ad55'))
    d.rectangle([8, 23 + o, 17, 26 + o], fill=steel_d)
    # Arme
    d.rectangle([5, 13 + o, 7, 21 + o], fill=steel_d)
    d.rectangle([5, 22 + o, 7, 23 + o], fill=rgb('#e0b38c'))
    d.rectangle([18, 13 + o, 20, 21 + o], fill=steel)
    d.rectangle([18, 22 + o, 20, 23 + o], fill=rgb('#e0b38c'))
    # Schwert
    d.line([(20, 24 + o), (24, 33)], fill=rgb('#e4e8f0'), width=1)
    d.line([(21, 24 + o), (25, 33)], fill=rgb('#aab2c2'), width=1)
    d.rectangle([17, 22 + o, 22, 22 + o], fill=rgb('#d6ad55'))
    # Kragen
    d.rectangle([8, 10 + o, 17, 12 + o], fill=rgb('#8c2430'))
    # Kopf
    d.ellipse([8, 0 + o, 17, 10 + o], fill=rgb('#e0b38c'))
    d.ellipse([7, -2 + o, 17, 5 + o], fill=rgb('#3b2620'))
    d.rectangle([7, 2 + o, 10, 9 + o], fill=rgb('#3b2620'))
    d.point([(14, 3 + o), (16, 3 + o), (12, 4 + o)], fill=rgb('#3b2620'))
    d.point([(14, 6 + o), (15, 6 + o)], fill=rgb('#1c1820'))
    d.point([(16, 8 + o)], fill=rgb('#c48f6a'))
    return finish(img)

# ---------------- Dorfbewohnerin ----------------
def villager(frame):
    img = Image.new('RGBA', (22, 34), T); d = ImageDraw.Draw(img); o = 2 + frame
    d.polygon([(6, 14 + o), (15, 14 + o), (18, 32), (3, 32)], fill=rgb('#4f5a3a'))
    d.polygon([(8, 18 + o), (13, 18 + o), (14, 30), (7, 30)], fill=rgb('#cfc4a8'))
    d.rectangle([6, 11 + o, 15, 17 + o], fill=rgb('#6b4a6e'))
    d.rectangle([3, 12 + o, 5, 20 + o], fill=rgb('#6b4a6e'))
    d.rectangle([16, 12 + o, 18, 19 + o], fill=rgb('#6b4a6e'))
    d.ellipse([15, 18 + o, 21, 23 + o], fill=rgb('#8a6436'))
    d.ellipse([6, 2 + o, 15, 11 + o], fill=rgb('#e6c09c'))
    d.ellipse([5, 0 + o, 15, 6 + o], fill=rgb('#a0562e'))
    d.ellipse([3, 1 + o, 7, 5 + o], fill=rgb('#a0562e'))
    d.point([(12, 7 + o), (13, 7 + o)], fill=rgb('#1c1820'))
    return finish(img)

# ---------------- Jäger ----------------
def hunter(frame):
    img = Image.new('RGBA', (24, 40), T); d = ImageDraw.Draw(img); o = 6 + frame
    d.line([(19, 0), (19, 39)], fill=rgb('#6a4a2a'))
    d.polygon([(18, 0), (20, 0), (19, -1), (17, 3), (21, 3)], fill=rgb('#cfd4dc'))
    d.polygon([(17, 3), (21, 3), (19, -2)], fill=rgb('#cfd4dc'))
    d.rectangle([8, 26 + o, 10, 33], fill=rgb('#3a3224')); d.rectangle([13, 26 + o, 15, 33], fill=rgb('#3a3224'))
    d.rectangle([7, 12 + o, 16, 26 + o], fill=rgb('#3f5232'))
    d.rectangle([7, 22 + o, 16, 23 + o], fill=rgb('#5b3b22'))
    d.rectangle([4, 13 + o, 6, 21 + o], fill=rgb('#34442a'))
    d.rectangle([17, 13 + o, 18, 20 + o], fill=rgb('#3f5232'))
    d.ellipse([7, 3 + o, 16, 12 + o], fill=rgb('#d9ad88'))
    d.polygon([(6, 9 + o), (11, -1 + o), (17, 9 + o), (17, 5 + o), (11, 0 + o), (6, 5 + o)], fill=rgb('#2f4026'))
    d.polygon([(6, 12 + o), (6, 4 + o), (11, 0 + o), (16, 4 + o), (17, 8 + o), (13, 6 + o), (9, 7 + o), (8, 12 + o)], fill=rgb('#2f4026'))
    d.point([(14, 8 + o), (15, 8 + o)], fill=rgb('#1c1820'))
    d.rectangle([7, 33, 10, 34], fill=rgb('#2a2018')); d.rectangle([13, 33, 16, 34], fill=rgb('#2a2018'))
    return finish(img)

# ---------------- Goblin ----------------
def goblin(frame, glow=False):
    img = Image.new('RGBA', (24, 26), T); d = ImageDraw.Draw(img); o = 2 + frame
    if glow:
        d.point([(14, 9 + o), (17, 9 + o)], fill=rgb('#ff4020')); return img
    sk = rgb('#5e7a34')
    d.rectangle([7, 19 + o, 9, 23], fill=rgb('#3a2e22')); d.rectangle([13, 19 + o, 15, 23], fill=rgb('#3a2e22'))
    d.ellipse([5, 11 + o, 17, 21 + o], fill=rgb('#6a4b2c'))
    d.rectangle([3, 13 + o, 5, 18 + o], fill=sk); d.rectangle([17, 13 + o, 19, 17 + o], fill=sk)
    d.line([(19, 17 + o), (23, 12 + o)], fill=rgb('#b8bcc4'))
    d.ellipse([8, 4 + o, 19, 13 + o], fill=sk)
    d.polygon([(8, 7 + o), (1, 3 + o), (8, 10 + o)], fill=sk)
    d.polygon([(18, 7 + o), (23, 4 + o), (19, 10 + o)], fill=sk)
    d.point([(14, 9 + o), (17, 9 + o)], fill=rgb('#ff4020'))
    d.line([(14, 11 + o), (17, 11 + o)], fill=rgb('#2a2018'))
    return finish(img)

# ---------------- Wolf ----------------
def wolf(frame, glow=False, dark=False):
    img = Image.new('RGBA', (40, 26), T); d = ImageDraw.Draw(img); o = frame
    eyes = [(33, 9 + o)]
    if glow:
        d.point(eyes, fill=rgb('#ffb030')); return img
    f, fd = (rgb('#4a4458'), rgb('#2e2a3a')) if dark else (rgb('#7c7a80'), rgb('#55535c'))
    for x in (9, 13, 25, 29):
        d.rectangle([x, 16, x + 2, 24], fill=fd)
    d.polygon([(5, 10 + o), (0, 4 + o), (2, 3 + o), (8, 8 + o)], fill=f)
    d.ellipse([5, 7 + o, 31, 19 + o], fill=f)
    d.ellipse([22, 4 + o, 33, 13 + o], fill=f)
    d.polygon([(30, 7 + o), (39, 10 + o), (38, 13 + o), (30, 13 + o)], fill=f)
    d.polygon([(24, 5 + o), (25, 0 + o), (28, 4 + o)], fill=fd)
    d.polygon([(27, 5 + o), (29, 0 + o), (31, 5 + o)], fill=f)
    d.line([(32, 13 + o), (37, 13 + o)], fill=rgb('#e8e4dc'))
    d.point(eyes, fill=rgb('#ffb030'))
    return finish(img)

# ---------------- Bäume & Pflanzen ----------------
def pine(seed, h=78):
    random.seed(seed)
    img = Image.new('RGBA', (44, h), T); d = ImageDraw.Draw(img)
    d.rectangle([20, h - 12, 23, h - 1], fill=rgb('#4a3222'))
    tiers = 5
    for i in range(tiers):
        top = 2 + i * (h - 18) // (tiers + 1)
        bot = top + (h - 14) // 3
        half = 6 + i * 4 + random.randint(-1, 1)
        col = [rgb('#1d3a26'), rgb('#22422a'), rgb('#264a2e'), rgb('#2a4f30'), rgb('#2d5232')][i]
        pts = [(22, top)]
        for k in range(5):
            pts.append((22 + half * (k + 1) // 5 + random.randint(0, 1), top + (bot - top) * (k + 1) // 5))
        pts.append((22 - half, bot))
        for k in range(4, 0, -1):
            pts.append((22 - half * k // 5 - random.randint(0, 1), top + (bot - top) * k // 5))
        d.polygon(pts, fill=col)
        for _ in range(half):
            x = 22 - random.randint(0, half - 1); y = random.randint(top + 3, bot - 1)
            if img.getpixel((x, y))[3]: img.putpixel((x, y), rgb('#3f6a3c'))
    return finish(img)

def oak(seed):
    random.seed(seed)
    img = Image.new('RGBA', (60, 66), T); d = ImageDraw.Draw(img)
    d.polygon([(26, 65), (34, 65), (32, 38), (28, 38)], fill=rgb('#4e3624'))
    d.line([(30, 44), (21, 36)], fill=rgb('#4e3624'), width=2)
    blobs = [(30, 22, 16), (17, 30, 11), (43, 29, 12), (22, 14, 10), (39, 13, 10), (30, 34, 10)]
    for x, y, r in blobs:
        d.ellipse([x - r, y - r, x + r, y + r], fill=rgb('#2c4a24'))
    for x, y, r in blobs:
        rr = r - 4
        d.ellipse([x - rr - 2, y - rr - 3, x + rr - 2, y + rr - 3], fill=rgb('#3a5e2c'))
    for _ in range(70):
        x, y = random.randint(4, 56), random.randint(2, 46)
        if img.getpixel((x, y))[3] and img.getpixel((x, y))[:3] != (78, 54, 36):
            img.putpixel((x, y), rgb(random.choice(['#4d7536', '#24401f', '#567f3c'])))
    return finish(img, sh=False)

def deadtree():
    img = Image.new('RGBA', (40, 64), T); d = ImageDraw.Draw(img); c = rgb('#3c3330')
    d.polygon([(17, 63), (23, 63), (21, 20), (19, 20)], fill=c)
    for a, b in [((20, 34), (7, 22)), ((7, 22), (3, 14)), ((20, 28), (33, 16)), ((33, 16), (36, 8)), ((20, 20), (16, 6)), ((20, 22), (26, 4)), ((10, 25), (14, 18))]:
        d.line([a, b], fill=c, width=2)
    return finish(img, sh=False)

def bush(seed):
    random.seed(seed)
    img = Image.new('RGBA', (28, 16), T); d = ImageDraw.Draw(img)
    for x, y, r in [(9, 10, 6), (18, 9, 7), (13, 7, 6)]:
        d.ellipse([x - r, y - r, x + r, y + r], fill=rgb('#2f4e28'))
    for _ in range(10):
        x, y = random.randint(3, 25), random.randint(2, 14)
        if img.getpixel((x, y))[3]: img.putpixel((x, y), rgb(random.choice(['#4a7036', '#a8283a'])))
    return finish(img)

def grass(seed):
    random.seed(seed)
    img = Image.new('RGBA', (14, 10), T); d = ImageDraw.Draw(img)
    for i in range(6):
        x = random.randint(1, 12); hgt = random.randint(4, 9)
        d.line([(x, 9), (x + random.randint(-2, 2), 9 - hgt)], fill=rgb(random.choice(['#3b5e2e', '#4a7034', '#56803a'])))
    if random.random() < 0.4:
        img.putpixel((random.randint(2, 11), random.randint(1, 4)), rgb(random.choice(['#d8c050', '#c8d0e8', '#c04860'])))
    return img

def rock():
    img = Image.new('RGBA', (22, 14), T); d = ImageDraw.Draw(img)
    d.polygon([(1, 13), (3, 6), (8, 2), (15, 3), (20, 8), (21, 13)], fill=rgb('#6a6670'))
    d.polygon([(4, 7), (8, 3), (12, 4), (8, 7)], fill=rgb('#8e8a94'))
    return finish(img)

def lantern(glow=False):
    img = Image.new('RGBA', (12, 36), T); d = ImageDraw.Draw(img)
    if glow:
        d.rectangle([4, 7, 7, 11], fill=rgb('#ffd890')); return img
    d.rectangle([5, 10, 6, 35], fill=rgb('#3a2c22'))
    d.rectangle([2, 3, 9, 5], fill=rgb('#2a2420'))
    d.rectangle([3, 6, 8, 12], fill=rgb('#2a2420'))
    d.rectangle([4, 7, 7, 11], fill=rgb('#ffd890'))
    d.rectangle([3, 33, 8, 35], fill=rgb('#3a2c22'))
    return finish(img, sh=False)

def campfire():
    img = Image.new('RGBA', (22, 10), T); d = ImageDraw.Draw(img)
    for i in range(7):
        x = 2 + i * 3; d.ellipse([x - 2, 6, x + 1, 9], fill=rgb('#6c6a70'))
    d.line([(4, 6), (17, 3)], fill=rgb('#5a3a24'), width=2)
    d.line([(4, 3), (17, 6)], fill=rgb('#4a2e1c'), width=2)
    return finish(img)

def fence():
    img = Image.new('RGBA', (34, 16), T); d = ImageDraw.Draw(img)
    for x in (2, 15, 28):
        d.rectangle([x, 2, x + 2, 15], fill=rgb('#5c4330'))
    d.rectangle([1, 5, 32, 6], fill=rgb('#6e5038')); d.rectangle([1, 10, 32, 11], fill=rgb('#6e5038'))
    return finish(img)

def sign():
    img = Image.new('RGBA', (20, 24), T); d = ImageDraw.Draw(img)
    d.rectangle([9, 8, 10, 23], fill=rgb('#4e3826'))
    d.polygon([(1, 3), (16, 3), (19, 6), (16, 9), (1, 9)], fill=rgb('#7a5a3c'))
    d.line([(4, 6), (13, 6)], fill=rgb('#3a2a1c'))
    return finish(img)

def dragon(glow=False):
    img = Image.new('RGBA', (150, 96), T); d = ImageDraw.Draw(img)
    if glow:
        d.point([(118, 30), (119, 30), (122, 31)], fill=rgb('#ff7a20')); return img
    c = rgb('#1e1418'); w = rgb('#2c1c22')
    d.polygon([(70, 46), (20, 4), (34, 22), (8, 18), (30, 36), (6, 40), (40, 52)], fill=w)
    d.polygon([(80, 44), (100, 2), (98, 22), (122, 8), (108, 32), (130, 30), (96, 52)], fill=w)
    d.ellipse([46, 40, 102, 70], fill=c)
    d.polygon([(48, 56), (10, 80), (2, 92), (18, 86), (52, 66)], fill=c)
    d.polygon([(92, 48), (108, 30), (126, 26), (130, 34), (112, 38), (100, 54)], fill=c)
    d.polygon([(112, 28), (108, 18), (116, 26)], fill=c); d.polygon([(118, 27), (120, 16), (122, 27)], fill=c)
    for x in (56, 70, 84, 94):
        d.rectangle([x, 66, x + 5, 82], fill=c)
    d.point([(118, 30), (119, 30), (122, 31)], fill=rgb('#ff7a20'))
    return finish(img, sh=False)

# ---------------- Boden-/Wand-Texturen (16x16 = 1 Feld) ----------------
def tex_noise(seed, cols, extra=None):
    random.seed(seed); img = Image.new('RGBA', (16, 16)); px = img.load()
    for y in range(16):
        for x in range(16):
            px[x, y] = rgb(random.choices(cols[0], cols[1])[0])
    if extra: extra(img, px)
    return img

def grass_tex():
    def ex(img, px):
        for _ in range(14):
            x, y = random.randint(0, 15), random.randint(1, 15)
            px[x, y] = rgb('#5d8a3e'); px[x, (y - 1) % 16] = rgb('#4b7434')
    return tex_noise(1, (['#3b5e2c', '#355628', '#41662f', '#2f4f25'], [5, 4, 3, 2]), ex)

def dirt_tex():
    def ex(img, px):
        for _ in range(8):
            x, y = random.randint(0, 15), random.randint(0, 15)
            px[x, y] = rgb('#8a7a66'); px[(x + 1) % 16, y] = rgb('#6c5e4e')
    return tex_noise(2, (['#6a5038', '#5f4732', '#735840', '#56402c'], [5, 4, 3, 2]), ex)

def cliff_tex():
    random.seed(3); img = Image.new('RGBA', (16, 16), rgb('#2a2628')); d = ImageDraw.Draw(img)
    rows = [(0, 4), (5, 9), (10, 15)]
    for i, (y0, y1) in enumerate(rows):
        x = -random.randint(0, 5) if i % 2 else 0
        while x < 16:
            w = random.randint(5, 8)
            col = rgb(random.choice(['#5c5660', '#544e58', '#625c66', '#4e4852']))
            d.rectangle([x, y0, x + w - 2, y1 - 1], fill=col)
            d.line([(x, y0), (x + w - 2, y0)], fill=shade(col, 1.25))
            if x + w - 2 >= 16:
                d.rectangle([x - 16, y0, x + w - 18, y1 - 1], fill=col)
            x += w
    return img

def plank_tex():
    img = Image.new('RGBA', (16, 16), rgb('#5a3e2a')); d = ImageDraw.Draw(img); random.seed(4)
    for x in range(0, 16, 4):
        col = rgb(random.choice(['#6e4c32', '#664630', '#74523a']))
        d.rectangle([x, 0, x + 2, 15], fill=col)
        d.point([(x + 1, random.randint(2, 13))], fill=rgb('#4a3222'))
    return img

def roof_tex():
    img = Image.new('RGBA', (16, 16), rgb('#3a1e1c')); d = ImageDraw.Draw(img)
    for r in range(4):
        off = 2 if r % 2 else 0
        for x in range(-4, 16, 4):
            d.rectangle([x + off, r * 4, x + off + 2, r * 4 + 2], fill=rgb('#7a3428'))
            d.point([(x + off, r * 4)], fill=rgb('#9a4a34'))
    return img

def stonewall_tex():
    return cliff_tex().transpose(Image.FLIP_LEFT_RIGHT)

def water_tex():
    def ex(img, px):
        for _ in range(6):
            x, y = random.randint(0, 13), random.randint(0, 15)
            for k in range(3): px[x + k, y] = rgb('#5f8fb0')
    return tex_noise(5, (['#1f3a52', '#22405a', '#1c3548'], [5, 4, 3]), ex)

os.makedirs(OUT, exist_ok=True)
save(sheet([hero(i) for i in range(4)]), 'hero')
save(sheet([villager(i) for i in range(2)]), 'villager')
save(sheet([hunter(i) for i in range(2)]), 'hunter')
save(sheet([goblin(i) for i in range(2)]), 'goblin')
save(sheet([goblin(i, True) for i in range(2)]), 'goblin_glow')
save(sheet([wolf(i) for i in range(2)]), 'wolf')
save(sheet([wolf(i, dark=True) for i in range(2)]), 'wolf_dark')
save(sheet([wolf(i, True) for i in range(2)]), 'wolf_glow')
for i in range(3): save(pine(10 + i, 70 + i * 8), 'pine%d' % i)
for i in range(2): save(oak(20 + i), 'oak%d' % i)
save(deadtree(), 'deadtree')
for i in range(3): save(bush(30 + i), 'bush%d' % i)
for i in range(4): save(grass(40 + i), 'grass%d' % i)
save(rock(), 'rock'); save(lantern(), 'lantern'); save(lantern(True), 'lantern_glow')
save(campfire(), 'campfire'); save(fence(), 'fence'); save(sign(), 'sign')
save(dragon(), 'dragon'); save(dragon(True), 'dragon_glow')
for n, f in [('t_grass', grass_tex), ('t_dirt', dirt_tex), ('t_cliff', cliff_tex), ('t_plank', plank_tex), ('t_roof', roof_tex), ('t_water', water_tex), ('t_wall', stonewall_tex)]:
    save(f(), n)
print('ok')
