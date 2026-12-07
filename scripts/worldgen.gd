# Weltgenerator: erzeugt aus einer Zahl (Seed) eine riesige Welt mit Kontinenten, Inseln,
# Wäldern, Wüsten, Steppen, Sümpfen, Gebirgen und Arktis.
# Nichts wird vorher berechnet: jede Stelle der Welt lässt sich jederzeit aus dem Seed
# ausrechnen. So kann die Welt riesig sein und wird nur dort geladen, wo der Held ist.
# Norden (oben) ist kalt, Süden (unten) heiß. Höhe macht kälter.
extends RefCounted

const TILE := 64.0          # Größe eines Feldes in Pixeln (2 Meter)
const W := 16384            # Breite in Feldern  (≈ 32 km)
const H := 12288            # Höhe in Feldern    (≈ 24 km)

# Landschaften
enum {TIEFSEE, MEER, STRAND, WIESE, WALD, DUNKELWALD, SUMPF, STEPPE, WUESTE, DSCHUNGEL,
	TAIGA, TUNDRA, SCHNEE, GEBIRGE, GIPFEL, EIS, FLUSS}

const NAMES := ["Tiefsee", "Meer", "Strand", "Wiese", "Wald", "Dunkelwald", "Sumpf", "Steppe", "Wüste",
	"Dschungel", "Taiga", "Tundra", "Schnee", "Gebirge", "Gipfel", "Packeis", "Fluss"]
const COLORS := [Color8(22, 44, 86), Color8(38, 78, 128), Color8(214, 198, 140), Color8(110, 160, 72),
	Color8(52, 112, 52), Color8(30, 70, 42), Color8(70, 92, 60), Color8(176, 168, 98), Color8(222, 192, 120),
	Color8(40, 128, 56), Color8(58, 96, 78), Color8(150, 160, 130), Color8(236, 240, 244), Color8(118, 108, 100),
	Color8(210, 210, 214), Color8(196, 222, 236), Color8(78, 140, 196)]
# kann man darauf laufen?
const WALKABLE := [false, false, true, true, true, true, true, true, true, true, true, true, true, true, false, true, true]

var world_seed := 0
var n_cont: FastNoiseLite     # Kontinente
var n_detail: FastNoiseLite   # Küsten, Inseln
var n_warp: FastNoiseLite     # verbiegt die Formen, damit sie natürlich wirken
var n_temp: FastNoiseLite
var n_moist: FastNoiseLite
var n_ridge: FastNoiseLite    # Gebirgsketten
var n_river: FastNoiseLite    # Flüsse (schmale Linien, wo das Rauschen 0 ist)


func _init(s: int) -> void:
	world_seed = s
	n_cont = _noise(s, 1.0 / 2700.0, 6, FastNoiseLite.TYPE_SIMPLEX_SMOOTH)
	n_detail = _noise(s + 11, 1.0 / 200.0, 4, FastNoiseLite.TYPE_SIMPLEX_SMOOTH)
	n_warp = _noise(s + 23, 1.0 / 1300.0, 2, FastNoiseLite.TYPE_SIMPLEX_SMOOTH)
	n_temp = _noise(s + 37, 1.0 / 1500.0, 3, FastNoiseLite.TYPE_SIMPLEX_SMOOTH)
	n_moist = _noise(s + 51, 1.0 / 900.0, 4, FastNoiseLite.TYPE_SIMPLEX_SMOOTH)
	n_ridge = _noise(s + 67, 1.0 / 950.0, 4, FastNoiseLite.TYPE_SIMPLEX)
	n_ridge.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	n_river = _noise(s + 79, 1.0 / 620.0, 2, FastNoiseLite.TYPE_SIMPLEX_SMOOTH)


static func _noise(s: int, freq: float, octaves: int, kind: int) -> FastNoiseLite:
	var n := FastNoiseLite.new()
	n.seed = s
	n.noise_type = kind
	n.frequency = freq
	n.fractal_type = FastNoiseLite.FRACTAL_FBM
	n.fractal_octaves = octaves
	return n


# Höhe: unter 0 = Wasser. Am Rand der Welt wird alles zu Meer.
func elevation(x: float, y: float) -> float:
	var wx := x + n_warp.get_noise_2d(x, y) * 220.0
	var wy := y + n_warp.get_noise_2d(x + 977.0, y - 311.0) * 220.0
	var e := n_cont.get_noise_2d(wx, wy) * 1.0 + n_detail.get_noise_2d(wx, wy) * 0.22 + 0.06
	# Gebirgsketten nur auf Land
	if e > 0.05:
		var r := n_ridge.get_noise_2d(wx, wy)
		e += maxf(0.0, r - 0.5) * 1.1 * clampf((e - 0.08) * 4.0, 0.0, 1.0)
	var dx := absf(x / W * 2.0 - 1.0)
	var dy := absf(y / H * 2.0 - 1.0)
	var edge := maxf(dx, dy)
	e -= smoothstep(0.72, 0.98, edge) * 0.9
	return e


