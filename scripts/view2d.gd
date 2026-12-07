# Pixel-Art-Ansicht von oben, im Stil klassischer 2D-Rollenspiele.
# Boden aus Kacheln mit weichen Übergängen (Gras, Erde, Sand, Schnee, Wasser),
# Klippen an Höhenstufen, Bäume und Figuren nach Tiefe sortiert, Licht und Tag/Nacht.
# Die Spiellogik bleibt unverändert, hier wird nur gezeichnet.
# Grafiken: freies Paket „LPC Revised“ (assets/lpc/, Nachweis in assets/lpc/CREDITS.md).
extends Node2D

const Data = preload("res://scripts/data.gd")
const Settings = preload("res://scripts/settings.gd")
const Vfx2D = preload("res://scripts/vfx2d.gd")
const HeroLook = preload("res://scripts/hero_look.gd")
const LpcLook = preload("res://scripts/lpc_look.gd")
const M := 32.0             # Pixel je Meter
const OLD := 32.0 / 18.0    # alte, selbst gemalte Bilder: so groß wie bisher
const OBJ := "lpc/obj/"


# Zeichen-Ebene, die eine Funktion der Ansicht aufruft
class Painter extends Node2D:
	var fn: Callable
	func _draw() -> void:
		fn.call(self)


var main
var cam: Camera2D
var vfx
var time_of_day := 0.3      # 0 = Mitternacht, 0.25 = Morgen, 0.5 = Mittag, 0.75 = Abend
var t := 0.0
var shake := 0.0
var frame_dt := 0.016
var gloom_cur := 0.0
var night_k := 0.0          # 0 = Tag, 1 = tiefe Nacht (für Lampen)

var ground: Node2D          # Boden-Stücke
var floor_layer: Node2D     # Hausböden, Felder
var shadow_layer: Node2D    # Schatten unter Bäumen
var fx_low: Painter         # Kampf-Anzeigen auf dem Boden
var objs: Node2D            # alles Stehende, nach Tiefe sortiert
var fx_high: Painter        # Pfeile
var canvas_mod: CanvasModulate
var screen_mat: ShaderMaterial

var tex_cache := {}
var img_cache := {}
var chunk_nodes := {}       # Vector2i -> {"ground", "root", "tall": [], "deco": [], "shadows"}
var tall := []              # [Sprite2D, Breite, Höhe] – werden durchsichtig, wenn sie den Helden verdecken
var deco_sprites := []
var lights := []            # [PointLight2D, Grundstärke, nur nachts?]
var fires := []             # Lagerfeuer-Bilder (animiert)
var bodies := {}
var herb_sprites := {}
var loots := {}
var stones := {}
var poi_chests := {}
var house_nodes := {}
var field_nodes := {}
var wall_nodes := {}
var fx_list := []
var ground_mats := []
var ground_shader: Shader
var cloud_tex: NoiseTexture2D
var soft_light: Texture2D


# ---------- Bilder laden ----------
func _load_tex(path: String) -> Texture2D:
	if ResourceLoader.exists(path):
		var r: Resource = load(path)
		if r is Texture2D:
			return r
	var abs_path := ProjectSettings.globalize_path(path)
	if FileAccess.file_exists(abs_path):
		var im := Image.load_from_file(abs_path)
		if im != null:
			return ImageTexture.create_from_image(im)
	return null


# n = "goblin" (alte Bilder) oder "lpc/obj/baum1"
func tex(n: String) -> Texture2D:
	if not tex_cache.has(n):
		tex_cache[n] = _load_tex("res://assets/%s.png" % n)
	return tex_cache[n]


func _img(n: String) -> Image:
	if not img_cache.has(n):
		var tx := tex(n)
		img_cache[n] = tx.get_image() if tx != null else null
	return img_cache[n]


# Eine Kachel (32 × 32) aus einem Kachelblatt als eigenes, kachelbares Bild
func tile_tex(sheet: String, tx: int, ty: int) -> Texture2D:
	var key := "%s@%d,%d" % [sheet, tx, ty]
	if not tex_cache.has(key):
		var im := _img(sheet)
		if im == null:
			tex_cache[key] = null
		else:
			tex_cache[key] = ImageTexture.create_from_image(im.get_region(Rect2i(tx * 32, ty * 32, 32, 32)))
	return tex_cache[key]


# ---------- Aufbau ----------
func build(m) -> void:
	main = m
	var lg := GradientTexture2D.new()
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	g.add_point(0.5, Color(1, 1, 1, 0.45))
	lg.gradient = g
	lg.fill = GradientTexture2D.FILL_RADIAL
	lg.fill_from = Vector2(0.5, 0.5)
	lg.fill_to = Vector2(1.0, 0.5)
	lg.width = 128
	lg.height = 128
	soft_light = lg
	ground = Node2D.new()
	ground.z_index = -20
	add_child(ground)
	floor_layer = Node2D.new()
	floor_layer.z_index = -16
	add_child(floor_layer)
	shadow_layer = Node2D.new()
	shadow_layer.z_index = -14
	add_child(shadow_layer)
	fx_low = Painter.new()
	fx_low.z_index = -10
	fx_low.fn = _draw_fx
	add_child(fx_low)
	objs = Node2D.new()
	objs.y_sort_enabled = true
	add_child(objs)
	fx_high = Painter.new()
	fx_high.z_index = 10
	fx_high.fn = _draw_shots
	add_child(fx_high)
	vfx = Vfx2D.new()
	vfx.v = self
	vfx.z_index = 12
	add_child(vfx)
	canvas_mod = main.darkness   # eine gemeinsame Abdunklung für Tag und Nacht
	_screen_overlay()
	ground_shader = Shader.new()
	ground_shader.code = GROUND_SHADER
	cam = Camera2D.new()
	add_child(cam)
	cam.position = main.player.position
	cam.make_current()
	_props()
	_village()
	_waystones()
	main.world.chunk_loaded.connect(_on_chunk_loaded)
	main.world.chunk_unloaded.connect(_on_chunk_unloaded)
	for k in main.world.chunks:
		_on_chunk_loaded(k, main.world.chunks[k])
	apply_light()


func _set_visible_all(on: bool) -> void:
	visible = on
	var cl: CanvasLayer = get_node_or_null("Bildschirm")
	if cl != null:
		cl.visible = on


# Leichter Rand-Schatten und Nebel über dem ganzen Bild (unter der Anzeige)
func _screen_overlay() -> void:
	var cl := CanvasLayer.new()
	cl.name = "Bildschirm"
	cl.layer = 1
	add_child(cl)
	var r := ColorRect.new()
	r.set_anchors_preset(Control.PRESET_FULL_RECT)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	screen_mat = ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = """
shader_type canvas_item;
uniform float vignette = 0.35;
uniform float fog = 0.0;
uniform vec3 fog_col = vec3(0.5, 0.6, 0.55);
uniform vec2 drift = vec2(0.0);
uniform sampler2D noise : filter_linear, repeat_enable;
void fragment() {
	vec2 d = UV - 0.5;
	float v = smoothstep(0.35, 0.85, length(d * vec2(1.0, 0.8))) * vignette;
	float n = texture(noise, UV * vec2(1.6, 0.9) + drift).r;
	float f = fog * smoothstep(0.35, 0.8, n);
	COLOR = vec4(mix(vec3(0.0), fog_col, f / max(0.001, f + v)), clamp(v + f, 0.0, 0.85));
}
"""
	screen_mat.shader = sh
	screen_mat.set_shader_parameter("noise", _cloud_tex())
	r.material = screen_mat
	cl.add_child(r)


func _cloud_tex() -> NoiseTexture2D:
	if cloud_tex == null:
		cloud_tex = NoiseTexture2D.new()
		cloud_tex.width = 256
		cloud_tex.height = 256
		cloud_tex.seamless = true
		var n := FastNoiseLite.new()
		n.frequency = 0.012
		n.fractal_octaves = 4
		cloud_tex.noise = n
	return cloud_tex


# ---------- Boden ----------
# Material je Landschaft (Zahl = Rang: höhere liegen über niedrigeren)
enum {M_TIEF, M_WASSER, M_EIS, M_SAND, M_WUESTE, M_ERDE, M_HERBST, M_SOMMER, M_FRUEH, M_SCHNEE}
# Landschaft -> Boden-Material
const BIOME_MAT := [M_TIEF, M_WASSER, M_SAND, M_FRUEH, M_SOMMER, M_SOMMER, M_SOMMER, M_HERBST, M_WUESTE,
	M_SOMMER, M_SOMMER, M_HERBST, M_SCHNEE, M_ERDE, M_SCHNEE, M_EIS, M_WASSER]
# Landschaft -> Farbstich (dunkler Wald düster, Dschungel satt, Tundra fahl)
const BIOME_TINT := [Color(0.8, 0.85, 1.0), Color(0.95, 1.0, 1.0), Color(1, 1, 1), Color(1, 1, 1), Color(0.9, 0.97, 0.92),
	Color(0.6, 0.72, 0.68), Color(0.72, 0.8, 0.62), Color(1.0, 0.97, 0.9), Color(1.03, 1.0, 0.95), Color(0.88, 1.06, 0.82),
	Color(0.78, 0.9, 0.9), Color(0.85, 0.85, 0.82), Color(1, 1, 1), Color(0.86, 0.82, 0.8), Color(0.95, 0.97, 1.03),
	Color(1, 1, 1), Color(1, 1, 1)]

