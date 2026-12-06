# Zusätzliche Pixel-Figuren für Projekt Nautilus, abgeleitet aus den eigenen Stil-Sprites.
import sys, os, colorsys
from PIL import Image, ImageDraw
A = sys.argv[1]
T = (0, 0, 0, 0)
def load(n): return Image.open(os.path.join(A, n + '.png')).convert('RGBA')
def save(im, n): im.save(os.path.join(A, n + '.png'))
def hexc(h, a=255): h = h.lstrip('#'); return (int(h[0:2],16), int(h[2:4],16), int(h[4:6],16), a)

def remap(im, fn):
    im = im.copy(); px = im.load()
    for y in range(im.height):
        for x in range(im.width):
            c = px[x, y]
            if c[3] == 0: continue
            px[x, y] = fn(c)
    return im

def hue_shift(im, dh, sat=1.0, val=1.0, min_sat=0.12, hr=(0.0, 1.0)):
    def f(c):
        h, s, v = colorsys.rgb_to_hsv(c[0]/255, c[1]/255, c[2]/255)
        if s >= min_sat and hr[0] <= h <= hr[1]:
            h = (h + dh) % 1.0; s = min(1, s * sat)
        v = min(1, v * val)
        r, g, b = colorsys.hsv_to_rgb(h, s, v)
        return (int(r*255), int(g*255), int(b*255), c[3])
    return remap(im, f)

def frames(im, n):
    w = im.width // n
    return [im.crop((i*w, 0, (i+1)*w, im.height)) for i in range(n)]

def sheet(fr):
    w, h = fr[0].size
    s = Image.new('RGBA', (w*len(fr), h), T)
    for i, f in enumerate(fr): s.paste(f, (i*w, 0))
    return s

def outline(img, col=hexc('#140f18')):
    w, h = img.size; px = img.load(); src = img.copy().load()
    for y in range(h):
        for x in range(w):
            if src[x, y][3] != 0: continue
            for dx, dy in ((1,0),(-1,0),(0,1),(0,-1)):
                nx, ny = x+dx, y+dy
                if 0 <= nx < w and 0 <= ny < h and src[nx, ny][3] != 0 and src[nx, ny][:3] != col[:3]:
                    px[x, y] = col; break
    return img

# Goblin-Bogenschütze: gelblicher Goblin mit Bogen
gob = frames(load('goblin'), 2)
out = []
for f in gob:
    f = hue_shift(f, -0.06, 0.9, 0.95)
    big = Image.new('RGBA', (f.width + 6, f.height), T); big.paste(f, (0, 0))
    d = ImageDraw.Draw(big)
    x = f.width - 3
    d.arc([x - 6, 4, x + 4, f.height - 3], 270, 90, fill=hexc('#6b4a2a'), width=2)
    d.line([x - 1, 5, x - 1, f.height - 4], fill=hexc('#d8d0b8'), width=1)
    out.append(outline(big))
save(sheet(out), 'goblin_archer')

# Ork-Schlächter: großer, grau-grüner Goblin mit Hackbeil (doppelt so groß)
out = []
for f in gob:
    f = hue_shift(f, 0.03, 0.6, 0.8)
    f = f.resize((f.width * 2, f.height * 2), Image.NEAREST)
    big = Image.new('RGBA', (f.width + 10, f.height + 4), T); big.paste(f, (0, 4))
    d = ImageDraw.Draw(big)
    x = f.width - 2
    d.line([x, 10, x + 6, 34], fill=hexc('#4a3426'), width=3)
    d.polygon([(x + 1, 4), (x + 10, 6), (x + 8, 18), (x - 1, 14)], fill=hexc('#9a9ea8'))
    out.append(outline(big))
save(sheet(out), 'orc')

# Knochenschütze: Skelett aus dem Dorfbewohner-Umriss, knochenweiß, dunkle Augen, Bogen
vil = frames(load('villager'), 2)
out = []
for f in vil:
    def bone(c):
        v = (c[0] + c[1] + c[2]) / 3
        if v < 40: return c
        k = 0.55 + v / 255 * 0.6
        return (int(min(255, 225 * k)), int(min(255, 218 * k)), int(min(255, 190 * k)), c[3])
    f = remap(f, bone)
    d = ImageDraw.Draw(f)
    # Rippen und Augen andeuten
    cx = f.width // 2
    for y in (17, 20, 23):
        d.line([cx - 4, y, cx + 3, y], fill=hexc('#6d6658'))
    d.point([(cx - 2, 8), (cx + 1, 8)], fill=hexc('#1a0f10'))
    big = Image.new('RGBA', (f.width + 6, f.height), T); big.paste(f, (0, 0))
    d = ImageDraw.Draw(big)
    x = f.width
    d.arc([x - 6, 6, x + 4, f.height - 4], 270, 90, fill=hexc('#3b2d22'), width=2)
    out.append(outline(big))
save(sheet(out), 'skeleton')

