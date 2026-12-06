# Erzeugt Grafiken für die Berufe: Kräuter (Symbol + Pflanze in der Welt),
# neue Tränke, Amboss und Alchemietisch.
# Aufruf: python3 werkzeuge/gen_berufe.py assets
import sys, os
from PIL import Image, ImageDraw
A = sys.argv[1]
T = (0, 0, 0, 0)
OL = (20, 15, 24, 255)


def c(h, a=255):
    h = h.lstrip('#')
    return (int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16), a)


def outline(img):
    w, h = img.size
    px = img.load()
    src = img.copy().load()
    for y in range(h):
        for x in range(w):
            if src[x, y][3]:
                continue
            for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                nx, ny = x + dx, y + dy
                if 0 <= nx < w and 0 <= ny < h and src[nx, ny][3] and src[nx, ny] != OL:
                    px[x, y] = OL
                    break
    return img


def save(img, n):
    outline(img).save(os.path.join(A, n + '.png'))


def herb(leaf, leaf_d, bloom, name, big=False):
    # Symbol 16x16
    im = Image.new('RGBA', (16, 16), T)
    d = ImageDraw.Draw(im)
    d.line([(8, 15), (8, 6)], fill=leaf_d)
    d.polygon([(8, 10), (3, 7), (4, 11)], fill=leaf)
    d.polygon([(8, 12), (13, 9), (12, 13)], fill=leaf)
    d.polygon([(8, 7), (5, 3), (7, 8)], fill=leaf_d)
    if bloom:
        d.ellipse([6, 1, 10, 5], fill=bloom)
        d.point([(8, 3)], fill=c('#fff4c0'))
    save(im, 'i_' + name)
    # Pflanze in der Welt 20x20
    im = Image.new('RGBA', (20, 20), T)
    d = ImageDraw.Draw(im)
    for i, (x, h) in enumerate([(4, 9), (7, 13), (10, 15), (13, 12), (16, 8)]):
        d.line([(x, 19), (x + (1 if i % 2 else -1), 19 - h)], fill=leaf_d if i % 2 else leaf, width=2)
    if bloom:
        for (x, y) in [(6, 7), (10, 4), (14, 8)]:
            d.ellipse([x - 2, y - 2, x + 1, y + 1], fill=bloom)
    save(im, 'herb_' + name)


herb(c('#5aa04a'), c('#3a7030'), c('#e8e070'), 'heilkraut')
herb(c('#3a5a6a'), c('#24404e'), c('#9ad0e8'), 'schattenmoos')
herb(c('#7a5030'), c('#503020'), c('#ff7a30'), 'feuerbluete')

# Großer Heiltrank und Krafttrank
for name, liquid in [('grosser_heiltrank', c('#e83050')), ('krafttrank', c('#f0a020')), ('gifttrank', c('#60d040'))]:
    im = Image.new('RGBA', (16, 16), T)
    d = ImageDraw.Draw(im)
    d.rectangle([6, 1, 9, 4], fill=c('#a08060'))
    d.ellipse([2, 4, 13, 15], fill=c('#d8e0e8'))
    d.ellipse([3, 7, 12, 14], fill=liquid)
    d.point([(5, 8), (6, 7)], fill=c('#ffffff'))
    save(im, 'i_' + name)

# Amboss (Welt, 32x24)
im = Image.new('RGBA', (32, 24), T)
d = ImageDraw.Draw(im)
d.rectangle([10, 14, 21, 22], fill=c('#4a3a30'))      # Holzklotz
d.rectangle([8, 21, 23, 23], fill=c('#3a2a20'))
d.polygon([(3, 6), (26, 6), (29, 9), (22, 11), (20, 14), (12, 14), (10, 11), (5, 10)], fill=c('#5a6070'))
d.line([(4, 6), (26, 6)], fill=c('#9aa4b4'))
d.point([(27, 2), (25, 1), (29, 3)], fill=c('#ffb040'))   # Funken
save(im, 'anvil')

# Alchemietisch (Welt, 32x28)
im = Image.new('RGBA', (32, 28), T)
d = ImageDraw.Draw(im)
d.rectangle([2, 14, 29, 17], fill=c('#7a5232'))
d.rectangle([4, 17, 6, 27], fill=c('#5a3a20'))
d.rectangle([25, 17, 27, 27], fill=c('#5a3a20'))
d.ellipse([6, 6, 13, 14], fill=c('#d8e0e8'))
d.ellipse([7, 9, 12, 13], fill=c('#e83050'))
d.rectangle([16, 4, 19, 13], fill=c('#d8e0e8'))
d.rectangle([16, 8, 19, 13], fill=c('#60d040'))
d.ellipse([21, 8, 27, 14], fill=c('#7a6a50'))   # Mörser
d.line([(24, 4), (25, 10)], fill=c('#a08060'), width=2)
save(im, 'alchemy')
print('ok')
