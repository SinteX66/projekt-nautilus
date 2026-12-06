# Erzeugt Pixel-Symbole für Gegenstände (16x16) und Rassen-Varianten des Helden.
# Aufruf: python3 gen_items.py <assets-ordner>
import sys, os, colorsys
from PIL import Image, ImageDraw
A = sys.argv[1]
T = (0, 0, 0, 0)
OL = (20, 15, 24, 255)
def c(h, a=255): h = h.lstrip('#'); return (int(h[0:2],16), int(h[2:4],16), int(h[4:6],16), a)
def new(): return Image.new('RGBA', (16, 16), T)
def outline(img):
    w, h = img.size; px = img.load(); src = img.copy().load()
    for y in range(h):
        for x in range(w):
            if src[x, y][3]: continue
            for dx, dy in ((1,0),(-1,0),(0,1),(0,-1)):
                nx, ny = x+dx, y+dy
                if 0 <= nx < w and 0 <= ny < h and src[nx, ny][3] and src[nx, ny] != OL:
                    px[x, y] = OL; break
    return img
def save(img, n): outline(img).save(os.path.join(A, 'i_' + n + '.png'))
STEEL, STEEL_D, IRON, RUST = c('#c8ccd6'), c('#7d828e'), c('#a3a8b4'), c('#9a6a48')
WOOD, WOOD_D, GOLD, GOLD_D = c('#8a5a32'), c('#5a3a20'), c('#f0c040'), c('#b08020')

def sword(blade, guard, n, long=False):
    im = new(); d = ImageDraw.Draw(im)
    top = 1 if long else 2
    for i in range(10 if long else 9):
        d.point((top + 2 + i, 13 - i - (1 if long else 0)), blade)
        d.point((top + 3 + i, 13 - i - (1 if long else 0)), blade)
    d.line([(2, 10), (6, 14)], fill=guard, width=1)
    d.line([(1, 15), (3, 13)], fill=WOOD_D)
    save(im, n)
sword(RUST, WOOD, 'schwert_rostig')
sword(STEEL, GOLD_D, 'schwert_eisen')
sword(c('#e8f0ff'), GOLD, 'schwert_runen')
sword(STEEL, STEEL_D, 'zweihaender', True)
# Axt
im = new(); d = ImageDraw.Draw(im)
d.line([(3, 14), (11, 4)], fill=WOOD, width=2)
d.polygon([(9, 1), (14, 3), (14, 8), (11, 7), (9, 4)], fill=STEEL)
save(im, 'axt')
# Dolch
im = new(); d = ImageDraw.Draw(im)
d.line([(6, 10), (12, 4)], fill=STEEL, width=2)
d.line([(4, 8), (8, 12)], fill=GOLD_D)
d.line([(3, 13), (5, 11)], fill=WOOD_D, width=2)
save(im, 'dolch')
# Speer
im = new(); d = ImageDraw.Draw(im)
d.line([(1, 15), (11, 5)], fill=WOOD, width=1)
d.polygon([(10, 4), (15, 1), (12, 6)], fill=STEEL)
save(im, 'speer')
# Helm
im = new(); d = ImageDraw.Draw(im)
d.pieslice([2, 3, 13, 16], 180, 360, fill=IRON)
d.rectangle([2, 9, 13, 11], fill=STEEL_D)
d.line([(7, 9), (7, 13)], fill=OL)
save(im, 'helm')
im = new(); d = ImageDraw.Draw(im)
d.pieslice([2, 4, 13, 16], 180, 360, fill=c('#8a6240'))
d.rectangle([2, 9, 13, 10], fill=c('#5a3d24'))
save(im, 'kappe')
# Rüstungen
def armor(col, trim, n):
    im = new(); d = ImageDraw.Draw(im)
    d.polygon([(4, 2), (11, 2), (14, 5), (12, 6), (12, 14), (3, 14), (3, 6), (1, 5)], fill=col)
    d.line([(5, 2), (7, 5), (8, 5), (10, 2)], fill=trim)
    d.line([(3, 12), (12, 12)], fill=trim)
    save(im, n)
armor(c('#8a6240'), c('#5a3d24'), 'lederwams')
armor(IRON, STEEL_D, 'kettenhemd')
armor(c('#5a1a18'), GOLD, 'drachenpanzer')
# Schmuck
im = new(); d = ImageDraw.Draw(im)
d.ellipse([4, 6, 11, 13], outline=GOLD, width=2)
d.rectangle([6, 3, 9, 6], fill=c('#4ac0ff'))
save(im, 'ring')
im = new(); d = ImageDraw.Draw(im)
d.arc([3, 1, 12, 10], 0, 180, fill=GOLD)
d.ellipse([5, 8, 10, 13], fill=c('#d03040'))
save(im, 'amulett')
# Trank
im = new(); d = ImageDraw.Draw(im)
d.rectangle([6, 2, 9, 5], fill=c('#d8d0c0'))
d.ellipse([3, 5, 12, 14], fill=c('#d02838'))
d.point((5, 8), c('#ff9090'))
save(im, 'heiltrank')
# Gold
im = new(); d = ImageDraw.Draw(im)
for x, y in ((3, 9), (8, 10), (6, 6)):
    d.ellipse([x, y, x + 5, y + 4], fill=GOLD)
    d.line([(x + 1, y + 1), (x + 3, y + 1)], fill=c('#fff0a0'))
