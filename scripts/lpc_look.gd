# Figuren aus dem LPC-Baukasten (assets/lpc/figur/, gebaut mit werkzeuge/lpc_figuren.py).
# Setzt Körper, Kopf, Augen, Kleidung, Haare, Bart, Helm und Schwert zu einem
# Bewegungs-Blatt zusammen: 8 Spalten, je Bewegung 4 Zeilen (oben, links, unten, rechts).
extends RefCounted

const HeroLook = preload("res://scripts/hero_look.gd")
const F := 64
const COLS := 8
# Bewegungen in der Reihenfolge des Blatts: [Name, Bilder]
const ANIMS := [["idle", 3], ["walk", 8], ["run", 8], ["combat", 2], ["slash", 7], ["halfslash", 6], ["jump", 6], ["sit", 3], ["emote", 3]]
const A_IDLE := 0
const A_WALK := 1
const A_RUN := 2
const A_COMBAT := 3
const A_SLASH := 4
const A_HALF := 5
const A_JUMP := 6
const A_SIT := 7
const SKINS := ["hell", "warm", "gebraeunt", "oliv", "dunkel", "tief"]
const BEARD_MAP := {"stoppel": "stoppel", "kurz": "kurz", "voll": "voll", "zopfbart": "voll"}
const FOOT := 60   # Fußlinie im 64er-Bild

# Waffe/Helm -> Teile im Baukasten (Äxte, Speere usw. zeigen vorerst ein Schwert)
const SWORD_OF := {"schwert_rostig": "iron", "schwert_eisen": "steel", "schwert_runen": "gold", "zweihaender": "steel", "axt": "iron", "dolch": "steel", "speer": "iron"}
const HELM_OF := {"helm": "norman", "kappe": "kettenhaube"}

static var _imgs := {}
static var _sheets := {}
static var _stills := {}


static func frames_of(anim: int) -> int:
	return int(ANIMS[anim][1])


# Richtung aus einem Blick-Vektor: 0 oben, 1 links, 2 unten, 3 rechts
static func dir_of(v: Vector2) -> int:
	if v.length() < 0.01:
		return 2
	if absf(v.x) > absf(v.y):
		return 3 if v.x > 0.0 else 1
	return 2 if v.y > 0.0 else 0


static func frame_index(anim: int, dir: int, f: int) -> int:
	return (anim * 4 + dir) * COLS + clampi(f, 0, frames_of(anim) - 1)


static func _img(rel: String) -> Image:
	if not _imgs.has(rel):
		var path := "res://assets/lpc/figur/%s.png" % rel
		var im: Image = null
		if ResourceLoader.exists(path):
			var tx: Texture2D = load(path)
			if tx != null:
				im = tx.get_image()
		if im == null:
			var abs_path := ProjectSettings.globalize_path(path)
			if FileAccess.file_exists(abs_path):
				im = Image.load_from_file(abs_path)
		if im != null:
			if im.is_compressed():
				im.decompress()
			im.convert(Image.FORMAT_RGBA8)
		_imgs[rel] = im
	return _imgs[rel]


static func equip_opts(equipment: Dictionary) -> Dictionary:
	var opts := {}
	var w = equipment.get("weapon")
	if w != null:
		opts["sword"] = SWORD_OF.get(str(w["id"]), "steel")
	var hd = equipment.get("head")
	if hd != null:
		opts["helm"] = HELM_OF.get(str(hd["id"]), "norman")
	return opts


static func available() -> bool:
	return _img("koerper_m/warm") != null


# Welche Ebenen gehören zu dieser Figur? opts: {"helm": "norman"/"kettenhaube"/"", "shoes", "pants", "no_shirt"}
# Das Schwert ist ein eigenes, größeres Blatt (weapon), weil die Klinge über das 64er-Bild hinausragt.
static func layers(race: String, l: Dictionary, opts: Dictionary = {}) -> Array:
	var g: String = str(l.get("gender", "m"))
	var skin: String = SKINS[clampi(int(l.get("skin", 1)), 0, SKINS.size() - 1)]
	if race == "ork":
		skin = "ork"
	elif race == "goblin":
		skin = "goblin"
	var hc: int = int(l.get("hair_color", 0))
	var out: Array = []
	out.append("koerper_%s/%s" % [g, skin])
	out.append("kopf_%s/%s" % [g, skin])
	out.append("augen/%d" % clampi(int(l.get("eyes", 0)), 0, 5))
	out.append("schuhe_%s/%d" % [g, int(opts.get("shoes", 0))])
	out.append("hose_%s/%d" % [g, int(opts.get("pants", 0))])
	if not opts.get("no_shirt", false):
		out.append("hemd_%s/%d" % [g, clampi(int(l.get("cape", 0)), 0, 7)])
	var beard: String = HeroLook.BEARDS[clampi(int(l.get("beard", 0)), 0, HeroLook.BEARDS.size() - 1)]
	if beard != "" and g == "m":
		out.append("bart_%s/%d" % [BEARD_MAP[beard], hc])
	var helm: String = str(opts.get("helm", ""))
	var hair: String = HeroLook.HAIR[clampi(int(l.get("hair", 0)), 0, HeroLook.HAIR.size() - 1)]
	if hair != "glatze" and (helm == "" or helm == "kesselhut"):
		out.append("haar_%s/%d" % [hair, hc])
	if helm != "":
		out.append("helm/" + helm)
	return out


# Schwert-Blatt: gleiche Anordnung, aber 128 × 128 je Bild (Mitte = Mitte des Figurenbilds)
const WF := 128
static var _weapons := {}


static func weapon(metal: String, behind: bool) -> Texture2D:
	var k := ("schwert_hinten/" if behind else "schwert/") + metal
	if not _weapons.has(k):
		var im := _img(k)
		_weapons[k] = ImageTexture.create_from_image(im) if im != null else null
	return _weapons[k]


static func _build(parts: Array) -> Image:
	var base: Image = null
	for p in parts:
		var im := _img(str(p))
		if im == null:
			continue
		if base == null:
			base = Image.create(im.get_width(), im.get_height(), false, Image.FORMAT_RGBA8)
		base.blend_rect(im, Rect2i(Vector2i.ZERO, im.get_size()), Vector2i.ZERO)
	return base


# Ganzes Bewegungs-Blatt (wird zwischengespeichert)
static func sheet(race: String, l: Dictionary, opts: Dictionary = {}) -> Texture2D:
	var parts := layers(race, l, opts)
	var k := "|".join(parts)
	if not _sheets.has(k):
		var im := _build(parts)
		_sheets[k] = ImageTexture.create_from_image(im) if im != null else null
	return _sheets[k]


# Kleines Standbild (4 Bilder nebeneinander, Blick nach unten) für Porträt, Inventar und Editor
static func still(race: String, l: Dictionary, opts: Dictionary = {}) -> Texture2D:
	var parts := layers(race, l, opts)
	var k := "|".join(parts)
	if not _stills.has(k):
		var im := _build(parts)
		if im == null:
			_stills[k] = null
		else:
			var strip := Image.create(4 * 40, 52, false, Image.FORMAT_RGBA8)
			for i in 4:
				var col: int = [0, 1, 2, 1][i]
				var src := Rect2i(col * F + 12, (A_IDLE * 4 + 2) * F + 10, 40, 52)
				strip.blit_rect(im, src, Vector2i(i * 40, 0))
			_stills[k] = ImageTexture.create_from_image(strip)
	return _stills[k]
