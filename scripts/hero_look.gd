# Aussehen des Helden: setzt das Bild aus Bausteinen zusammen (assets/hero/).
# Körper je Rasse und Geschlecht, dazu Frisur, Bart und Farben.
# Graue Ebenen werden eingefärbt, am Ende kommt ein dunkler Umriss drum herum.
extends RefCounted

const GENDERS := ["m", "w"]
const GENDER_NAMES := {"m": "Männlich", "w": "Weiblich"}
const HAIR := ["kurz", "zerzaust", "lang", "zopf", "dutt", "bob", "irokese", "glatze"]
const HAIR_NAMES := {"kurz": "Kurz", "zerzaust": "Zerzaust", "lang": "Lang", "zopf": "Pferdeschwanz",
	"dutt": "Dutt", "bob": "Bob", "irokese": "Irokese", "glatze": "Glatze"}
const BEARDS := ["", "stoppel", "kurz", "voll", "zopfbart"]
const BEARD_NAMES := {"": "Kein Bart", "stoppel": "Stoppeln", "kurz": "Kurzer Bart", "voll": "Vollbart", "zopfbart": "Geflochtener Bart"}
const SKIN := [["Hell", Color8(240, 200, 168)], ["Warm", Color8(224, 179, 140)], ["Gebräunt", Color8(196, 144, 104)],
	["Oliv", Color8(176, 136, 96)], ["Dunkel", Color8(132, 92, 64)], ["Tief", Color8(96, 64, 46)]]
const HAIR_COLORS := [["Dunkelbraun", Color8(80, 50, 36)], ["Schwarz", Color8(40, 34, 38)], ["Kastanie", Color8(130, 64, 36)],
	["Rot", Color8(170, 70, 40)], ["Blond", Color8(214, 178, 104)], ["Aschblond", Color8(180, 168, 140)],
	["Grau", Color8(150, 150, 152)], ["Weiß", Color8(225, 225, 222)], ["Nachtblau", Color8(50, 60, 110)]]
const EYE_COLORS := [["Blau", Color8(70, 130, 210)], ["Grün", Color8(80, 160, 90)], ["Braun", Color8(110, 70, 40)],
	["Grau", Color8(140, 150, 160)], ["Bernstein", Color8(210, 150, 50)], ["Violett", Color8(150, 90, 200)]]
const CAPE_COLORS := [["Weinrot", Color8(140, 30, 42)], ["Waldgrün", Color8(40, 100, 55)], ["Königsblau", Color8(40, 70, 150)],
	["Schwarz", Color8(40, 38, 46)], ["Leder", Color8(120, 80, 50)], ["Purpur", Color8(100, 40, 110)],
	["Ocker", Color8(180, 130, 40)], ["Grau", Color8(110, 112, 118)]]
# Kopf tiefer/höher je Körperbau (muss zu werkzeuge/gen_hero.py passen)
const DY := {"mensch": {"m": 0, "w": 1}, "elf": {"m": -1, "w": 0}, "zwerg": {"m": 4, "w": 4}}
const OUTLINE := Color8(20, 15, 24)

static var _cache := {}
static var _imgs := {}


static func default_look() -> Dictionary:
	return {"gender": "m", "hair": 0, "hair_color": 0, "beard": 0, "skin": 1, "eyes": 0, "cape": 0}


static func random_look(gender: String = "") -> Dictionary:
	var l := default_look()
	l["gender"] = gender if gender != "" else GENDERS[randi() % 2]
	l["hair"] = randi() % HAIR.size()
	l["hair_color"] = randi() % HAIR_COLORS.size()
	l["beard"] = (randi() % BEARDS.size()) if l["gender"] == "m" and randf() < 0.6 else 0
	l["skin"] = randi() % SKIN.size()
	l["eyes"] = randi() % EYE_COLORS.size()
	l["cape"] = randi() % CAPE_COLORS.size()
	return l


# Fehlende oder kaputte Werte (alter Spielstand) auffüllen
static func sanitize(l) -> Dictionary:
	var d := default_look()
	if not (l is Dictionary):
		return d
	d["gender"] = str(l.get("gender", "m")) if str(l.get("gender", "m")) in GENDERS else "m"
	var limits := {"hair": HAIR.size(), "hair_color": HAIR_COLORS.size(), "beard": BEARDS.size(),
		"skin": SKIN.size(), "eyes": EYE_COLORS.size(), "cape": CAPE_COLORS.size()}
	for k in limits:
		d[k] = clampi(int(l.get(k, d[k])), 0, int(limits[k]) - 1)
	if d["gender"] == "w":
		d["beard"] = 0
	return d


static func key(race: String, l: Dictionary) -> String:
	return "%s|%s|%d|%d|%d|%d|%d|%d" % [race, l["gender"], l["hair"], l["hair_color"], l["beard"], l["skin"], l["eyes"], l["cape"]]