# Temperatur: Norden kalt, Süden heiß, Höhe kühlt ab
func temperature(x: float, y: float, e: float) -> float:
	var lat := y / H                        # 0 oben, 1 unten
	var t := lat * 2.1 - 1.05               # -1.05 .. 1.05
	t += n_temp.get_noise_2d(x, y) * 0.45
	t -= maxf(0.0, e - 0.25) * 1.4
	return t


func moisture(x: float, y: float) -> float:
	return n_moist.get_noise_2d(x, y)


func biome_from(e: float, t: float, m: float) -> int:
	if e < -0.22:
		return EIS if t < -0.95 else TIEFSEE
	if e < 0.0:
		return EIS if t < -0.9 else MEER
	if e > 0.62:
		return GIPFEL
	if e > 0.44:
		return GEBIRGE
	if e < 0.035:
		return SCHNEE if t < -0.6 else STRAND
	if t < -0.62:
		return SCHNEE
	if t < -0.35:
		return TAIGA if m > 0.0 else TUNDRA
	if t > 0.45:
		if m < -0.05:
			return WUESTE
		if m < 0.2:
			return STEPPE
		return DSCHUNGEL
	if m > 0.42 and e < 0.16:
		return SUMPF
	if m > 0.28:
		return DUNKELWALD
	if m > -0.05:
		return WALD
	if m > -0.35:
		return WIESE
	return STEPPE


# Landschaft an einem Feld (Feld-Koordinaten)
func biome(tx: int, ty: int) -> int:
	if tx < 0 or ty < 0 or tx >= W or ty >= H:
		return TIEFSEE
	var x := float(tx)
	var y := float(ty)
	var e := elevation(x, y)
	var t := temperature(x, y, e)
	if river(x, y, e) > 0.0 and t > -0.62:
		return FLUSS
	return biome_from(e, t, moisture(x, y))


# Fluss-Stärke (0 = kein Fluss, 1 = Flussmitte). Flüsse werden zum Meer hin breiter.
func river(x: float, y: float, e: float, wide: float = 1.0) -> float:
	if e < 0.02 or e > 0.44:
		return 0.0
	var wx := x + n_warp.get_noise_2d(y, x) * 120.0
	var r := absf(n_river.get_noise_2d(wx, y))
	var width := lerpf(0.014, 0.006, clampf((e - 0.02) / 0.35, 0.0, 1.0)) * wide
	return clampf(1.0 - r / width, 0.0, 1.0)


# Landschaft an einem Punkt in Pixeln
func biome_at(p: Vector2) -> int:
	return biome(floori(p.x / TILE), floori(p.y / TILE))


# Übersichtskarte: ein Bild, bei dem jedes Pixel step×step Felder zusammenfasst
func overview(step: int) -> Image:
	var w := W / step
	var h := H / step
	var img := Image.create(w, h, false, Image.FORMAT_RGB8)
	for py in h:
		for px in w:
			var tx := px * step
			var ty := py * step
			var e := elevation(tx, ty)
			var tt := temperature(tx, ty, e)
			var b := biome_from(e, tt, moisture(tx, ty))
			if tt > -0.62 and river(tx, ty, e, 3.5) > 0.0:
				b = FLUSS
			var c: Color = COLORS[b]
			# leichte Schattierung nach Höhe, damit Berge plastisch wirken
			if e > 0.0:
				var e2 := elevation(tx + step, ty + step)
				c = c.lightened(clampf((e - e2) * 6.0, 0.0, 0.25)) if e > e2 else c.darkened(clampf((e2 - e) * 6.0, 0.0, 0.25))
			img.set_pixel(px, py, c)
	return img


# Startplatz suchen: gemäßigter Wald oder Wiese auf einem großen Landstück,
# eher im Westen und in der Mitte (wie im Spielkonzept: „Mitte-links“).
func find_start() -> Vector2i:
	var best := Vector2i(W / 3, H / 2)
	var best_score := -INF
	var step := 96
	for ty in range(H / 4, H * 3 / 4, step):
		for tx in range(W / 8, W / 2, step):
			var b := biome(tx, ty)
			if b != WALD and b != WIESE:
				continue
			# viel Land drumherum?
			var land := 0
			for k in 16:
				var a := float(k) / 16.0 * TAU
				var q := Vector2i(tx + int(cos(a) * 260.0), ty + int(sin(a) * 260.0))
				if WALKABLE[biome(q.x, q.y)]:
					land += 1
			var score := float(land) - absf(float(ty) / H - 0.5) * 8.0 - absf(float(tx) / W - 0.3) * 6.0
			if score > best_score:
				best_score = score
				best = Vector2i(tx, ty)
	return best