const GROUND_SHADER := """
shader_type canvas_item;
uniform sampler2D s0 : filter_nearest, repeat_disable;   // Frühling
uniform sampler2D s1 : filter_nearest, repeat_disable;   // Sommer (Wasser, Sand, Erde)
uniform sampler2D s2 : filter_nearest, repeat_disable;   // Herbst
uniform sampler2D s3 : filter_nearest, repeat_disable;   // Winter (Schnee)
uniform sampler2D s4 : filter_nearest, repeat_disable;   // Eis
uniform sampler2D cliff : filter_nearest, repeat_disable;
uniform sampler2D cliff_w : filter_nearest, repeat_disable;
uniform sampler2D corners : filter_nearest, repeat_disable;  // 65 x 65 Ecken (Material)
uniform sampler2D levels : filter_nearest, repeat_disable;   // 66 x 67 Felder (Höhenstufe)
uniform sampler2D tint : filter_linear, repeat_disable;      // 34 x 34
uniform sampler2D cloud_noise : filter_linear, repeat_enable;
uniform vec2 origin;
uniform float cloud_amt = 0.3;
const vec2 SHEET = vec2(512.0, 832.0);
const vec2 CLIFF = vec2(512.0, 448.0);

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

vec4 sh(int s, vec2 tile, vec2 t) {
	vec2 uv = (tile * 32.0 + clamp(t, vec2(0.0), vec2(31.99))) / SHEET;
	if (s == 0) return textureLod(s0, uv, 0.0);
	if (s == 2) return textureLod(s2, uv, 0.0);
	if (s == 3) return textureLod(s3, uv, 0.0);
	if (s == 4) return textureLod(s4, uv, 0.0);
	return textureLod(s1, uv, 0.0);
}
int sheet_of(int m) {
	if (m == 2) return 4;
	if (m == 6) return 2;
	if (m == 8) return 0;
	if (m == 9) return 3;
	return 1;
}
bool grassy(int m) { return m >= 6; }
int mat_at(ivec2 c) { return int(texelFetch(corners, c, 0).r * 255.0 + 0.5); }
int lvl_at(ivec2 c) { return int(texelFetch(levels, c + ivec2(1, 2), 0).r * 255.0 + 0.5); }

vec4 fill(int m, float h, vec2 t) {
	if (m == 0) return sh(1, vec2(1.0, 24.0), t);
	if (m == 1) {
		if (h < 0.7) return sh(1, vec2(1.0, 11.0), t);
		float v = floor((h - 0.7) / 0.3 * 4.0);
		return sh(1, vec2(12.0 + v, 16.0 + step(0.5, fract(h * 13.0))), t);
	}
	if (m == 2) return sh(4, vec2(1.0, 11.0), t);
	if (m == 3) return sh(1, vec2(3.0 + floor(h * 3.0), 5.0), t);
	if (m == 4) return sh(1, vec2(3.0 + floor(h * 3.0), 6.0), t);
	if (m == 5) { float v5 = floor(h * 6.0); return sh(1, vec2(3.0 + mod(v5, 3.0), 3.0 + floor(v5 / 3.0)), t); }
	// Gras / Schnee: halb glatt, halb mit Büscheln
	int s = sheet_of(m);
	if (h < 0.5) return sh(s, vec2(1.0, 1.0), t);
	float v = floor((h - 0.5) * 12.0);
	return sh(s, vec2(3.0 + mod(v, 3.0), 1.0 + floor(v / 3.0)), t);
}

// Übergangs-Kachel (durchsichtig) für eine Ecken-Maske: 1 = oben links, 2 = oben rechts, 4 = unten links, 8 = unten rechts
vec2 over_tile(int mask) {
	if (mask == 8) return vec2(0.0, 0.0);
	if (mask == 12) return vec2(1.0, 0.0);
	if (mask == 4) return vec2(2.0, 0.0);
	if (mask == 10) return vec2(0.0, 1.0);
	if (mask == 5) return vec2(2.0, 1.0);
	if (mask == 2) return vec2(0.0, 2.0);
	if (mask == 3) return vec2(1.0, 2.0);
	if (mask == 1) return vec2(2.0, 2.0);
	if (mask == 7) return vec2(0.0, 6.0);
	if (mask == 11) return vec2(1.0, 6.0);
	if (mask == 13) return vec2(0.0, 7.0);
	if (mask == 14) return vec2(1.0, 7.0);
	return vec2(1.0, 1.0);
}
vec4 over_px(int s, int mask, vec2 t) {
	if (mask == 6) { vec4 a = sh(s, over_tile(2), t); vec4 b = sh(s, over_tile(4), t); return a.a > 0.0 ? a : b; }
	if (mask == 9) { vec4 a = sh(s, over_tile(1), t); vec4 b = sh(s, over_tile(8), t); return a.a > 0.0 ? a : b; }
	return sh(s, over_tile(mask), t);
}
// Ufer-Kachel (Land um Wasser): Ring mit Loch + kleine Inseln
vec2 ring_tile(int mask, vec2 R, vec2 I) {
	if (mask == 6) mask = 7;
	if (mask == 9) mask = 13;
	if (mask == 7) return R;
	if (mask == 3) return R + vec2(1.0, 0.0);
	if (mask == 11) return R + vec2(2.0, 0.0);
	if (mask == 5) return R + vec2(0.0, 1.0);
	if (mask == 10) return R + vec2(2.0, 1.0);
	if (mask == 13) return R + vec2(0.0, 2.0);
	if (mask == 12) return R + vec2(1.0, 2.0);
	if (mask == 14) return R + vec2(2.0, 2.0);
	if (mask == 8) return I;
	if (mask == 4) return I + vec2(1.0, 0.0);
	if (mask == 2) return I + vec2(0.0, 1.0);
	return I + vec2(1.0, 1.0);
}

vec4 layer(int m, int prev, int mask, float h, vec2 t) {
	if (mask == 15) return fill(m, h, t);
	if (prev <= 1 && m != 2) {
		// Ufer: Land über Wasser (oder flaches über tiefem Wasser)
		int s = 1;
		vec2 R = vec2(9.0, 10.0);
		vec2 I = vec2(6.0, 13.0);
		if (prev == 0 && m == 1) { R = vec2(5.0, 23.0); I = vec2(8.0, 23.0); }
		else if (m == 3) { R = vec2(10.0, 20.0); I = vec2(13.0, 20.0); }
		else if (grassy(m)) { s = sheet_of(m); R = vec2(3.0, 10.0); I = vec2(0.0, 13.0); }
		return sh(s, ring_tile(mask, R, I), t);
	}
	if (grassy(m)) return over_px(sheet_of(m), mask, t);
	// Sand, Erde, Eis: Form der Gras-Kante, Farbe des Materials
	vec4 a = over_px(1, mask, t);
	return vec4(fill(m, h, t).rgb, a.a);
}

void fragment() {
	vec2 lp = UV * 2048.0;
	vec2 wp = origin + lp;
	ivec2 cell = ivec2(floor(lp / 32.0));
	vec2 t = mod(lp, 32.0);
	int a = mat_at(cell);
	int b = mat_at(cell + ivec2(1, 0));
	int c = mat_at(cell + ivec2(0, 1));
	int d = mat_at(cell + ivec2(1, 1));
	float h = hash(floor(wp / 32.0));
	int lo = min(min(a, b), min(c, d));
	vec3 col = fill(lo, h, t).rgb;
	int prev = lo;
	for (int it = 0; it < 3; it++) {
		int m = 99;
		if (a > prev) m = min(m, a);
		if (b > prev) m = min(m, b);
		if (c > prev) m = min(m, c);
		if (d > prev) m = min(m, d);
		if (m == 99) break;
		int mask = (a >= m ? 1 : 0) + (b >= m ? 2 : 0) + (c >= m ? 4 : 0) + (d >= m ? 8 : 0);
		vec4 px = layer(m, prev, mask, h, t);
		col = mix(col, px.rgb, px.a);
		prev = m;
	}
	// Klippen: wo der Boden nach Süden eine Stufe abfällt, sieht man eine Felskante
	int l0 = lvl_at(cell);
	int l1 = lvl_at(cell - ivec2(0, 1));
	int row = -1;
	int up = mat_at(cell - ivec2(0, 1));
	int up2 = mat_at(cell + ivec2(1, -1));
	bool wet = lo <= 2 || up <= 2 || up2 <= 2;
	const float FACE = 22.0;
	// nur längere Kanten als Wand zeigen, kurze Treppenstufen nur als weicher Schatten
	int run = 1;
	if (l1 > l0) {
		for (int k = 1; k <= 2; k++) { if (lvl_at(cell + ivec2(k, -1)) > lvl_at(cell + ivec2(k, 0))) run++; else break; }
		for (int k = 1; k <= 2; k++) { if (lvl_at(cell - ivec2(k, 1)) > lvl_at(cell - ivec2(k, 0))) run++; else break; }
	}
	if (l1 > l0 && !wet && run < 3 && t.y < 10.0) col *= mix(0.8, 1.0, t.y / 10.0);
	if (l1 > l0 && !wet && run >= 3) {
		row = 0;
		bool snow = up == 9 || a == 9;
		if (t.y < FACE) {
			vec2 ft = vec2(5.0 + mod(float(cell.x), 2.0), 3.0);
			vec2 cuv = (ft * 32.0 + vec2(t.x, t.y + 6.0)) / CLIFF;
			vec3 face = snow ? textureLod(cliff_w, cuv, 0.0).rgb : textureLod(cliff, cuv, 0.0).rgb;
			// Enden der Wand: abgerundet und dunkler
			bool open_l = lvl_at(cell - ivec2(1, 1)) <= l0;
			bool open_r = lvl_at(cell + ivec2(1, -1)) <= l0;
			float edge = 1.0;
			if (open_l && t.x < 5.0) edge = 0.7;
			if (open_r && t.x > 27.0) edge = 0.7;
			bool cut = (open_l && t.x + t.y * 0.35 < 4.0) || (open_r && (32.0 - t.x) + t.y * 0.35 < 4.0);
			if (!cut) col = face * edge * (0.85 + 0.15 * (1.0 - t.y / FACE));
			if (t.y < 7.0) {
				// Kante der oberen Ebene hängt über die Wand
				int us = grassy(up) ? sheet_of(up) : 1;
				vec4 fr = sh(us, vec2(1.0, 2.0), vec2(t.x, t.y + 10.0));
				vec3 fc = grassy(up) ? fr.rgb : fill(up, h, t).rgb * (0.7 + 0.3 * fr.g / max(0.01, fr.g + 0.1));
				col = mix(col, fc, fr.a);
			}
		} else if (t.y < FACE + 9.0) {
			col *= mix(0.62, 1.0, (t.y - FACE) / 9.0);   // Schatten unter der Wand
		}
	}
	// seitliche Kanten von Hochflächen leicht abdunkeln
	if (!wet) {
		if (lvl_at(cell + ivec2(1, 0)) < l0 && t.x > 28.0) col *= 0.82;
		if (lvl_at(cell - ivec2(1, 0)) < l0 && t.x < 4.0) col *= 0.82;
		if (lvl_at(cell + ivec2(0, 1)) < l0 && t.y > 29.0) col *= 0.85;
	}
	// Farbstich der Landschaft
	col *= texture(tint, (lp / 64.0 + 1.0) / 34.0).rgb;
	// Glitzern auf dem Wasser
	if (lo <= 1 && row < 0) {
		float sp = hash(floor(wp / 3.0) + floor(TIME * 1.5));
		col += vec3(0.08, 0.1, 0.1) * step(0.996, sp);
	}
	// ziehende Wolkenschatten
	vec2 cuv2 = wp / 7000.0 + vec2(TIME * 0.006, TIME * 0.0025);
	float cl = texture(cloud_noise, cuv2).r;
	col *= 1.0 - cloud_amt * smoothstep(0.52, 0.68, cl);
	COLOR = vec4(col, 1.0);
}
"""


func _level_of(h: float) -> int:
	return clampi(int(roundf((h - 0.12) / 1.15)) + 20, 0, 255)