save(im, 'gold')
# Materialien
im = new(); d = ImageDraw.Draw(im)
d.polygon([(2, 5), (6, 3), (12, 4), (14, 9), (11, 13), (4, 12)], fill=c('#8a8a92'))
d.line([(4, 6), (11, 10)], fill=c('#6a6a72'))
save(im, 'wolfsfell')
im = new(); d = ImageDraw.Draw(im)
d.polygon([(2, 5), (6, 3), (12, 4), (14, 9), (11, 13), (4, 12)], fill=c('#3e3450'))
save(im, 'schattenfell')
im = new(); d = ImageDraw.Draw(im)
d.polygon([(4, 12), (6, 3), (12, 2), (9, 8), (12, 13)], fill=c('#6a9a40'))
save(im, 'goblinohr')
im = new(); d = ImageDraw.Draw(im)
d.line([(3, 12), (12, 3)], fill=c('#e0dac8'), width=2)
d.point([(2, 11), (4, 13), (11, 2), (13, 4)], fill=c('#e0dac8'))
save(im, 'knochen')
im = new(); d = ImageDraw.Draw(im)
d.polygon([(5, 2), (10, 2), (9, 13), (7, 14)], fill=c('#ece4c8'))
save(im, 'orkzahn')
im = new(); d = ImageDraw.Draw(im)
d.polygon([(8, 1), (14, 6), (11, 14), (5, 14), (2, 6)], fill=c('#8a2018'))
d.line([(8, 3), (8, 12)], fill=c('#ff7040'))
save(im, 'drachenschuppe')
im = new(); d = ImageDraw.Draw(im)
d.polygon([(8, 1), (13, 6), (8, 14), (3, 6)], fill=c('#a050ff'))
d.line([(8, 2), (5, 6)], fill=c('#e0c0ff'))
save(im, 'seelenstein')

# ---------- Rassen-Varianten des Helden ----------
hero = Image.open(os.path.join(A, 'hero.png')).convert('RGBA')
def remap(img, fn):
    img = img.copy(); px = img.load()
    for y in range(img.height):
        for x in range(img.width):
            p = px[x, y]
            if p[3]: px[x, y] = fn(p)
    return img
def hsv(p): return colorsys.rgb_to_hsv(p[0]/255, p[1]/255, p[2]/255)
def rgb(h, s, v, a): r, g, b = colorsys.hsv_to_rgb(h, s, v); return (int(r*255), int(g*255), int(b*255), a)
# Elf: helles Haar, grüner Umhang statt rot
def elf(p):
    h, s, v = hsv(p)
    if 0.02 <= h <= 0.11 and s > 0.35 and v < 0.55:   # dunkles braunes Haar -> blond
        return rgb(0.13, 0.45, min(1, v * 2.2), p[3])
    if (h < 0.02 or h > 0.95) and s > 0.45:            # roter Umhang -> grün
        return rgb(0.36, s * 0.8, v, p[3])
    return p
e = remap(hero, elf)
# spitze Ohren an jedem Einzelbild
fw = hero.width // 4
d = ImageDraw.Draw(e)
for i in range(4):
    ox = i * fw
    # Kopf finden: oberste Hautfarbe
    for y in range(4, 16):
        found = None
        for x in range(ox, ox + fw):
            p = e.getpixel((x, y))
            hh, ss, vv = hsv(p)
            if p[3] and 0.03 < hh < 0.12 and ss < 0.5 and vv > 0.7:
                found = x; break
        if found is not None:
            d.point([(found - 1, y), (found - 2, y - 1)], fill=c('#e8c0a0'))
            break
e.save(os.path.join(A, 'hero_elf.png'))
# Zwerg: rotbraunes Haar und Bart, blauer Umhang, Rüstung etwas dunkler
def dwarf(p):
    h, s, v = hsv(p)
    if 0.02 <= h <= 0.11 and s > 0.35 and v < 0.55:
        return rgb(0.04, 0.75, min(1, v * 1.6), p[3])
    if (h < 0.02 or h > 0.95) and s > 0.45:
        return rgb(0.6, s * 0.7, v, p[3])
    return p
dw = remap(hero, dwarf)
d = ImageDraw.Draw(dw)
for i in range(4):
    ox = i * fw
    for y in range(6, 20):
        xs = [x for x in range(ox, ox + fw) if (lambda p: p[3] and 0.03 < hsv(p)[0] < 0.12 and hsv(p)[1] < 0.5 and hsv(p)[2] > 0.7)(dw.getpixel((x, y)))]
        if xs:
            bx = min(xs); by = y + 4
            d.polygon([(bx - 1, by), (bx + 6, by), (bx + 4, by + 6), (bx + 1, by + 6)], fill=c('#b0502a'))
            break
dw.save(os.path.join(A, 'hero_dwarf.png'))
print('ok')
