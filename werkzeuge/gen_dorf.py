# Grafiken für das lebendige Dorf: Palisade, Getreide in drei Wachstumsstufen.
import sys, os, random
sys.argv = [sys.argv[0], sys.argv[1] if len(sys.argv) > 1 else 'assets']
exec(open(os.path.join(os.path.dirname(__file__), 'gen_sprites.py')).read().split('# ---------------- Held ----------------')[0])

def palisade():
    img = Image.new('RGBA', (24, 44), T); d = ImageDraw.Draw(img)
    for i, x in enumerate((1, 9, 17)):
        top = 4 + (i % 2) * 3
        col = rgb('#6b4a2e') if i != 1 else rgb('#5e4029')
        d.rectangle([x, top + 3, x + 5, 43], fill=col)
        d.polygon([(x, top + 3), (x + 2, top), (x + 3, top), (x + 5, top + 3)], fill=col)
        for y in range(top + 8, 42, 7):
            d.point((x + 2, y), fill=shade(col, 0.75))
    d.rectangle([0, 16, 23, 18], fill=rgb('#4a3322'))
    d.rectangle([0, 32, 23, 34], fill=rgb('#4a3322'))
    return finish(img)

def crop(stage, seed):
    r = random.Random(seed)
    img = Image.new('RGBA', (16, 18), T); d = ImageDraw.Draw(img)
    if stage == 0:
        for x in (4, 8, 11):
            d.line([(x, 17), (x + r.randint(-1, 1), 12)], fill=rgb('#5aa040'))
    elif stage == 1:
        for x in (2, 5, 8, 11, 13):
            d.line([(x, 17), (x + r.randint(-1, 1), 6 + r.randint(0, 3))], fill=rgb('#4e9a3a'))
            d.point((x - 1, 11), fill=rgb('#6cb84c'))
    else:
        for x in (2, 5, 8, 11, 13):
            tx = x + r.randint(-1, 1)
            d.line([(x, 17), (tx, 6)], fill=rgb('#b89a40'))
            y0 = 1 + r.randint(0, 2)
            d.rectangle([tx, y0, tx + 1, y0 + 5], fill=rgb('#e2c25a'))
            d.point((tx - 1, y0 + 2), fill=rgb('#c9a845')); d.point((tx + 2, y0 + 3), fill=rgb('#c9a845'))
    return finish(img, sh=False)

save(palisade(), 'palisade')
for st in range(3):
    save(crop(st, st * 7 + 3), 'crop%d' % st)
print('ok')