func _on_chunk_loaded(k: Vector2i, data: Dictionary) -> void:
	if chunk_nodes.has(k):
		_on_chunk_unloaded(k)
	var w = main.world
	var WG = w.WorldGen
	var o: Vector2 = Vector2(k) * w.CHUNK_PX
	var bio: PackedByteArray = data["biomes"]
	# Ecken: Material mit etwas Zufall, damit Ränder natürlich wirken
	var cimg := Image.create(65, 65, false, Image.FORMAT_R8)
	var gx0: int = int(o.x / 32.0)
	var gy0: int = int(o.y / 32.0)
	for j in 65:
		for i in 65:
			var hx: float = _h2(gx0 + i, gy0 + j)
			var hy: float = _h2(gy0 + j + 711, gx0 + i - 93)
			var tx: int = clampi(int(floorf((i * 32.0 + (hx - 0.5) * 44.0) / 64.0)) + 1, 0, 33)
			var ty: int = clampi(int(floorf((j * 32.0 + (hy - 0.5) * 44.0) / 64.0)) + 1, 0, 33)
			var b: int = bio[ty * 34 + tx]
			var mt: int = BIOME_MAT[b]
			if b == WG.SUMPF:
				mt = M_WASSER if _h2(gx0 + i + 5, gy0 + j * 3) < 0.32 else M_SOMMER
			cimg.set_pixel(i, j, Color8(mt, 0, 0))
	# Höhenstufen je Feld (32 px), mit Rand für die Klippen
	var limg := Image.create(66, 67, false, Image.FORMAT_R8)
	for j in 67:
		for i in 66:
			var p: Vector2 = o + Vector2((i - 1) * 32.0 + 16.0, (j - 2) * 32.0 + 16.0)
			limg.set_pixel(i, j, Color8(_level_of(w.height_at(p)), 0, 0))
	var timg := Image.create(34, 34, false, Image.FORMAT_RGB8)
	for j in 34:
		for i in 34:
			timg.set_pixel(i, j, BIOME_TINT[bio[j * 34 + i]])
	var mat := ShaderMaterial.new()
	mat.shader = ground_shader
	mat.set_shader_parameter("s0", tex("lpc/boden/terrain_spring"))
	mat.set_shader_parameter("s1", tex("lpc/boden/terrain_summer"))
	mat.set_shader_parameter("s2", tex("lpc/boden/terrain_autumn"))
	mat.set_shader_parameter("s3", tex("lpc/boden/terrain_winter"))
	mat.set_shader_parameter("s4", tex("lpc/boden/terrain_winter_ice"))
	mat.set_shader_parameter("cliff", tex("lpc/boden/cliff_summer"))
	mat.set_shader_parameter("cliff_w", tex("lpc/boden/cliff_winter"))
	mat.set_shader_parameter("corners", ImageTexture.create_from_image(cimg))
	mat.set_shader_parameter("levels", ImageTexture.create_from_image(limg))
	mat.set_shader_parameter("tint", ImageTexture.create_from_image(timg))
	mat.set_shader_parameter("cloud_noise", _cloud_tex())
	mat.set_shader_parameter("origin", o)
	ground_mats.append(mat)
	var gr := ColorRect.new()
	gr.position = o
	gr.size = Vector2(w.CHUNK_PX, w.CHUNK_PX)
	gr.material = mat
	gr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ground.add_child(gr)
	# Pflanzen, Felsen, Orte
	var root := Node2D.new()
	root.y_sort_enabled = true
	objs.add_child(root)
	var sroot := Node2D.new()
	shadow_layer.add_child(sroot)
	var tl := []
	var dl := []
	var deco_on: bool = int(Settings.values.get("quality", 2)) >= 1
	for pr in data["props"]:
		var p: Vector2 = pr[0]
		var kind: String = pr[1]
		var rnd: float = pr[3]
		var lx: int = clampi(int((p.x - o.x) / 64.0) + 1, 0, 33)
		var ly: int = clampi(int((p.y - o.y) / 64.0) + 1, 0, 33)
		var bb: int = bio[ly * 34 + lx]
		var season := ""
		if bb == WG.STEPPE or bb == WG.TUNDRA:
			season = "herbst_"
		elif bb == WG.SCHNEE or bb == WG.TAIGA or bb == WG.GIPFEL or bb == WG.EIS:
			season = "winter_"
		var n := ""
		var sc := 1.0
		var tint := Color(1, 1, 1)
		var is_tall := true
		var shadow := true
		match kind:
			"tree":
				n = "tanne%d" % (1 + int(rnd * 4.0)) if rnd < 0.6 else "baum%d" % (1 + int(fmod(rnd * 17.0, 6.0)))
				if season == "herbst_" and not n.begins_with("tanne"):
					n = "herbst_" + n
				elif season == "winter_":
					n = "winter_tanne%d" % (1 + int(rnd * 4.0))
			"oak":
				n = season.replace("winter_", "") + "baum%d" % (1 + int(rnd * 6.0))
			"darktree":
				n = "baum%d" % (7 + int(rnd * 3.0)) if rnd < 0.55 else "tanne%d" % (1 + int(fmod(rnd * 11.0, 4.0)))
				tint = Color(0.78, 0.86, 0.84)
				sc = 1.05 + rnd * 0.2
			"swamptree":
				n = "kahl"
				tint = Color(0.72, 0.8, 0.66)
			"deadtree":
				n = "winter_kahl" if season == "winter_" else "kahl"
			"jungletree":
				n = "baum%d" % (3 if rnd < 0.5 else 4)
				tint = Color(0.86, 1.05, 0.84)
				sc = 1.1 + rnd * 0.2
			"snowtree":
				n = "winter_tanne%d" % (1 + int(rnd * 4.0))
			"cactus":
				n = "@cactus"
				sc = OLD * 0.85
			"rock", "snowrock":
				var r: float = pr[2]
				var fam := "fels_"
				if bb == WG.WUESTE or bb == WG.STRAND or bb == WG.STEPPE:
					fam = "sandfels_"
				elif bb == WG.GEBIRGE or bb == WG.GIPFEL or bb == WG.SCHNEE or bb == WG.TUNDRA:
					fam = "grfels_"
				n = fam + ("klein" if r < 9.0 else ("flach" if r < 12.0 else ("breit" if r < 15.0 else "hoch")))
				if kind == "snowrock":
					tint = Color(0.92, 0.96, 1.05)
				is_tall = false
				shadow = false
			"bush":
				n = (season + "busch%d" % int(rnd * 2.0)) if season != "" else ("beerenbusch" if rnd < 0.15 else "busch%d" % int(rnd * 4.0))
				is_tall = false
				shadow = false
			"grass":
				n = (season + "gras%d" % int(rnd * 2.0)) if season != "" else ("gras%d" % int(rnd * 3.0) if rnd < 0.7 else "klee")
				is_tall = false
				shadow = false
			"reed":
				n = "schilf%d" % int(rnd * 3.0)
				is_tall = false
				shadow = false
			"bones":
				n = "knochen"
				is_tall = false
				shadow = false
		if n == "":
			continue
		var tn: String = n.substr(1) if n.begins_with("@") else OBJ + n
		var sp := spr(tn, p, sc, root)
		if sp == null:
			continue
		sp.modulate = tint
		if fmod(rnd * 31.0, 1.0) < 0.5 and not n.begins_with("@"):
			sp.flip_h = true
		if shadow:
			_shadow(p, sc * (0.9 if n.contains("tanne") else 1.1), sroot)
		if is_tall:
			var tx2: Texture2D = sp.texture
			tl.append(sp)
			tall.append([sp, tx2.get_width() * sc, tx2.get_height() * sc])
		if kind == "grass" or kind == "reed":
			sp.visible = deco_on
			deco_sprites.append(sp)
			dl.append(sp)
	for pi in data.get("pois", []):
		_build_poi(pi, root, sroot, tl)
	chunk_nodes[k] = {"ground": gr, "root": root, "shadows": sroot, "tall": tl, "deco": dl, "mat": mat}


func _h2(x: int, y: int) -> float:
	var h: int = (x * 73856093) ^ (y * 19349663)
	h = (h ^ (h >> 13)) * 1274126177
	return float((h >> 8) & 0xFFFF) / 65535.0


func _on_chunk_unloaded(k: Vector2i) -> void:
	if not chunk_nodes.has(k):
		return
	var cn: Dictionary = chunk_nodes[k]
	for sp in cn["tall"]:
		for i in range(tall.size() - 1, -1, -1):
			if tall[i][0] == sp:
				tall.remove_at(i)
				break
	for sp in cn["deco"]:
		deco_sprites.erase(sp)
	for i in range(lights.size() - 1, -1, -1):
		var l: PointLight2D = lights[i][0]
		if (cn["root"] as Node).is_ancestor_of(l):
			lights.remove_at(i)
	for i in range(fires.size() - 1, -1, -1):
		if (cn["root"] as Node).is_ancestor_of(fires[i]):
			fires.remove_at(i)
	ground_mats.erase(cn["mat"])
	(cn["ground"] as Node).queue_free()
	(cn["root"] as Node).queue_free()
	(cn["shadows"] as Node).queue_free()
	chunk_nodes.erase(k)


# Stehendes Bild: Füße auf dem Boden bei pos
func spr(n: String, pos: Vector2, scale: float = 1.0, parent: Node = null, frames: int = 1) -> Sprite2D:
	var tx := tex(n)
	if tx == null:
		return null
	var s := Sprite2D.new()
	s.texture = tx
	s.hframes = frames
	s.centered = false
	s.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var fw: float = tx.get_width() / float(frames)
	s.offset = Vector2(-roundf(fw / 2.0), -tx.get_height() + (3 if n.begins_with(OBJ) else 0))
	s.scale = Vector2(scale, scale)
	s.position = pos
	if parent != null:
		parent.add_child(s)
	else:
		objs.add_child(s)
	return s


func _shadow(pos: Vector2, sc: float, parent: Node) -> void:
	var tx := tex(OBJ + "schatten")
	if tx == null:
		return
	var s := Sprite2D.new()
	s.texture = tx
	s.position = pos + Vector2(0, -2)
	s.scale = Vector2(sc, sc)
	s.modulate = Color(1, 1, 1, 0.32)
	parent.add_child(s)


func _light(pos: Vector2, col: Color, radius: float, energy: float, night_only: bool, parent: Node = null) -> PointLight2D:
	var l := PointLight2D.new()
	l.texture = soft_light
	l.color = col
	l.texture_scale = radius / 64.0
	l.energy = energy
	l.position = pos
	if parent != null:
		parent.add_child(l)
	else:
		add_child(l)
	lights.append([l, energy, night_only])
	return l


func _fire(pos: Vector2, parent: Node, big: bool = true) -> void:
	var f := spr(OBJ + "feuer0", pos + Vector2(0, 6), 1.3 if big else 1.1, parent)
	if f != null:
		fires.append(f)
	_light(pos + Vector2(0, -10), Color(1, 0.6, 0.25), 190.0 if big else 150.0, 0.9, false, parent)


func _build_poi(pi: Dictionary, root: Node, sroot: Node, tl: Array) -> void:
	var c: Vector2 = pi["pos"]
	var id: String = pi["id"]
	match str(pi["kind"]):
		"ruine":
			for q in pi["pillars"]:
				var sp := spr("pillar", q, OLD * 1.25, root)
				if sp != null:
					sp.modulate = Color(0.85, 0.85, 0.8)
					tl.append(sp)
					tall.append([sp, 32.0, 78.0])
			for i in 5:
				spr(OBJ + ("knochen" if i % 2 == 0 else "grfels_klein"), c + Vector2.RIGHT.rotated(i * 1.3) * 70.0, 1.0, root)
			poi_chests[id] = spr(OBJ + "truhe", c, 1.0, root)
		"lager":
			for i in 3:
				var tp := c + Vector2.RIGHT.rotated(i * 2.09 - 1.57) * 130.0
				var ts := spr("tent", tp, OLD * 1.4, root)
				if ts != null:
					tl.append(ts)
					tall.append([ts, 80.0, 60.0])
			_fire(c, root)
			for i in 3:
				spr(OBJ + ("kiste" if i != 1 else "fass"), c + Vector2(-70 + i * 30, 70), 1.0, root)
			poi_chests[id] = spr(OBJ + "truhe", c + Vector2(0, 40), 1.0, root)
		"schrein":
			spr(OBJ + "steinplatte", c + Vector2(0, 10), 1.0, root)
			var sp2 := spr("shrine", c, OLD * 1.35, root)
			if sp2 != null:
				var g := spr("shrine_glow", c, OLD * 1.35, root)
				if g != null:
					g.material = _add_mat()
					g.z_index = 1
			_light(c + Vector2(0, -40), Color(1, 0.85, 0.5), 220.0, 0.9, false, root)
		"truhe":
			spr(OBJ + "knochen", c + Vector2(-40, 18), 1.0, root)
			spr(OBJ + "fels_flach", c + Vector2(36, -12), 1.0, root)
			poi_chests[id] = spr(OBJ + "truhe", c, 1.0, root)