static func _img(n: String) -> Image:
	if not _imgs.has(n):
		var path := "res://assets/hero/%s.png" % n
		var im: Image = null
		if ResourceLoader.exists(path):
			var tx: Texture2D = load(path)
			if tx != null:
				im = tx.get_image()
		if im == null:
			# Noch nicht von Godot importiert (neue Datei): PNG direkt von der Festplatte lesen
			var abs_path := ProjectSettings.globalize_path(path)
			if FileAccess.file_exists(abs_path):
				im = Image.load_from_file(abs_path)
		if im != null:
			if im.is_compressed():
				im.decompress()
			im.convert(Image.FORMAT_RGBA8)
		_imgs[n] = im
	return _imgs[n]


# Graue Ebene einfärben (Grau 180 = Grundfarbe) und mit Versatz dy auflegen
static func _layer(base: Image, n: String, tint, dy: int) -> void:
	var src := _img(n)
	if src == null:
		return
	var im := src
	if tint is Color:
		im = src.duplicate()
		var c: Color = tint
		for y in im.get_height():
			for x in im.get_width():
				var p := im.get_pixel(x, y)
				if p.a <= 0.0:
					continue
				var f := p.r / 0.706
				im.set_pixel(x, y, Color(minf(1.0, c.r * f), minf(1.0, c.g * f), minf(1.0, c.b * f), p.a))
	base.blend_rect(im, Rect2i(0, 0, im.get_width(), im.get_height()), Vector2i(0, dy))


static func build_image(race: String, l: Dictionary) -> Image:
	var g: String = l["gender"]
	var dy: int = int(DY.get(race, DY["mensch"])[g])
	var base := Image.create(104, 36, false, Image.FORMAT_RGBA8)
	var skin: Color = SKIN[l["skin"]][1]
	var hc: Color = HAIR_COLORS[l["hair_color"]][1]
	_layer(base, "cape_%s_%s" % [race, g], CAPE_COLORS[l["cape"]][1], 0)
	_layer(base, "skin_%s_%s" % [race, g], skin, 0)
	_layer(base, "outfit_%s_%s" % [race, g], null, 0)
	var beard: String = BEARDS[l["beard"]] if g == "m" else ""
	if beard != "":
		_layer(base, "beard_" + beard, hc, dy)
	var hair: String = HAIR[l["hair"]]
	if hair != "glatze":
		_layer(base, "hair_" + hair, hc, dy)
	if race == "elf":
		_layer(base, "ears_elf", skin, dy)
	_layer(base, "eyes", EYE_COLORS[l["eyes"]][1], dy)
	# Umriss
	var out := base.duplicate()
	var w := base.get_width()
	var h := base.get_height()
	for y in h:
		for x in w:
			if base.get_pixel(x, y).a > 0.0:
				continue
			for o in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var nx: int = x + o.x
				var ny: int = y + o.y
				# nicht über die Grenze eines Laufbilds (26 px breit) hinweg
				if nx < 0 or ny < 0 or nx >= w or ny >= h or nx / 26 != x / 26:
					continue
				if base.get_pixel(nx, ny).a > 0.0:
					out.set_pixel(x, y, OUTLINE)
					break
	return out


static func texture(race: String, l: Dictionary) -> Texture2D:
	var k := key(race, l)
	if not _cache.has(k):
		if _cache.size() > 40:
			_cache.clear()
		var im := build_image(race, l)
		if im.is_invisible():
			# Bausteine fehlen: lieber das alte Heldenbild zeigen als gar nichts
			_cache[k] = load("res://assets/hero.png")
		else:
			_cache[k] = ImageTexture.create_from_image(im)
	return _cache[k]



# ---------- Figuren von PixelLab (assets/pixellab/<volk>_<m|w>/<richtung>.png) ----------
const DIRS := ["south", "east", "north", "west"]
static var _dir_cache := {}


# Gibt {"south": Texture2D, …, "foot": Pixel von oben bis zu den Füßen, "h": Bildhöhe} zurück,
# oder ein leeres Wörterbuch, wenn es für dieses Volk noch keine Bilder gibt.
static func dir_textures(race: String, gender: String) -> Dictionary:
	var k := race + "_" + gender
	if _dir_cache.has(k):
		return _dir_cache[k]
	var out := {}
	var foot := 0
	var hgt := 0
	for d in DIRS:
		var path := "res://assets/pixellab/%s/%s.png" % [k, d]
		var im: Image = null
		var abs_path := ProjectSettings.globalize_path(path)
		if FileAccess.file_exists(abs_path):
			im = Image.load_from_file(abs_path)
		elif ResourceLoader.exists(path):
			var tx: Texture2D = load(path)
			im = tx.get_image()
		if im == null:
			_dir_cache[k] = {}
			return {}
		var used := im.get_used_rect()
		foot = maxi(foot, used.end.y)
		hgt = im.get_height()
		out[d] = ImageTexture.create_from_image(im)
	out["foot"] = foot
	out["h"] = hgt
	_dir_cache[k] = out
	return out


static func dir_name(face: Vector2) -> String:
	if absf(face.y) > absf(face.x) * 1.2:
		return "south" if face.y > 0.0 else "north"
	return "east" if face.x >= 0.0 else "west"