# Aschenwyvern: kleiner, rötlicher Drache
dr = load('dragon')
w = dr.resize((dr.width * 11 // 20, dr.height * 11 // 20), Image.NEAREST)
w = remap(w, lambda c: (min(255, int(c[0] * 1.9 + 20)), int(c[1] * 0.9), int(c[2] * 0.7), c[3]))
save(outline(w), 'wyvern')
g = load('dragon_glow').resize((w.width, w.height), Image.NEAREST)
save(g, 'wyvern_glow')

# Holzfäller (blaugrau mit Axt) und Sammlerin (grün mit Korb) aus dem Dorfbewohner
out = []
for f in vil:
    f = hue_shift(f, 0.45, 0.8, 0.9, 0.15, (0.6, 0.98))
    big = Image.new('RGBA', (f.width + 6, f.height), T); big.paste(f, (0, 0))
    d = ImageDraw.Draw(big)
    x = f.width - 3
    d.line([x, 12, x + 1, 30], fill=hexc('#5a3d24'), width=2)
    d.polygon([(x - 2, 10), (x + 5, 9), (x + 5, 16), (x - 1, 15)], fill=hexc('#a8acb4'))
    out.append(outline(big))
save(sheet(out), 'woodcutter')
out = []
for f in vil:
    f = hue_shift(f, 0.62, 0.8, 1.0, 0.15, (0.6, 0.98))
    d = ImageDraw.Draw(f)
    d.rectangle([2, 20, 8, 26], fill=hexc('#8a6438'))
    d.line([2, 20, 8, 20], fill=hexc('#5a3d24'))
    d.point([(4, 19), (6, 19)], fill=hexc('#c02840'))
    out.append(outline(f))
save(sheet(out), 'gatherer')

# Wegstein mit Rune (aus und an)
for on in (False, True):
    im = Image.new('RGBA', (20, 40), T); d = ImageDraw.Draw(im)
    d.polygon([(3, 39), (4, 8), (10, 1), (16, 8), (17, 39)], fill=hexc('#6c6c76'))
    d.polygon([(4, 39), (5, 9), (10, 3), (10, 39)], fill=hexc('#80808a'))
    rc = hexc('#7cc4ff') if on else hexc('#3a3a42')
    d.line([10, 10, 10, 30], fill=rc, width=2)
    d.line([7, 15, 13, 21], fill=rc)
    d.line([13, 14, 7, 24], fill=rc)
    outline(im)
    save(im, 'waystone_on' if on else 'waystone')
    if on:
        gl = Image.new('RGBA', im.size, T); px = gl.load(); s = im.load()
        for y in range(im.height):
            for x in range(im.width):
                if s[x, y][:3] == rc[:3]: px[x, y] = rc
        save(gl, 'waystone_on_glow')

# Säule (Ruinen)
im = Image.new('RGBA', (18, 44), T); d = ImageDraw.Draw(im)
d.rectangle([3, 6, 14, 40], fill=hexc('#77736a'))
d.rectangle([3, 6, 7, 40], fill=hexc('#8a857b'))
d.rectangle([1, 2, 16, 6], fill=hexc('#8a857b'))
d.rectangle([1, 40, 16, 43], fill=hexc('#5f5b53'))
for y in (14, 24, 33):
    d.line([4, y, 13, y], fill=hexc('#5f5b53'))
save(outline(im), 'pillar')
# Großer dunkler Felsbrocken (Drachenhorst) mit Glut
im = Image.new('RGBA', (40, 26), T); d = ImageDraw.Draw(im)
d.polygon([(2, 25), (5, 10), (14, 3), (27, 2), (36, 10), (38, 25)], fill=hexc('#3a3030'))
d.polygon([(5, 25), (7, 11), (15, 5), (20, 5), (16, 25)], fill=hexc('#4a3e3c'))
d.line([12, 22, 20, 15, 28, 18], fill=hexc('#ff6a1a'), width=1)
save(outline(im), 'ashrock')
gl = Image.new('RGBA', im.size, T); ImageDraw.Draw(gl).line([12, 22, 20, 15, 28, 18], fill=hexc('#ff6a1a'), width=1)
save(gl, 'ashrock_glow')
# Knochen
im = Image.new('RGBA', (12, 6), T); d = ImageDraw.Draw(im)
d.line([2, 3, 9, 3], fill=hexc('#d8d2c0'), width=1)
d.point([(1, 2), (1, 4), (10, 2), (10, 4)], fill=hexc('#d8d2c0'))
save(im, 'bones')
# Lagerkiste
im = Image.new('RGBA', (26, 20), T); d = ImageDraw.Draw(im)
d.rectangle([1, 4, 24, 19], fill=hexc('#7a5634'))
d.rectangle([1, 4, 24, 7], fill=hexc('#93693f'))
for x in (8, 16): d.line([x, 4, x, 19], fill=hexc('#5a3d24'))
save(outline(im), 'crate')
print('ok')