var _addm: CanvasItemMaterial
func _add_mat() -> CanvasItemMaterial:
	if _addm == null:
		_addm = CanvasItemMaterial.new()
		_addm.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	return _addm


func _sync_pois() -> void:
	for id in poi_chests.keys():
		var sp = poi_chests[id]
		if sp == null or not is_instance_valid(sp):
			poi_chests.erase(id)
			continue
		(sp as Sprite2D).texture = tex(OBJ + ("truhe_offen" if main.world.poi_done.has(id) else "truhe"))


# ---------- Dorf ----------
func _props() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	var w = main.world
	for o in w.obstacles:
		var p: Vector2 = o[0]
		if o[2] == "tree":
			var n := "tanne%d" % rng.randi_range(1, 4) if rng.randf() < 0.5 else "baum%d" % rng.randi_range(1, 6)
			var sp := spr(OBJ + n, p, 1.0)
			if sp != null:
				_shadow(p, 1.0, shadow_layer)
				tall.append([sp, sp.texture.get_width() * 1.0, sp.texture.get_height() * 1.0])
	for b in w.bushes:
		spr(OBJ + "beerenbusch", b, 1.3)
	# Steinbruch: große Felsen, Erzadern leuchten rötlich
	for i in w.mine_spots.size():
		var mp: Vector2 = w.mine_spots[i]
		spr(OBJ + ("fels_gross" if i % 2 == 0 else "fels_hoch"), mp, 1.2)
		_shadow(mp, 0.8, shadow_layer)
		var ore := spr(OBJ + "fels_kiesel", mp + Vector2(22, 12), 1.0)
		if ore != null:
			ore.modulate = Color(1.35, 0.75, 0.45)
		spr(OBJ + "fels_klein", mp + Vector2(-26, 14), 1.0)
	for i in w.herb_spots.size():
		var hp: Vector2 = w.herb_spots[i]
		spr(OBJ + ("farn" if i % 2 == 0 else "blattpflanze%d" % (i % 3)), hp, 1.0)
		spr(OBJ + "klee", hp + Vector2(16, 6), 1.0)
	spr("alchemy", w.stations["alchemie"], OLD * 1.2)
	spr("anvil", w.stations["schmieden"], OLD * 1.2)
	for i in 18:
		var a := float(i) / 18.0 * TAU
		var pp: Vector2 = w.dragon_pos + Vector2.RIGHT.rotated(a) * 330.0
		var ps := spr("pillar", pp, OLD * 1.1)
		if ps != null:
			tall.append([ps, 32.0, 70.0])


func _village() -> void:
	var w = main.world
	for i in 3:
		spr(OBJ + ("fass" if i == 1 else "kiste"), w.storage_pos + Vector2(-26 + i * 26, (i % 2) * 8), 1.0)
	spr(OBJ + "heu", w.storage_pos + Vector2(60, 10), 1.0)
	for off in [Vector2(-150, -90), Vector2(160, 90), Vector2(-60, 170)]:
		var lp: Vector2 = w.camp_pos + off
		spr(OBJ + "laterne", lp, 1.0)
		_light(lp + Vector2(0, -60), Color(1, 0.78, 0.45), 130.0, 0.7, true)
	spr("sign", w.camp_pos + Vector2(330, 110), OLD)
	for i in 2:
		spr(OBJ + "zaun", w.camp_pos + Vector2(-330 + i * 96, 230), 1.0)
	spr(OBJ + "feuerholz", w.camp_pos + Vector2(0, 4), 1.2)
	_fire(w.camp_pos, objs)


func _waystones() -> void:
	for wsn in main.world.waystones:
		var s := spr("waystone", wsn.position, OLD * 1.2)
		var g := spr("waystone_on_glow", wsn.position, OLD * 1.2)
		if g != null:
			g.material = _add_mat()
			g.z_index = 1
		var l := _light(wsn.position + Vector2(0, -40), Color(0.45, 0.7, 1.0), 170.0, 0.8, false)
		stones[wsn.id] = {"spr": s, "glow": g, "light": l}


const HOUSES := ["haus_b", "haus_a"]
const BLANKETS := [Color(0.55, 0.15, 0.18), Color(0.2, 0.35, 0.6), Color(0.3, 0.5, 0.25), Color(0.6, 0.45, 0.2)]


func _build_house(i: int, h: Dictionary) -> Dictionary:
	var r: Rect2 = h["rect"]
	var node := {"state": "", "alpha": 1.0}
	var inner := Painter.new()
	inner.fn = func(cv: Node2D) -> void: _draw_house_inner(cv, i)
	floor_layer.add_child(inner)
	node["inner"] = inner
	if not h["built"]:
		node["state"] = "bau"
		var site := Painter.new()
		site.position = Vector2(r.get_center().x, r.end.y)
		site.fn = func(cv: Node2D) -> void: _draw_site(cv, i)
		objs.add_child(site)
		node["site"] = site
		return node
	node["state"] = "fertig"
	var kind: String = str(h.get("kind", "haus"))
	var n: String = HOUSES[i % HOUSES.size()] if kind == "haus" else "haus_c"
	var hs := spr(OBJ + n, Vector2(r.get_center().x, r.end.y + 10.0), 1.0)
	node["spr"] = hs
	if kind != "haus":
		node["extra"] = _workshop_deco(kind, Vector2(r.get_center().x, r.end.y + 10.0), r.size.x)
	var l := _light(Vector2(r.get_center().x, r.end.y - 20.0), Color(1, 0.62, 0.3), 120.0, 0.6, true)
	node["light"] = l
	return node


# Werkstatt: Schild mit Namen und passende Dinge vor der Tür
func _workshop_deco(kind: String, base: Vector2, w: float) -> Node2D:
	var root := Node2D.new()
	root.y_sort_enabled = true
	objs.add_child(root)
	var right := base + Vector2(w * 0.5 + 14.0, 0)
	match kind:
		"schmiede":
			spr("anvil", right + Vector2(0, 4), OLD * 1.0, root)
			spr(OBJ + "feuerholz", right + Vector2(30, 2), 1.0, root)
		"gerberei":
			spr(OBJ + "fass", right, 1.0, root)
			spr(OBJ + "heu", right + Vector2(34, 2), 1.0, root)
		"gasthaus":
			spr(OBJ + "fass", right, 1.0, root)
			spr(OBJ + "fass", right + Vector2(24, 6), 1.0, root)
			spr(OBJ + "laterne", base + Vector2(-w * 0.5 - 12.0, 2), 1.0, root)
		"training":
			for k in 3:
				spr(OBJ + "zaunpfahl", right + Vector2(k * 22, 4), 1.0, root)
			spr(OBJ + "heu", right + Vector2(30, -14), 1.0, root)
		"laden":
			spr(OBJ + "kiste", right, 1.0, root)
			spr(OBJ + "kiste", right + Vector2(26, 4), 1.0, root)
			spr(OBJ + "fass", right + Vector2(10, -18), 1.0, root)
	var sign := Painter.new()
	sign.position = base + Vector2(0, -4)
	sign.z_index = 2
	var label: String = Data.BUILD_NAMES[kind]
	sign.fn = func(cv: Node2D) -> void:
		var font := ThemeDB.fallback_font
		var tw: float = font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
		var rr := Rect2(Vector2(-tw / 2.0 - 6.0, -16.0), Vector2(tw + 12.0, 16.0))
		cv.draw_rect(rr, Color(0.25, 0.16, 0.09, 0.95))
		cv.draw_rect(rr, Color(0.75, 0.6, 0.3), false, 1.0)
		cv.draw_string(font, Vector2(-tw / 2.0, -4.0), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(1, 0.92, 0.7))
	root.add_child(sign)
	return root


# Wege: von jeder Tür zum Lagerfeuer (erst gerade nach unten/oben, dann quer)
var path_painter: Painter
var path_count := -1


func _draw_paths(cv: Node2D) -> void:
	var st = main.settlement
	if st == null:
		return
	var camp: Vector2 = main.world.camp_pos
	var segs: Array = []
	for i in st.houses.size():
		if not st.houses[i]["built"]:
			continue
		var door: Vector2 = st.door_out(i)
		var corner := Vector2(door.x, camp.y + (12.0 if door.y > camp.y else -12.0))
		segs.append([door + Vector2(0, -10), corner])
		segs.append([corner, camp])
	segs.append([main.world.storage_pos, camp])
	for sg in segs:
		cv.draw_line(sg[0], sg[1], Color(0.42, 0.32, 0.2, 0.55), 26.0)
	for sg in segs:
		cv.draw_line(sg[0], sg[1], Color(0.62, 0.5, 0.34, 0.85), 18.0)
	for sg in segs:
		cv.draw_circle(sg[1], 13.0, Color(0.62, 0.5, 0.34, 0.85))
	cv.draw_circle(camp, 70.0, Color(0.6, 0.48, 0.33, 0.7))


# Boden und Betten im Haus (sichtbar, wenn das Dach ausgeblendet ist)
func _draw_house_inner(cv: Node2D, i: int) -> void:
	var st = main.settlement
	if st == null or i >= st.houses.size():
		return
	var h: Dictionary = st.houses[i]
	var r: Rect2 = h["rect"]
	var fl := tex("t_plank")
	if fl != null:
		cv.draw_texture_rect(fl, r, true, Color(0.78, 0.66, 0.55))
	else:
		cv.draw_rect(r, Color(0.45, 0.32, 0.22))
	if not h["built"]:
		return
	if str(h.get("kind", "haus")) != "haus":
		cv.draw_rect(Rect2(r.get_center() + Vector2(-30, -10), Vector2(60, 24)), Color(0.42, 0.28, 0.18))
		return
	var wt: float = 10.0
	var wc := Color(0.32, 0.22, 0.16)
	cv.draw_rect(Rect2(r.position, Vector2(r.size.x, wt)), wc)
	cv.draw_rect(Rect2(r.position, Vector2(wt, r.size.y)), wc)
	cv.draw_rect(Rect2(Vector2(r.end.x - wt, r.position.y), Vector2(wt, r.size.y)), wc)
	for b in Data.HOUSE_BEDS:
		var br: Rect2 = st.bed_rect(i, b)
		cv.draw_rect(br, Color(0.45, 0.3, 0.2))
		cv.draw_rect(Rect2(br.position + Vector2(2, br.size.y * 0.35), Vector2(br.size.x - 4, br.size.y * 0.6)), BLANKETS[(i + b) % BLANKETS.size()])
		cv.draw_rect(Rect2(br.position + Vector2(3, 3), Vector2(br.size.x - 6, br.size.y * 0.22)), Color(0.9, 0.88, 0.8))
	cv.draw_rect(Rect2(r.get_center() + Vector2(-16, 6), Vector2(32, 18)), Color(0.42, 0.28, 0.18))


# Baustelle: Pfosten und Wände wachsen mit dem Fortschritt
func _draw_site(cv: Node2D, i: int) -> void:
	var st = main.settlement
	if st == null or i >= st.houses.size():
		return
	var h: Dictionary = st.houses[i]
	var r: Rect2 = h["rect"]
	var pr: float = float(h["progress"])
	var o := Vector2(-r.size.x / 2.0, 0)
	var wall_h: float = 70.0 * pr
	var pl := tex("t_plank")
	# Rückwand und Seiten
	var back := Rect2(o + Vector2(0, -r.size.y - wall_h), Vector2(r.size.x, wall_h))
	if pl != null and wall_h > 1.0:
		cv.draw_texture_rect(pl, back, true, Color(0.85, 0.72, 0.55))
	for x in [0.0, r.size.x - 8.0]:
		cv.draw_rect(Rect2(o + Vector2(x, -r.size.y - 76.0), Vector2(8, 76 + r.size.y * 0.0)), Color(0.55, 0.42, 0.28))
		cv.draw_rect(Rect2(o + Vector2(x, -82.0), Vector2(8, 82)), Color(0.55, 0.42, 0.28))
	cv.draw_rect(Rect2(o + Vector2(0, -r.size.y - 80.0), Vector2(r.size.x, 6)), Color(0.6, 0.47, 0.3))
	cv.draw_rect(Rect2(o + Vector2(0, -6), Vector2(r.size.x, 6)), Color(0.5, 0.5, 0.5))


func _sync_village(delta: float) -> void:
	var st = main.settlement
	if st == null:
		return
	var inside: int = st.house_at(main.player.position)
	var built_n := 0
	for hh in st.houses:
		if hh["built"]:
			built_n += 1
	if built_n != path_count:
		path_count = built_n
		if path_painter == null:
			path_painter = Painter.new()
			path_painter.z_index = -1
			path_painter.fn = func(cv: Node2D) -> void: _draw_paths(cv)
			floor_layer.add_child(path_painter)
			floor_layer.move_child(path_painter, 0)
		path_painter.queue_redraw()
	for i in st.houses.size():
		var h: Dictionary = st.houses[i]
		var want := "fertig" if h["built"] else "bau"
		var node: Dictionary = house_nodes.get(i, {})
		if node.is_empty() or node["state"] != want:
			if not node.is_empty():
				for key in ["spr", "site", "inner", "extra"]:
					if node.has(key) and node[key] != null:
						(node[key] as Node).queue_free()
				if node.has("light"):
					_drop_light(node["light"])
			node = _build_house(i, h)
			house_nodes[i] = node
		if want == "bau":
			(node["site"] as Node2D).queue_redraw()
			continue
		var target := 0.1 if inside == i else 1.0
		var a: float = move_toward(float(node["alpha"]), target, delta * 4.0)
		if a != float(node["alpha"]) or not node.has("init"):
			node["alpha"] = a
			node["init"] = true
			if node["spr"] != null:
				(node["spr"] as Sprite2D).modulate.a = a
			(node["inner"] as Node2D).visible = a < 0.98
			(node["inner"] as Node2D).queue_redraw()
	# Felder
	for i in st.fields.size():
		var f: Dictionary = st.fields[i]
		var fr: Rect2 = f["rect"]
		var fnode: Dictionary = field_nodes.get(i, {})
		if fnode.is_empty():
			var soil := Painter.new()
			soil.fn = func(cv: Node2D) -> void: _draw_field(cv, i)
			floor_layer.add_child(soil)
			var croot := Node2D.new()
			croot.y_sort_enabled = true
			objs.add_child(croot)
			fnode = {"soil": soil, "root": croot, "crops": [], "stage": -1, "prog": -1.0}
			field_nodes[i] = fnode
		if absf(float(fnode["prog"]) - float(f["progress"])) > 0.02:
			fnode["prog"] = float(f["progress"])
			(fnode["soil"] as Node2D).queue_redraw()
		var stage: int = -1
		if f["built"]:
			var g: float = f["growth"]
			stage = 2 if g >= 1.0 else (1 if g >= 0.4 else 0)
		if stage != int(fnode["stage"]):
			fnode["stage"] = stage
			for sp in fnode["crops"]:
				(sp as Node).queue_free()
			fnode["crops"] = []
			(fnode["soil"] as Node2D).queue_redraw()
			if stage >= 0:
				var y := fr.position.y + 18.0
				while y < fr.end.y - 2.0:
					var x := fr.position.x + 12.0
					while x < fr.end.x - 8.0:
						var cs := spr("crop%d" % stage, Vector2(x, y), OLD * 0.9, fnode["root"])
						if cs != null:
							fnode["crops"].append(cs)
						x += 20.0
					y += 22.0
	# Palisade
	for i in st.wall.size():
		var wd: Dictionary = st.wall[i]
		var a2: Vector2 = wd["a"]
		var b2: Vector2 = wd["b"]
		var total: int = maxi(1, int(a2.distance_to(b2) / 18.0))
		var cnt: int = total if wd["built"] else int(total * float(wd["progress"]))
		var wn: Dictionary = wall_nodes.get(i, {})
		if wn.is_empty():
			wn = {"count": 0}
			wall_nodes[i] = wn
		while int(wn["count"]) < cnt:
			var kk: int = wn["count"]
			var p: Vector2 = a2.lerp(b2, (float(kk) + 0.5) / float(total))
			spr(OBJ + "zaunpfahl", p + Vector2(0, 6), 1.0)
			wn["count"] = kk + 1


func _draw_field(cv: Node2D, i: int) -> void:
	var st = main.settlement
	if st == null or i >= st.fields.size():
		return
	var f: Dictionary = st.fields[i]
	var fr: Rect2 = f["rect"]
	var w: float = fr.size.x * (1.0 if f["built"] else maxf(0.05, float(f["progress"])))
	var soil := tile_tex("lpc/boden/terrain_summer", 3, 3)
	var r := Rect2(fr.position, Vector2(w, fr.size.y))
	if soil != null:
		cv.draw_texture_rect(soil, r, true, Color(0.8, 0.68, 0.6))
	else:
		cv.draw_rect(r, Color(0.35, 0.24, 0.15))
	# Furchen
	var y := fr.position.y + 10.0
	while y < fr.end.y:
		cv.draw_line(Vector2(fr.position.x, y), Vector2(fr.position.x + w, y), Color(0.25, 0.16, 0.1, 0.5), 2.0)
		y += 22.0


func _drop_light(l) -> void:
	if l == null:
		return
	for i in range(lights.size() - 1, -1, -1):
		if lights[i][0] == l:
			lights.remove_at(i)
	(l as Node).queue_free()


# ---------- Tag und Nacht ----------
# Farbe über das ganze Bild: [Tageszeit, Farbe, Lampen]
const TIMELINE := [[0.0, Color(0.3, 0.36, 0.62), 1.0], [0.2, Color(0.32, 0.38, 0.64), 1.0], [0.27, Color(0.9, 0.78, 0.76), 0.5],
	[0.36, Color(1, 1, 1), 0.0], [0.66, Color(1, 0.99, 0.96), 0.0], [0.74, Color(1.0, 0.78, 0.62), 0.6], [0.82, Color(0.34, 0.38, 0.64), 1.0],
	[1.0, Color(0.3, 0.36, 0.62), 1.0]]


func clock_text() -> String:
	var hours := time_of_day * 24.0
	return "%02d:%02d" % [floori(hours), floori(fmod(hours, 1.0) * 60.0)]


func is_night() -> bool:
	return time_of_day < 0.25 or time_of_day > 0.8


func apply_light() -> void:
	var a: Array = TIMELINE[0]
	var b: Array = TIMELINE[1]
	for i in TIMELINE.size() - 1:
		if time_of_day >= TIMELINE[i][0] and time_of_day <= TIMELINE[i + 1][0]:
			a = TIMELINE[i]
			b = TIMELINE[i + 1]
			break
	var span: float = maxf(0.0001, float(b[0]) - float(a[0]))
	var k: float = clampf((time_of_day - float(a[0])) / span, 0.0, 1.0)
	var col: Color = (a[1] as Color).lerp(b[1], k)
	night_k = lerpf(float(a[2]), float(b[2]), k)
	var w = main.world
	var bio: int = w.biome_at(main.player.position)
	var g_want := 0.0
	if bio == w.WorldGen.DUNKELWALD:
		g_want = 0.8
	elif bio == w.WorldGen.SUMPF:
		g_want = 0.5
	gloom_cur = move_toward(gloom_cur, g_want, frame_dt * 0.4)
	var ember: float = (1.0 - smoothstep(1500.0, 4000.0, main.player.position.distance_to(w.dragon_pos))) * 0.6
	col = col * Color(1, 1, 1).lerp(Color(0.7, 0.8, 0.76), gloom_cur * (0.5 if is_night() else 1.0))
	col = col.lerp(col * Color(1.15, 0.7, 0.55), ember)
	canvas_mod.color = col
	var cloud_k: float = 0.16 * (1.0 - night_k * 0.7)
	for gm in ground_mats:
		(gm as ShaderMaterial).set_shader_parameter("cloud_amt", cloud_k)
	if screen_mat != null:
		screen_mat.set_shader_parameter("fog", gloom_cur * 0.35)
		screen_mat.set_shader_parameter("fog_col", Vector3(0.45, 0.55, 0.5) if ember < 0.1 else Vector3(0.6, 0.3, 0.2))
		screen_mat.set_shader_parameter("drift", Vector2(t * 0.004, t * 0.0015))
	for le in lights:
		var l: PointLight2D = le[0]
		if not is_instance_valid(l):
			continue
		var base: float = le[1]
		l.energy = base * (night_k if le[2] else maxf(0.35, night_k))


# ---------- Jedes Bild ----------
func _process(delta: float) -> void:
	if main == null or not visible:
		return
	t += delta
	frame_dt = 0.0 if get_tree().paused else delta
	if not get_tree().paused:
		time_of_day = fmod(time_of_day + delta / Settings.day_length(), 1.0)
	apply_light()
	var fi: int = int(t * 8.0) % 4
	for f in fires:
		if is_instance_valid(f):
			(f as Sprite2D).texture = tex(OBJ + "feuer%d" % fi)
	_sync_bodies()
	_sync_loot()
	_sync_herbs()
	_sync_pois()
	_sync_stones()
	_sync_village(delta)
	_fade_occluders()
	fx_low.queue_redraw()
	fx_high.queue_redraw()
	if not get_tree().paused:
		vfx.update(main.player, delta)
	_place_camera(delta)


func _place_camera(delta: float) -> void:
	var vs: Vector2 = get_viewport().get_visible_rect().size
	var z: float = maxf(1.0, roundf(vs.y / 560.0))
	cam.zoom = Vector2(z, z)
	var want: Vector2 = main.player.position + Vector2(0, -20)
	var bd: Rect2 = main.world.bounds
	var half: Vector2 = vs / z / 2.0
	want.x = clampf(want.x, bd.position.x + half.x, bd.end.x - half.x)
	want.y = clampf(want.y, bd.position.y + half.y, bd.end.y - half.y)
	var cp: Vector2 = cam.position.lerp(want, clampf(delta * 7.0, 0.0, 1.0))
	if cp.distance_to(want) > 1500.0:
		cp = want
	shake = maxf(0.0, shake - delta * 2.5)
	cam.offset = Vector2(randf_range(-1, 1), randf_range(-1, 1)) * shake * 8.0
	cam.position = cp
	cam.position = (cp * z).round() / z


# Bäume vor dem Helden werden durchsichtig
func _fade_occluders() -> void:
	var hp: Vector2 = main.player.position
	for e in tall:
		var s: Sprite2D = e[0]
		if not is_instance_valid(s):
			continue
		var d: Vector2 = hp - s.position
		var hide: bool = d.y < -4.0 and d.y > -float(e[2]) * 0.85 and absf(d.x) < float(e[1]) * 0.42
		var want: float = 0.45 if hide else 1.0
		if s.modulate.a != want:
			s.modulate.a = want


func add_shake(a: float) -> void:
	if Settings.values["shake"]:
		shake = minf(1.0, shake + a)


# Grafikqualität: 0 = niedrig, 1 = mittel, 2 = hoch
func apply_quality(q: int, _dof: bool) -> void:
	for s in deco_sprites:
		if is_instance_valid(s):
			s.visible = q >= 1
	if screen_mat != null:
		screen_mat.set_shader_parameter("vignette", 0.35 if q >= 1 else 0.0)


# ---------- Figuren ----------
const PL_SCALE := 1.0
const RACE_SIZE := {"mensch": 1.0, "elf": 1.04, "zwerg": 0.78, "ork": 1.1}


func _look_of(n) -> Array:
	if n == main.player:
		var ps: Array = Data.PLAYER["sprite"]
		return [n.sprite_name(), ps[1], ps[2]]
	if _folk(n):
		return Data.ROLES[n.role]["sprite"]
	return Data.ENEMIES[n.type_id].get("sprite", ["goblin", 2, 1.0])


func _dir_key(n) -> String:
	var kid: bool = _folk(n) and n.is_child()
	return str(n.race) + "_" + _gender_of(n) + ("k" if kid else "")


func _gender_of(n) -> String:
	if n == main.player:
		return str(n.look.get("gender", "m"))
	return str(n.gender) if "gender" in n else "m"


func _new_body(n) -> Dictionary:
	var look: Array = _look_of(n)
	var wrap := Node2D.new()
	objs.add_child(wrap)
	var sh := Sprite2D.new()
	sh.texture = tex(OBJ + "schatten_k")
	sh.modulate = Color(1, 1, 1, 0.35)
	sh.z_index = -1
	wrap.add_child(sh)
	var s := Sprite2D.new()
	s.texture = tex(look[0])
	s.hframes = int(look[1])
	s.centered = false
	s.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var sc: float = OLD * float(look[2])
	s.scale = Vector2(sc, sc)
	if s.texture != null:
		var fw: float = s.texture.get_width() / float(s.hframes)
		s.offset = Vector2(-roundf(fw / 2.0), -s.texture.get_height())
	wrap.add_child(s)
	var g: Sprite2D = null
	var gt := tex(str(look[0]) + "_glow")
	if gt != null and s.texture != null and gt.get_size() == s.texture.get_size():
		g = Sprite2D.new()
		g.texture = gt
		g.hframes = s.hframes
		g.centered = false
		g.offset = s.offset
		g.scale = s.scale
		g.material = _add_mat()
		wrap.add_child(g)
	var h: float = (s.texture.get_height() * sc) if s.texture != null else 50.0
	var sw: float = clampf(((s.texture.get_width() / float(s.hframes)) * sc if s.texture != null else 40.0) / 50.0, 0.5, 3.0)
	sh.scale = Vector2(sw, sw * 0.8)
	return {"wrap": wrap, "spr": s, "glow": g, "shadow": sh, "h": h, "last": n.position, "walk": 0.0, "sc": sc,
		"lpc": false, "lpckey": "", "atk_last": -1.0, "swing_n": 0, "anim_t": 0.0}


# Monster, die als LPC-Figur gezeigt werden: [Volk, Aussehen, Ausrüstung, Größe]
const LPC_ENEMIES := {
	"goblin": ["goblin", {"gender": "m", "hair": 7, "hair_color": 1, "beard": 0, "skin": 0, "eyes": 4, "cape": 4}, {"sword": "iron", "pants": 2}, 0.8],
	"goblin_bogen": ["goblin", {"gender": "m", "hair": 1, "hair_color": 1, "beard": 0, "skin": 0, "eyes": 4, "cape": 1}, {"helm": "kettenhaube", "pants": 2}, 0.8],
	"ork": ["ork", {"gender": "m", "hair": 6, "hair_color": 1, "beard": 0, "skin": 0, "eyes": 2, "cape": 3}, {"sword": "steel", "helm": "norman", "pants": 1}, 1.15],
}


# [Volk, Aussehen, Ausrüstung, Größe] für eine LPC-Figur, oder leer
func _lpc_spec(n) -> Array:
	if not LpcLook.available():
		return []
	if n == main.player:
		return [str(n.race), n.look, LpcLook.equip_opts(n.equipment), float(RACE_SIZE.get(str(n.race), 1.0))]
	if n.is_in_group("adventurers"):
		var ao := {"sword": n.weapon_metal()}
		if n.level >= 6:
			ao["helm"] = "norman" if n.level >= 12 else "kettenhaube"
		return [str(n.race), n.look, ao, float(RACE_SIZE.get(str(n.race), 1.0))]
	if _folk(n):
		if n.look.is_empty():
			return []
		var o := {}
		if n.role == "jaeger":
			o["sword"] = "iron"
		var sz: float = float(RACE_SIZE.get(str(n.race), 1.0)) * (0.66 if n.is_child() else 1.0)
		return [str(n.race), n.look, o, sz]
	if LPC_ENEMIES.has(n.type_id):
		var e: Array = LPC_ENEMIES[n.type_id]
		return [e[0], e[1], e[2], float(e[3]) * (1.25 if n.legendary else 1.0)]
	return []


func _sync_bodies() -> void:
	var seen := {}
	var list: Array = [main.player]
	list.append_array(get_tree().get_nodes_in_group("npcs"))
	list.append_array(get_tree().get_nodes_in_group("townsfolk"))
	list.append_array(get_tree().get_nodes_in_group("adventurers"))
	list.append_array(get_tree().get_nodes_in_group("enemies"))
	var vr: Rect2 = Rect2(cam.position - Vector2(1300, 800), Vector2(2600, 1600))
	for n in list:
		var id: int = n.get_instance_id()
		seen[id] = true
		if not bodies.has(id):
			bodies[id] = _new_body(n)
		var b: Dictionary = bodies[id]
		var wrap: Node2D = b["wrap"]
		if not vr.has_point(n.position):
			wrap.visible = false
			b["last"] = n.position
			continue
		var spec: Array = _lpc_spec(n)
		if not spec.is_empty():
			var key: String = "|".join(LpcLook.layers(spec[0], spec[1], spec[2])) + "|" + str((spec[2] as Dictionary).get("sword", "")) + "|" + str(spec[3])
			if key != b["lpckey"]:
				b["lpckey"] = key
				b["lpc"] = true
				var s: Sprite2D = b["spr"]
				s.texture = LpcLook.sheet(spec[0], spec[1], spec[2])
				s.hframes = LpcLook.COLS
				s.vframes = LpcLook.ANIMS.size() * 4
				s.flip_h = false
				s.offset = Vector2(-LpcLook.F / 2.0, -float(LpcLook.FOOT))
				var sc: float = float(spec[3])
				s.scale = Vector2(sc, sc)
				b["sc"] = sc
				b["h"] = 48.0 * sc
				(b["shadow"] as Sprite2D).scale = Vector2(0.75, 0.6) * sc
				if b["glow"] != null:
					(b["glow"] as Node).queue_free()
					b["glow"] = null
				_set_weapon(b, str((spec[2] as Dictionary).get("sword", "")), sc)
		wrap.visible = true
		_update_body(n, b)
	for id in bodies.keys():
		if not seen.has(id):
			(bodies[id]["wrap"] as Node).queue_free()
			bodies.erase(id)


# Schwert vor und hinter der Figur (nur in Kampf-Bewegungen sichtbar)
func _set_weapon(b: Dictionary, metal: String, sc: float) -> void:
	for k in ["wpn", "wpnb"]:
		if b.get(k) != null:
			(b[k] as Node).queue_free()
			b[k] = null
	if metal == "":
		return
	var wrap: Node2D = b["wrap"]
	for behind in [true, false]:
		var w := Sprite2D.new()
		w.texture = LpcLook.weapon(metal, behind)
		if w.texture == null:
			w.free()
			continue
		w.hframes = LpcLook.COLS
		w.vframes = LpcLook.ANIMS.size() * 4
		w.centered = false
		w.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		w.offset = Vector2(-LpcLook.WF / 2.0, -float(LpcLook.FOOT) - (LpcLook.WF - LpcLook.F) / 2.0)
		w.scale = Vector2(sc, sc)
		wrap.add_child(w)
		if behind:
			wrap.move_child(w, (b["spr"] as Node).get_index())
		b["wpnb" if behind else "wpn"] = w


func _folk(n) -> bool:
	return n.is_in_group("npcs") or n.is_in_group("townsfolk") or n.is_in_group("adventurers")


# ---------- Fremde Orte (towns.gd) ----------
var town_root: Node2D
var town_floor: Painter


func build_town(t: Dictionary, homes: Array) -> void:
	clear_town()
	town_root = Node2D.new()
	town_root.y_sort_enabled = true
	objs.add_child(town_root)
	var c: Vector2 = t["pos"]
	var i := 0
	for h in homes:
		var r: Rect2 = h[0]
		var kind: String = str(h[1])
		var base := Vector2(r.get_center().x, r.end.y + 10.0)
		var n: String = HOUSES[i % HOUSES.size()] if kind == "haus" else "haus_c"
		var hs := spr(OBJ + n, base, 1.0, town_root)
		if hs != null and str(t["race"]) == "ork":
			hs.modulate = Color(0.85, 0.75, 0.65)
		elif hs != null and str(t["race"]) == "elf":
			hs.modulate = Color(0.9, 1.0, 0.92)
		if kind != "haus":
			var deco := _workshop_deco(kind, base, r.size.x)
			deco.reparent(town_root)
		_light(Vector2(r.get_center().x, r.end.y - 20.0), Color(1, 0.62, 0.3), 120.0, 0.6, true, town_root)
		i += 1
	# Dorfplatz mit Feuer, Laternen und Ortsschild
	_fire(c, town_root)
	for k in 3:
		var lp: Vector2 = c + Vector2.RIGHT.rotated(k * TAU / 3.0 + 0.4) * 130.0
		spr(OBJ + "laterne", lp, 1.0, town_root)
		_light(lp + Vector2(0, -60), Color(1, 0.78, 0.45), 130.0, 0.7, true, town_root)
	var label: String = main.towns.describe(t) if main.towns != null else str(t["name"])
	var sign := Painter.new()
	sign.position = c + Vector2(0, -90)
	sign.z_index = 3
	sign.fn = func(cv: Node2D) -> void:
		var font := ThemeDB.fallback_font
		var tw: float = font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
		var rr := Rect2(Vector2(-tw / 2.0 - 8.0, -20.0), Vector2(tw + 16.0, 20.0))
		cv.draw_rect(rr, Color(0.2, 0.13, 0.08, 0.9))
		cv.draw_rect(rr, Color(0.85, 0.68, 0.35), false, 1.5)
		cv.draw_string(font, Vector2(-tw / 2.0, -5.0), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(1, 0.92, 0.7))
	town_root.add_child(sign)
	# Wege von jeder Tür zum Platz
	town_floor = Painter.new()
	town_floor.z_index = -1
	town_floor.fn = func(cv: Node2D) -> void:
		var segs: Array = []
		for h in homes:
			var rr2: Rect2 = h[0]
			var door := Vector2(rr2.get_center().x, rr2.end.y + 14.0)
			var corner := Vector2(door.x, c.y + (12.0 if door.y > c.y else -12.0))
			segs.append([door, corner])
			segs.append([corner, c])
		for sg in segs:
			cv.draw_line(sg[0], sg[1], Color(0.42, 0.32, 0.2, 0.55), 26.0)
		for sg in segs:
			cv.draw_line(sg[0], sg[1], Color(0.62, 0.5, 0.34, 0.85), 18.0)
		for sg in segs:
			cv.draw_circle(sg[1], 13.0, Color(0.62, 0.5, 0.34, 0.85))
		cv.draw_circle(c, 90.0, Color(0.6, 0.48, 0.33, 0.75))
		# Hausböden (sichtbar durch die Tür)
		for h in homes:
			cv.draw_rect(h[0], Color(0.4, 0.28, 0.18))
	floor_layer.add_child(town_floor)


func clear_town() -> void:
	if town_root == null:
		return
	for i in range(lights.size() - 1, -1, -1):
		var l: PointLight2D = lights[i][0]
		if town_root.is_ancestor_of(l):
			lights.remove_at(i)
	for i in range(fires.size() - 1, -1, -1):
		if town_root.is_ancestor_of(fires[i]):
			fires.remove_at(i)
	town_root.queue_free()
	town_root = null
	if town_floor != null:
		town_floor.queue_free()
		town_floor = null


# Welche Bewegung passt gerade? Gibt [Bewegung, Richtung, Bild] zurück.
func _lpc_anim(n, b: Dictionary, moved: float, step: Vector2, face: Vector2) -> Array:
	var dt: float = maxf(frame_dt, 0.001)
	b["anim_t"] = float(b["anim_t"]) + dt
	var at: float = float(b["anim_t"])
	var dir: int = LpcLook.dir_of(face)
	if n == main.player:
		if n.ab.spin_t > 0.0:
			# Wirbel: Schlag, Blick dreht sich im Kreis (unten, rechts, oben, links)
			var k: int = int(at * 14.0)
			return [LpcLook.A_SLASH, [2, 3, 0, 1][k % 4], 3 + (k % 3)]
		if n.dodge_t >= 0.0:
			var p: float = clampf(n.dodge_t / n.DODGE_TIME, 0.0, 0.999)
			return [LpcLook.A_JUMP, dir, int(p * 6.0)]
		if n.atk_t >= 0.0:
			if n.atk_t < float(b["atk_last"]) or float(b["atk_last"]) < 0.0:
				b["swing_n"] = int(b["swing_n"]) + 1
			b["atk_last"] = n.atk_t
			var dur: float = n.ATTACK_TIME / maxf(0.1, n.weapon_speed())
			var pa: float = clampf(n.atk_t / dur, 0.0, 0.999)
			if int(b["swing_n"]) % 2 == 1:
				return [LpcLook.A_SLASH, dir, int(pa * 7.0)]
			return [LpcLook.A_HALF, dir, int(pa * 6.0)]
		b["atk_last"] = -1.0
		if n.blocking:
			return [LpcLook.A_COMBAT, dir, 0]
	elif _folk(n):
		if n.swing > 0.0:
			var ps: float = clampf(1.0 - n.swing / 0.5, 0.0, 0.999)
			return [LpcLook.A_SLASH if n.role == "jaeger" or n.state == "fight" else LpcLook.A_HALF, dir, int(ps * 6.0)]
	else:
		if n.state == n.S.WINDUP:
			# Ausholen: Schlag-Bilder 0-3 langsam, je nach Ausholzeit
			var pw: float = clampf(n.state_t / maxf(0.01, n.cur_windup), 0.0, 0.999)
			return [LpcLook.A_SLASH, LpcLook.dir_of(n.attack_dir), int(pw * 4.0)]
		if n.state == n.S.RECOVER and n.state_t < 0.25:
			return [LpcLook.A_SLASH, LpcLook.dir_of(n.attack_dir), 4 + int(n.state_t / 0.25 * 3.0)]
		if n.state == n.S.STUNNED:
			return [LpcLook.A_COMBAT, dir, 1]
	if moved > 0.4:
		var speed: float = moved / dt
		var run: bool = speed > 165.0
		b["walk"] = float(b["walk"]) + moved / (9.0 if run else 7.5)
		return [LpcLook.A_RUN if run else LpcLook.A_WALK, LpcLook.dir_of(step) if n != main.player else dir, int(b["walk"]) % 8]
	var fight: bool = false
	if n == main.player:
		fight = main.in_combat()
	elif not _folk(n):
		fight = n.state != n.S.IDLE and n.state != n.S.RETURN
	if fight:
		return [LpcLook.A_COMBAT, dir, int(at * 2.0) % 2 if Settings.get_bob() else 0]
	if Settings.get_bob():
		return [LpcLook.A_IDLE, dir, [0, 1, 2, 1][int(at * 2.5) % 4]]
	return [LpcLook.A_IDLE, dir, 0]


func _update_body(n, b: Dictionary) -> void:
	var s: Sprite2D = b["spr"]
	var wrap: Node2D = b["wrap"]
	var pos: Vector2 = n.position
	var moved: float = pos.distance_to(b["last"])
	var step: Vector2 = pos - (b["last"] as Vector2)
	b["last"] = pos
	wrap.position = pos
	wrap.rotation = 0.0
	s.position = Vector2.ZERO
	var face := Vector2.RIGHT
	if n == main.player:
		face = n.facing
	elif "face" in n:
		face = n.face
	elif "attack_dir" in n and n.state != n.S.IDLE:
		face = n.attack_dir if n.target == null else (n.target.position - pos)
	if not _folk(n) and n != main.player and moved > 0.4 and not (n.state == n.S.WINDUP):
		face = step
	var lpc: bool = bool(b["lpc"])
	if lpc:
		var a: Array = _lpc_anim(n, b, moved, step, face)
		s.frame = LpcLook.frame_index(int(a[0]), int(a[1]), int(a[2]))
	else:
		if absf(face.x) > 0.15:
			s.flip_h = face.x < 0.0
		if moved > 0.4:
			b["walk"] = float(b["walk"]) + moved * 0.06
		if s.hframes > 1:
			s.frame = int(b["walk"]) % s.hframes if moved > 0.4 else 0
	var col := Color(1, 1, 1)
	var lying := false
	if n == main.player:
		if n.hurt_flash > 0.0:
			col = Color(2.0, 0.6, 0.6)
		elif n.perfect_flash > 0.0:
			col = Color(2.0, 1.7, 0.9)
		if n.downed:
			col = Color(0.55, 0.55, 0.6)
			lying = true
		if not lpc and (n.atk_t >= 0.0 or n.ab.spin_t > 0.0) and s.hframes > 2:
			s.frame = 2
		if n.ab.stone_t > 0.0:
			col = col * Color(0.85, 0.8, 0.75)
		if n.ab.hidden_t > 0.0:
			col.a = 0.3
	elif _folk(n):
		if n.flash > 0.0:
			col = Color(2.0, 0.7, 0.7)
		wrap.visible = n.visible and not n.downed
		if n.is_in_group("npcs") and n.sleeping:
			wrap.visible = main.settlement != null and main.settlement.house_at(main.player.position) == n.home and n.home >= 0
			col = Color(0.85, 0.85, 0.95)
			lying = true
	else:
		if n.flash > 0.0:
			col = Color(2.2, 2.2, 2.2)
		elif n.state == n.S.STUNNED:
			col = Color(0.7, 0.75, 1.4)
		elif n.state == n.S.WINDUP:
			var p: float = clampf(n.state_t / maxf(0.01, n.cur_windup), 0.0, 1.0)
			var wc := Color(1.6, 0.6, 0.5) if n.unblockable else Color(1.5, 1.3, 0.7)
			col = Color(1, 1, 1).lerp(wc, p)
		if n.hp <= 0.0:
			col = Color(0.3, 0.3, 0.3)
			lying = lpc
		if n.legendary and n.enraged:
			col = col * Color(1.3, 0.8, 0.7)
	if lying:
		# liegt auf der Seite (schlafend oder ausgeschaltet)
		if lpc:
			s.frame = LpcLook.frame_index(LpcLook.A_IDLE, 2, 0)
		wrap.rotation = -PI / 2.0
		wrap.position = pos + Vector2(14, 6)
	s.modulate = col
	var base: float = float(b["sc"])
	s.scale = Vector2(base, base)
	if b["glow"] != null:
		var g: Sprite2D = b["glow"]
		g.frame = s.frame
		g.flip_h = s.flip_h
		g.scale = s.scale
		g.position = s.position
	for k in ["wpn", "wpnb"]:
		if b.get(k) != null:
			var w: Sprite2D = b[k]
			w.frame = s.frame
			w.modulate = col
			w.visible = not lying


func _sync_herbs() -> void:
	var seen := {}
	for h in main.world.herbs:
		var uid: int = int(h[3])
		seen[uid] = true
		if not herb_sprites.has(uid):
			herb_sprites[uid] = spr("herb_" + str(h[1]), h[0], OLD * 0.8)
		var hs = herb_sprites[uid]
		if hs != null:
			(hs as Sprite2D).visible = float(h[2]) <= 0.0
	for uid in herb_sprites.keys():
		if not seen.has(uid):
			if herb_sprites[uid] != null:
				(herb_sprites[uid] as Node).queue_free()
			herb_sprites.erase(uid)


func _sync_loot() -> void:
	var seen := {}
	for l in get_tree().get_nodes_in_group("loot"):
		var id: int = l.get_instance_id()
		seen[id] = true
		if not loots.has(id):
			loots[id] = spr(l.icon_name(), l.position, 1.4)
		var s2 = loots[id]
		if s2 == null:
			continue
		var sp: Sprite2D = s2
		sp.position = l.position
		sp.offset.y = -16.0 - 3.0 * sin(float(l.age) * 4.0)
		sp.visible = float(l.age) < l.LIFETIME - 10.0 or int(float(l.age) * 6.0) % 2 == 0
	for id in loots.keys():
		if not seen.has(id):
			if loots[id] != null:
				(loots[id] as Node).queue_free()
			loots.erase(id)


func _sync_stones() -> void:
	var pp: Vector2 = main.player.position
	for wsn in main.world.waystones:
		var st: Dictionary = stones[wsn.id]
		var near: bool = wsn.position.distance_squared_to(pp) < 2400.0 * 2400.0
		var s = st["spr"]
		if s != null:
			(s as Sprite2D).visible = near
		var l: PointLight2D = st["light"]
		if not near:
			l.visible = false
			if st["glow"] != null:
				(st["glow"] as Sprite2D).visible = false
			continue
		var on: bool = wsn.active
		if s != null:
			(s as Sprite2D).texture = tex("waystone_on" if on else "waystone")
		if st["glow"] != null:
			(st["glow"] as Sprite2D).visible = on
		l.visible = on
		l.energy = 0.6 + 0.15 * sin(t * 2.5) + wsn.flash * 2.0


# ---------- Kampf-Anzeigen auf dem Boden ----------
var _cv: Node2D


func fx_sector(center: Vector2, angle: float, half: float, r: float, col: Color, _h: float = 0.0) -> void:
	if r <= 1.0:
		return
	var segs := 18
	var cols := PackedColorArray([col, col, col])
	var prev: Vector2 = center + Vector2.RIGHT.rotated(angle - half) * r
	for i in range(1, segs + 1):
		var nx: Vector2 = center + Vector2.RIGHT.rotated(angle - half + 2.0 * half * float(i) / float(segs)) * r
		_cv.draw_primitive(PackedVector2Array([center, prev, nx]), cols, PackedVector2Array())
		prev = nx


func fx_circle(center: Vector2, r: float, col: Color, _h: float = 0.0) -> void:
	_cv.draw_circle(center, r, col)


func fx_ring(center: Vector2, r: float, width: float, col: Color, a0: float = 0.0, a1: float = TAU, _h: float = 0.0) -> void:
	_cv.draw_arc(center, r, a0, a1, 40, col, width)


func fx_line(a: Vector2, b: Vector2, width: float, col: Color, _h: float = 0.0) -> void:
	_cv.draw_line(a, b, col, width)


func _draw_fx(cv: Node2D) -> void:
	_cv = cv
	var p = main.player
	for e in get_tree().get_nodes_in_group("enemies"):
		if e.state == e.S.WINDUP:
			_telegraph(e, p)
		if e.legendary and e.enraged:
			fx_ring(e.position, e.radius * 1.6 + sin(t * 10.0) * 4.0, 5.0, Color(1, 0.3, 0.1, 0.5))
	for l in get_tree().get_nodes_in_group("loot"):
		var lr: int = l.rarity()
		if lr >= 1 or l.item["id"] == "gold":
			var lc: Color = l.color()
			fx_ring(l.position, 12.0 + sin(t * 3.0) * 2.0, 3.0, Color(lc, 0.7))
			if lr >= 3:
				fx_circle(l.position, 9.0, Color(lc, 0.25))
	if not p.downed:
		var fa: float = p.facing.angle()
		if p.atk_t >= 0.0:
			var q: float = clampf(p.atk_t / 0.2, 0.0, 1.0)
			var reach: float = p.weapon_stat("reach")
			var arc: float = p.weapon_stat("arc")
			fx_ring(p.position, reach, 14.0, Color(1, 1, 1, 0.45 * (1.0 - q * 0.5)), fa - arc, fa - arc + 2.0 * arc * q)
		if p.blocking:
			var c := Color(1, 0.85, 0.35, 0.9) if p.block_since <= p.perfect_window() else Color(0.75, 0.8, 0.9, 0.8)
			fx_ring(p.position, p.RADIUS + 9.0, 6.0, c, fa - 0.95, fa + 0.95)
		if p.perfect_flash > 0.0:
			var k: float = 1.0 - p.perfect_flash / 0.4
			fx_ring(p.position, p.RADIUS + 10.0 + k * 40.0, 4.0, Color(1, 0.85, 0.35, 1.0 - k))
		if p.riposte_t > 0.0:
			fx_ring(p.position, p.RADIUS + 4.0, 3.0, Color(1, 0.8, 0.4, 0.5 + 0.3 * sin(t * 12.0)))
		_draw_ability_fx(p)
		fx_sector(p.position + p.facing * 18.0, fa, 0.5, 10.0, Color(1, 0.95, 0.8, 0.35))


func ability_fx(kind: String, a: Vector2, b: Vector2, r: float, col: Color = Color(1, 0.9, 0.6)) -> void:
	fx_list.append([kind, a, b, r, 0.45, col])
	match kind:
		"circle":
			vfx.burst(a, col, clampi(int(r * 0.4), 14, 60), r / M * 4.0, 0.13, 0.45, 0.3, 0.0, true)
		"puff":
			vfx.burst(a, col, 20, 2.5, 0.25, 0.6, 0.6, 0.6)
		"line":
			vfx.trail(a, b, col, 5)


func _draw_ability_fx(p) -> void:
	var dt := frame_dt
	for i in range(fx_list.size() - 1, -1, -1):
		var f: Array = fx_list[i]
		f[4] = float(f[4]) - dt
		if float(f[4]) <= 0.0:
			fx_list.remove_at(i)
			continue
		var k: float = float(f[4]) / 0.45
		var base: Color = f[5]
		var col := Color(base, 0.9 * k)
		var rr: float = float(f[3])
		match f[0]:
			"circle":
				fx_circle(f[1], rr * (1.1 - 0.1 * k), Color(base, 0.22 * k))
				fx_ring(f[1], rr * (1.25 - 0.25 * k), 8.0 * k + 2.0, col)
				fx_ring(f[1], rr * (0.6 + 0.6 * (1.0 - k)), 3.0, Color(base.lightened(0.5), 0.5 * k))
			"line":
				fx_line(f[1], f[2], rr * 2.0 * k, col)
				fx_line(f[1], f[2], rr * 0.5 * k, Color(base.lightened(0.6), 0.7 * k))
			"cone":
				var dir: Vector2 = (f[2] - f[1])
				fx_sector(f[1], dir.angle(), 1.0, rr, Color(base, 0.5 * k))
				fx_ring(f[1], rr, 6.0, col, dir.angle() - 1.0, dir.angle() + 1.0)
			"puff":
				fx_ring(f[1], rr + (1.0 - k) * 40.0, 5.0, col)
				fx_circle(f[1], rr * 0.8, Color(base, 0.25 * k))
	var a = p.ab
	if a.stone_t > 0.0:
		fx_ring(p.position, p.RADIUS + 12.0, 4.0, Color(0.75, 0.7, 0.6, 0.7))
	if a.poison_t > 0.0:
		fx_ring(p.position, p.RADIUS + 6.0, 3.0, Color(0.4, 1.0, 0.35, 0.5 + 0.2 * sin(t * 8.0)))
	if a.spin_t > 0.0:
		var sa := t * 14.0
		fx_ring(p.position, p.weapon_stat("reach") + 14.0, 10.0, Color(1, 1, 1, 0.35), sa, sa + 4.0)
	if a.next_crit_t > 0.0:
		fx_ring(p.position, p.RADIUS + 4.0, 3.0, Color(0.7, 0.5, 1.0, 0.7))
	for cl in a.clouds:
		fx_circle(cl[0], 80.0 + sin(t * 3.0) * 4.0, Color(0.4, 0.9, 0.3, 0.22))
	if a.sharp_t > 0.0 or a.kraft_t > 0.0:
		fx_ring(p.position, p.RADIUS + 16.0, 2.0, Color(1, 0.7, 0.3, 0.5))
	for e in main.enemies_near(p.position, 900.0):
		if e.dot_t > 0.0:
			fx_ring(e.position, e.radius + 6.0, 3.0, Color(0.8, 0.15, 0.15, 0.6))


func _telegraph(e, p) -> void:
	var q: float = clampf(e.state_t / maxf(0.01, e.cur_windup), 0.0, 1.0)
	var c := Color(1, 0.18, 0.12) if e.unblockable else Color(1, 0.82, 0.3)
	var a: float = e.attack_dir.angle()
	var pos: Vector2 = e.position
	match e.attack_kind:
		"melee":
			var r: float = e.reach + 10.0
			fx_sector(pos, a, 1.0, r, Color(c, 0.18))
			fx_sector(pos, a, 1.0, r * q, Color(c, 0.4))
		"slam":
			var center: Vector2 = pos + e.attack_dir * e.reach * 0.6
			fx_circle(center, e.reach * 1.1, Color(c, 0.18))
			fx_circle(center, e.reach * 1.1 * q, Color(c, 0.4))
		"breath":
			fx_sector(pos, a, 0.4, 300.0, Color(c, 0.18))
			fx_sector(pos, a, 0.4, 300.0 * q, Color(c, 0.4))
		"tail":
			fx_circle(pos, e.radius + 110.0, Color(c, 0.18))
			fx_circle(pos, (e.radius + 110.0) * q, Color(c, 0.35))
		"shot":
			fx_line(pos, pos + e.attack_dir * 320.0, 3.0, Color(c, 0.2 + 0.5 * q))
	if e.target != p or not main.hint_enabled or e.unblockable or e.attack_kind == "shot":
		return
	var remaining: float = e.cur_windup - e.state_t
	if remaining <= 0.6:
		var k: float = remaining / 0.6
		var base_r: float = p.RADIUS + 7.0
		var in_window: bool = remaining <= p.perfect_window()
		fx_ring(p.position, base_r, 1.5, Color(1, 1, 1, 0.3))
		fx_ring(p.position, base_r + k * 50.0, 4.0 if in_window else 2.0, Color(1, 0.85, 0.3, 0.95) if in_window else Color(1, 1, 1, 0.8))


# Pfeile und Geschosse
func _draw_shots(cv: Node2D) -> void:
	for p in get_tree().get_nodes_in_group("projectiles"):
		var v: Vector2 = p.vel
		var d: Vector2 = v.normalized() if v.length() > 0.1 else Vector2.RIGHT
		var tip: Vector2 = p.position + Vector2(0, -28)
		cv.draw_line(tip - d * 18.0, tip, Color(0.55, 0.4, 0.25), 2.0)
		cv.draw_line(tip - d * 4.0 + d.orthogonal() * 3.0, tip, Color(0.85, 0.85, 0.9), 2.0)
		cv.draw_line(tip - d * 4.0 - d.orthogonal() * 3.0, tip, Color(0.85, 0.85, 0.9), 2.0)


# ---------- Für Texte über den Köpfen ----------
func head_height(n) -> float:
	var b = bodies.get(n.get_instance_id())
	if b == null:
		return 1.6
	return float(b["h"]) / M


func to_screen(p: Vector2, h: float) -> Vector2:
	return get_viewport().get_canvas_transform() * (p - Vector2(0, h * M))
