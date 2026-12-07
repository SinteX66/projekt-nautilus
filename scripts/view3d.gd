# HD-2D-Darstellung: zeigt die (unveränderte) 2D-Spielwelt als 3D-Szene.
# Boden mit Pixel-Texturen, Pixel-Figuren als Billboards, Licht, Schatten,
# Nebel, Leuchten, Tiefenunschärfe und ein Tag-Nacht-Wechsel.
# Die Spiellogik läuft weiter in 2D. Hier wird nur gezeichnet.
# Umrechnung: 32 Pixel der 2D-Welt = 1 Meter in 3D.
extends Node3D

const Data = preload("res://scripts/data.gd")
const Settings = preload("res://scripts/settings.gd")
const Vfx = preload("res://scripts/vfx.gd")
const HeroLook = preload("res://scripts/hero_look.gd")
const S := 1.0 / 32.0
const PX := 1.0 / 18.0


var main
var cam: Camera3D
var cam_target := Vector3.ZERO
var attrs: CameraAttributesPractical
var env: Environment
var sky_mat: ProceduralSkyMaterial
var sun: DirectionalLight3D
var fx_mesh: ImmediateMesh
var vfx   # leuchtende Fähigkeits-Effekte (vfx.gd)
var fx_inst: MeshInstance3D
var fire_light: OmniLight3D
var fireflies: CPUParticles3D
var night_lights := []      # Fensterlichter, Laternen: an in der Nacht
var bodies := {}            # instance_id -> {"spr": Sprite3D, "glow": Sprite3D or null, "h": Höhe}
var shots := {}             # instance_id -> MeshInstance3D (Pfeile)
var herb_sprites := {}      # Kraut-Nummer -> Sprite (unsichtbar, solange es nachwächst)
var fx_list := []          # kurze Effekte von Fähigkeiten: [Art, a, b, r, Restzeit]
var loots := {}             # instance_id -> Sprite3D (Beute am Boden)
var stones := {}            # Wegstein-id -> {"spr", "glow", "light"}
var tex_cache := {}
var house_nodes := {}       # Haus-Index -> {"root", "roof_mats", "state", "alpha", "light"}
var field_nodes := {}       # Feld-Index -> {"root", "crops", "stage", "state"}
var wall_nodes := {}        # Palisaden-Stück -> {"root", "count"}
var village_mats := {}
var deco_sprites := []      # Gras und Kleinkram (bei niedriger Qualität aus)
var tall := []              # Bäume und Säulen, die durchsichtig werden, wenn sie den Helden verdecken
var time_of_day := 0.3      # 0 = Mitternacht, 0.25 = Morgen, 0.5 = Mittag, 0.75 = Abend
var t := 0.0
var shake := 0.0
var frame_dt := 0.016   # Zeit seit dem letzten Bild (für Effekte)
var gloom_cur := 0.0


static var terrain = null   # Welt (für Bodenhöhen)


static func to3(p: Vector2, h: float = 0.0) -> Vector3:
	if terrain != null:
		h += terrain.height_at(p)
	return Vector3(p.x * S, h, p.y * S)


# PixelLab-Grafiken ersetzen meine selbst gemalten, sobald sie im Ordner liegen:
# altes Bild -> [neue Datei in assets/pixellab/welt/, Zielhöhe in alten Pixeln]
const PL_MAP := {
	"pine0": ["tanne", 70], "pine1": ["tanne", 66], "pine2": ["tanne", 74],
	"oak0": ["eiche", 66], "oak1": ["eiche", 62], "deadtree": ["toter_baum", 60],
	"jungletree": ["dschungelbaum", 80], "snowpine0": ["schneetanne", 70], "snowpine1": ["schneetanne", 66],
	"snowpine2": ["schneetanne", 74], "cactus": ["kaktus", 40], "rock": ["fels", 14],
	"bush0": ["busch", 16], "bush1": ["busch", 16], "bush2": ["busch", 16], "reed": ["schilf", 20],
	"chest": ["truhe", 20], "chest_open": ["truhe_offen", 20], "tent": ["zelt", 34],
	"shrine": ["shrine_pl", 44], "waystone": ["wegstein", 46], "waystone_on": ["wegstein", 46],
	"campfire": ["lagerfeuer", 18], "darktree": ["dunkelbaum", 74],
}
const PL_TEX := {"t_plank": "fachwerk", "t_roof": "dachziegel"}
const PL_GROUND := {"t_grass": "gras", "t_dirt": "erde", "t_cliff": "fels", "t_water": "wasser", "t_sand": "sand", "t_snow": "schnee"}
var pl_info := {}   # altes Bild -> {"foot": , "used_h": , "h": }


func _pl_path(n: String) -> String:
	var file := ""
	if PL_MAP.has(n):
		file = "welt/%s.png" % (PL_MAP[n][0] if PL_MAP[n][0] != "shrine_pl" else "schrein")
	elif PL_TEX.has(n):
		file = "welt/%s.png" % PL_TEX[n]
	elif PL_GROUND.has(n):
		file = "boden/%s.png" % PL_GROUND[n]
	else:
		return ""
	var path := "res://assets/pixellab/" + file
	return path if FileAccess.file_exists(ProjectSettings.globalize_path(path)) or ResourceLoader.exists(path) else ""


func _load_img_tex(path: String) -> Texture2D:
	var abs_path := ProjectSettings.globalize_path(path)
	if FileAccess.file_exists(abs_path):
		var im := Image.load_from_file(abs_path)
		if im != null:
			return ImageTexture.create_from_image(im)
	if ResourceLoader.exists(path):
		return load(path)
	return null


func has_pl(n: String) -> bool:
	return _pl_path(n) != ""


func tex(n: String) -> Texture2D:
	if not tex_cache.has(n):
		var plp := _pl_path(n)
		if plp != "":
			var ptx := _load_img_tex(plp)
			if ptx != null:
				tex_cache[n] = ptx
				if PL_MAP.has(n):
					var im: Image = ptx.get_image()
					var used := im.get_used_rect()
					pl_info[n] = {"foot": used.end.y, "used_h": maxi(1, used.size.y), "h": im.get_height()}
				return ptx
		var path := "res://assets/%s.png" % n
		var tx: Texture2D = null
		if ResourceLoader.exists(path):
			tx = load(path)
		else:
			# Neue Datei, die Godot noch nicht importiert hat: direkt von der Festplatte lesen
			var abs_path := ProjectSettings.globalize_path(path)
			if FileAccess.file_exists(abs_path):
				var im := Image.load_from_file(abs_path)
				if im != null:
					tx = ImageTexture.create_from_image(im)
		tex_cache[n] = tx
	return tex_cache[n]


# ---------- Aufbau ----------
func build(m) -> void:
	main = m
	terrain = m.world
	_environment()
	_ground_setup()
	_props()
	_village()
	_waystones()
	_effects()
	fx_mesh = ImmediateMesh.new()
	fx_inst = MeshInstance3D.new()
	fx_inst.mesh = fx_mesh
	fx_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var fm := StandardMaterial3D.new()
	fm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fm.vertex_color_use_as_albedo = true
	fm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fm.cull_mode = BaseMaterial3D.CULL_DISABLED
	fm.no_depth_test = false
	fm.render_priority = 1
	fx_inst.material_override = fm
	add_child(fx_inst)
	vfx = Vfx.new()
	vfx.v = self
	add_child(vfx)
	cam = Camera3D.new()
	cam.fov = 30.0
	cam.near = 1.0
	cam.far = 160.0
	cam.attributes = attrs
	add_child(cam)
	cam.make_current()
	cam_target = to3(main.player.position)
	_place_camera(1.0)
	apply_light()
	# Welt-Stücke: schon geladene sofort bauen, weitere kommen per Signal
	main.world.chunk_loaded.connect(_on_chunk_loaded)
	main.world.chunk_unloaded.connect(_on_chunk_unloaded)
	for k in main.world.chunks:
		_on_chunk_loaded(k, main.world.chunks[k])


func _environment() -> void:
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	sky_mat = ProceduralSkyMaterial.new()
	sky.sky_material = sky_mat
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.glow_enabled = true
	env.glow_intensity = 0.9
	env.glow_bloom = 0.05
	env.glow_hdr_threshold = 0.9
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	env.ssao_enabled = true
	env.ssao_radius = 1.2
	env.ssao_intensity = 1.6
	env.fog_enabled = true
	env.fog_density = 0.003
	env.fog_sky_affect = 0.5
	env.volumetric_fog_enabled = true
	env.volumetric_fog_density = 0.01
	env.volumetric_fog_length = 48.0
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.08
	env.adjustment_saturation = 1.1
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	sun = DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 55.0
	sun.light_volumetric_fog_energy = 1.4
	add_child(sun)
	attrs = CameraAttributesPractical.new()
	attrs.dof_blur_far_enabled = true
	attrs.dof_blur_far_distance = 34.0
	attrs.dof_blur_far_transition = 14.0
	attrs.dof_blur_near_enabled = true
	attrs.dof_blur_near_distance = 21.0
	attrs.dof_blur_near_transition = 6.0
	attrs.dof_blur_amount = 0.12


# Boden eines Welt-Stücks: Farbe je Landschaft (weich überblendet) × passende Pixel-Textur
const GROUND_SHADER := """
shader_type spatial;
uniform sampler2D biome_col : source_color, filter_linear, repeat_disable;
uniform sampler2D biome_id : filter_nearest, repeat_disable;
uniform sampler2D t_grass : source_color, filter_nearest, repeat_enable;
uniform sampler2D t_dirt : source_color, filter_nearest, repeat_enable;
uniform sampler2D t_cliff : source_color, filter_nearest, repeat_enable;
uniform sampler2D t_water : source_color, filter_nearest, repeat_enable;
uniform sampler2D t_sand : source_color, filter_nearest, repeat_enable;
uniform sampler2D t_snow : source_color, filter_nearest, repeat_enable;
uniform float pl_ground = 0.0;
uniform sampler2D cloud_noise : filter_linear, repeat_enable;
uniform vec2 camp;
uniform float cloud_amt = 0.35;
varying vec3 wp;
varying vec3 wn;
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float lum(vec3 c) { return dot(c, vec3(0.333)); }
vec3 mat_ref(int id) {
	if (id == 1) return vec3(0.78, 0.7, 0.45);
	if (id == 2) return vec3(0.46, 0.42, 0.39);
	if (id == 3) return vec3(0.92, 0.94, 0.96);
	if (id == 4) return vec3(0.15, 0.3, 0.5);
	return vec3(0.33, 0.55, 0.26);
}
vec3 mat_tex(int id, vec2 uv) {
	if (id == 1) return texture(t_dirt, uv).rgb;
	if (id == 2) return mix(texture(t_dirt, uv * 0.7).rgb, texture(t_cliff, uv * 0.25).rgb, 0.25);
	if (id == 3) return vec3(0.75 + 0.25 * lum(texture(t_dirt, uv * 0.5).rgb));
	if (id == 4) return texture(t_water, uv + vec2(TIME * 0.05, TIME * 0.02)).rgb;
	return texture(t_grass, uv).rgb;
}
void fragment() {
	vec2 px = wp.xz * 32.0;
	vec2 uv = wp.xz;
	// UV im Stück: 32 Felder à 64 px, Textur hat 1 Feld Rand
	vec2 tuv = (UV * 32.0 + 1.0) / 34.0;
	vec3 base = texture(biome_col, tuv).rgb;
	vec2 jit = (vec2(hash(floor(px / 16.0)), hash(floor(px / 16.0) + 7.0)) - 0.5) * 0.9 / 34.0;
	int id = int(texture(biome_id, tuv + jit).r * 255.0 + 0.5);
	vec3 t = mat_tex(id, uv);
	vec3 c = base * (0.45 + 0.9 * lum(t) / 0.45);
	if (pl_ground > 0.5) {
		// PixelLab-Kacheln: eigene Farben behalten, nur leicht zur Landschaft hin tönen
		vec2 puv = wp.xz;
		vec3 pt = texture(t_grass, puv).rgb;
		if (id == 1) pt = (base.r > base.g * 1.05) ? texture(t_sand, puv).rgb : texture(t_dirt, puv).rgb;
		if (id == 2) pt = texture(t_cliff, puv).rgb;
		if (id == 3) pt = texture(t_snow, puv).rgb;
		if (id == 4) {
			pt = texture(t_water, puv * 0.5 + vec2(TIME * 0.03, TIME * 0.012)).rgb;
			pt = mix(vec3(lum(pt)), pt, 0.55) * vec3(0.72, 0.82, 0.92);   // knalliges Türkis dämpfen
		}
		vec3 tint = clamp(base / max(vec3(0.05), mat_ref(id)), vec3(0.55), vec3(1.5));
		c = pt * mix(vec3(1.0), tint, 0.55);
	}
	vec3 em = vec3(0.0);
	if (id == 4) {
		float w = sin(px.x * 0.05 + TIME * 1.3) * sin(px.y * 0.07 - TIME * 0.9);
		c = base * (0.85 + 0.25 * lum(t)) + vec3(0.06, 0.09, 0.12) * smoothstep(0.6, 0.95, w);
		em = base * 0.08;
	}
	// Klippen: steile Hänge werden Fels
	float steep = smoothstep(0.93, 0.8, wn.y);
	if (id != 4 && steep > 0.0) {
		vec3 rock = mix(texture(t_cliff, uv * 0.5).rgb, texture(t_dirt, uv).rgb, 0.4) * vec3(0.72, 0.68, 0.64);
		if (id == 3) rock = mix(rock, vec3(0.85, 0.9, 0.95), 0.35);
		c = mix(c, rock, steep);
	}
	// Klippenkante leicht aufhellen (wirkt plastischer)
	c *= 1.0 + 0.1 * smoothstep(0.99, 0.95, wn.y) * (1.0 - steep);
	// Dorfwiese etwas heller
	float dv = length(px - camp);
	if (dv < 420.0) { c = mix(c, c * vec3(1.08, 1.06, 0.9), smoothstep(420.0, 320.0, dv)); }
	// ziehende Wolkenschatten
	vec2 cuv = wp.xz / 140.0 + vec2(TIME * 0.006, TIME * 0.0025);
	float cl = texture(cloud_noise, cuv).r;
	c *= 1.0 - cloud_amt * smoothstep(0.52, 0.68, cl);
	ALBEDO = c;
	EMISSION = em;
	ROUGHNESS = id == 4 ? 0.25 : 0.95;
	SPECULAR = id == 4 ? 0.6 : 0.3;
}
"""
# Material je Landschaft: 0 Gras, 1 Erde/Sand, 2 Fels, 3 Schnee, 4 Wasser
const BIOME_MAT := [4, 4, 1, 0, 0, 0, 0, 1, 1, 0, 0, 1, 3, 2, 2, 3, 4]
var ground_shader: Shader
var chunk_nodes := {}   # Vector2i -> {"root", "tall": [], "deco": []}


var ground_mats := []
var cloud_tex: NoiseTexture2D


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


# Boden-Gitter eines Stücks mit echten Höhen (33 × 33 Punkte, 2 m Abstand)
func _terrain_mesh(hs: PackedFloat32Array) -> ArrayMesh:
	var n: int = main.world.CHUNK
	var st := 64.0 * S
	var verts := PackedVector3Array()
	var uvs := PackedVector2Array()
	var norms := PackedVector3Array()
	verts.resize((n + 1) * (n + 1))
	uvs.resize(verts.size())
	norms.resize(verts.size())
	for j in n + 1:
		for i in n + 1:
			var idx := j * (n + 1) + i
			verts[idx] = Vector3(i * st, hs[idx], j * st)
			uvs[idx] = Vector2(float(i) / n, float(j) / n)
			var hl: float = hs[j * (n + 1) + maxi(i - 1, 0)]
			var hr: float = hs[j * (n + 1) + mini(i + 1, n)]
			var hu: float = hs[maxi(j - 1, 0) * (n + 1) + i]
			var hd: float = hs[mini(j + 1, n) * (n + 1) + i]
			norms[idx] = Vector3(hl - hr, 2.0 * st, hu - hd).normalized()
	var ind := PackedInt32Array()
	for j in n:
		for i in n:
			var a := j * (n + 1) + i
			ind.append_array([a, a + 1, a + n + 1, a + 1, a + n + 2, a + n + 1])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_TEX_UV] = uvs
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_INDEX] = ind
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m


func _ground_setup() -> void:
	ground_shader = Shader.new()
	ground_shader.code = GROUND_SHADER


func _on_chunk_loaded(k: Vector2i, data: Dictionary) -> void:
	if chunk_nodes.has(k):
		_on_chunk_unloaded(k)
	var WG = main.world.WorldGen
	var root := Node3D.new()
	add_child(root)
	var bio: PackedByteArray = data["biomes"]
	var col_img := Image.create(34, 34, false, Image.FORMAT_RGB8)
	var id_img := Image.create(34, 34, false, Image.FORMAT_R8)
	var rr := RandomNumberGenerator.new()
	rr.seed = hash(k)
	for j in 34:
		for i in 34:
			var b: int = bio[j * 34 + i]
			var c: Color = WG.COLORS[b]
			c = c.darkened(rr.randf() * 0.06)
			col_img.set_pixel(i, j, c)
			id_img.set_pixel(i, j, Color8(BIOME_MAT[b], 0, 0))
	var mat := ShaderMaterial.new()
	mat.shader = ground_shader
	mat.set_shader_parameter("biome_col", ImageTexture.create_from_image(col_img))
	mat.set_shader_parameter("biome_id", ImageTexture.create_from_image(id_img))
	mat.set_shader_parameter("t_grass", tex("t_grass"))
	mat.set_shader_parameter("t_dirt", tex("t_dirt"))
	mat.set_shader_parameter("t_cliff", tex("t_cliff"))
	mat.set_shader_parameter("t_water", tex("t_water"))
	if has_pl("t_sand"):
		mat.set_shader_parameter("t_sand", tex("t_sand"))
	if has_pl("t_snow"):
		mat.set_shader_parameter("t_snow", tex("t_snow"))
	mat.set_shader_parameter("pl_ground", 1.0 if has_pl("t_grass") else 0.0)
	mat.set_shader_parameter("camp", main.world.camp_pos)
	mat.set_shader_parameter("cloud_noise", _cloud_tex())
	ground_mats.append(mat)
	var mi := MeshInstance3D.new()
	mi.mesh = _terrain_mesh(data["heights"])
	var o: Vector2 = Vector2(k) * main.world.CHUNK_PX
	mi.position = Vector3(o.x * S, 0, o.y * S)
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)
	# Pflanzen und Felsen
	var tl := []
	var dl := []
	var deco_on: bool = int(Settings.values.get("quality", 2)) >= 1
	for pr in data["props"]:
		var p: Vector2 = pr[0]
		var kind: String = pr[1]
		var rnd: float = pr[3]
		var pos := to3(p)
		var sp: Sprite3D = null
		var is_tall := true
		match kind:
			"tree":
				sp = spr("pine%d" % int(rnd * 3.0), pos, 1, 0.85 + rnd * 0.3, true, root) if rnd < 0.7 else spr("oak%d" % int(fmod(rnd * 7.0, 2.0)), pos, 1, 0.85, true, root)
			"oak":
				sp = spr("oak%d" % int(rnd * 2.0), pos, 1, 0.85 + rnd * 0.25, true, root)
			"darktree":
				if has_pl("darktree"):
					sp = spr("darktree", pos, 1, 0.95 + rnd * 0.3, true, root)
					sp.modulate = Color(0.8, 0.85, 0.85)
				else:
					sp = spr("pine%d" % int(rnd * 3.0), pos, 1, 0.95 + rnd * 0.3, true, root)
					sp.modulate = Color(0.42, 0.55, 0.5)
			"swamptree":
				sp = spr("deadtree", pos, 1, 0.8 + rnd * 0.3, true, root)
				sp.modulate = Color(0.55, 0.7, 0.5)
			"deadtree":
				sp = spr("deadtree", pos, 1, 0.8 + rnd * 0.3, true, root)
			"jungletree":
				sp = spr("jungletree", pos, 1, 0.9 + rnd * 0.35, true, root)
			"snowtree":
				sp = spr("snowpine%d" % int(rnd * 3.0), pos, 1, 0.85 + rnd * 0.3, true, root)
			"cactus":
				sp = spr("cactus", pos, 1, 0.9 + rnd * 0.3, true, root)
			"rock":
				sp = spr("rock", pos, 1, pr[2] / 11.0, true, root)
				is_tall = false
			"snowrock":
				sp = spr("rock", pos, 1, pr[2] / 11.0, true, root)
				sp.modulate = Color(0.9, 0.95, 1.05)
				is_tall = false
			"bush":
				sp = spr("bush%d" % int(rnd * 3.0), pos, 1, 1.1, false, root)
				is_tall = false
			"grass":
				sp = spr("grass%d" % int(rnd * 4.0), pos, 1, 1.0, false, root)
				is_tall = false
				dl.append(sp)
			"reed":
				sp = spr("reed", pos, 1, 1.0, false, root)
				is_tall = false
				dl.append(sp)
			"bones":
				sp = spr("bones", pos, 1, 1.0, false, root)
				is_tall = false
		if sp == null:
			continue
		if is_tall:
			tl.append(sp)
			tall.append(sp)
		if kind == "grass" or kind == "reed":
			sp.visible = deco_on
			deco_sprites.append(sp)
	# Orte
	for pi in data.get("pois", []):
		_build_poi(pi, root, tl)
	chunk_nodes[k] = {"root": root, "tall": tl, "deco": dl}


var poi_chests := {}   # Ort-id -> Truhen-Sprite


func _build_poi(pi: Dictionary, root: Node3D, tl: Array) -> void:
	var c: Vector2 = pi["pos"]
	var id: String = pi["id"]
	match str(pi["kind"]):
		"ruine":
			for q in pi["pillars"]:
				var sp := spr("pillar", to3(q), 1, 1.25, true, root)
				sp.modulate = Color(0.85, 0.85, 0.8)
				tl.append(sp)
				tall.append(sp)
			for i in 5:
				spr("bones" if i % 2 == 0 else "rock", to3(c + Vector2.RIGHT.rotated(i * 1.3) * 70.0), 1, 1.0, false, root)
			poi_chests[id] = spr("chest", to3(c), 1, 1.3, true, root)
		"lager":
			for i in 3:
				var tp := c + Vector2.RIGHT.rotated(i * 2.09 - 1.57) * 130.0
				tl.append(spr("tent", to3(tp), 1, 1.4, true, root))
				tall.append(tl[-1])
			spr("campfire", to3(c), 1, 1.3, true, root)
			var fl := OmniLight3D.new()
			fl.light_color = Color(1, 0.55, 0.2)
			fl.omni_range = 7.0
			fl.light_energy = 2.2
			fl.position = to3(c, 0.8)
			root.add_child(fl)
			for i in 3:
				spr("crate", to3(c + Vector2(-70 + i * 24, 70)), 1, 1.1, true, root)
			poi_chests[id] = spr("chest", to3(c + Vector2(0, 40)), 1, 1.3, true, root)
		"schrein":
			var sp := spr("shrine", to3(c), 1, 1.35, true, root)
			glow_spr(sp, "shrine_glow", 5.0)
			var l := OmniLight3D.new()
			l.light_color = Color(1, 0.85, 0.5)
			l.omni_range = 5.0
			l.light_energy = 1.6
			l.position = to3(c, 1.6)
			root.add_child(l)
			root.add_child(_particles(to3(c, 0.3), Color(1, 0.85, 0.45), 16, 0.05, Vector3(1.2, 0.2, 1.2), Vector3(0, 0.6, 0), 3.0, 5.0))
		"truhe":
			spr("bones", to3(c + Vector2(-40, 18)), 1, 1.0, false, root)
			spr("rock", to3(c + Vector2(36, -12)), 1, 1.2, false, root)
			poi_chests[id] = spr("chest", to3(c), 1, 1.3, true, root)


func _sync_pois() -> void:
	for id in poi_chests.keys():
		var sp = poi_chests[id]
		if not is_instance_valid(sp):
			poi_chests.erase(id)
			continue
		(sp as Sprite3D).texture = tex("chest_open") if main.world.poi_done.has(id) else tex("chest")


func _on_chunk_unloaded(k: Vector2i) -> void:
	if not chunk_nodes.has(k):
		return
	var cn: Dictionary = chunk_nodes[k]
	for sp in cn["tall"]:
		tall.erase(sp)
	for sp in cn["deco"]:
		deco_sprites.erase(sp)
	var gmi: MeshInstance3D = cn["root"].get_child(0)
	ground_mats.erase(gmi.material_override)
	(cn["root"] as Node).queue_free()
	chunk_nodes.erase(k)


# Pixel-Bild als stehende Figur (Billboard), unten auf dem Boden
func spr(n: String, pos: Vector3, frames: int = 1, scale: float = 1.0, shadow: bool = true, parent: Node = null) -> Sprite3D:
	var s := Sprite3D.new()
	var tx := tex(n)
	s.texture = tx
	s.hframes = frames
	s.pixel_size = PX * scale
	s.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	s.shaded = true
	s.double_sided = true
	s.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	s.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if tx != null:
		s.offset = Vector2(0, tx.get_height() / 2.0)
		if pl_info.has(n):
			var pi: Dictionary = pl_info[n]
			s.offset = Vector2(0, float(pi["h"]) / 2.0 - (float(pi["h"]) - float(pi["foot"])))
			s.pixel_size *= float(PL_MAP[n][1]) / float(pi["used_h"])
	s.position = pos
	if parent != null:
		parent.add_child(s)
	else:
		add_child(s)
	return s


# Leuchtende Teile eines Bildes (Augen, Glut, Rune)
func glow_spr(base: Sprite3D, n: String, energy: float = 6.0) -> Sprite3D:
	var gt := tex(n)
	if gt == null:
		return null
	if base.texture != null and base.texture.get_size() != gt.get_size():
		return null   # Grundbild wurde durch PixelLab ersetzt: alte Leucht-Ebene passt nicht mehr
	var g := Sprite3D.new()
	g.texture = gt
	g.hframes = base.hframes
	g.pixel_size = base.pixel_size
	g.offset = base.offset
	g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_texture = gt
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	m.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	m.billboard_keep_scale = true
	m.emission_enabled = true
	m.emission_texture = gt
	m.emission = Color(1, 1, 1)
	m.emission_energy_multiplier = energy
	g.material_override = m
	g.position = Vector3(0, 0, 0.02)
	base.add_child(g)
	return g


func _tex_mat(n: String, tint: Color = Color.WHITE) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = tex(n)
	m.albedo_color = tint
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.roughness = 0.95
	if PL_TEX.has(n) and has_pl(n):
		m.uv1_scale = Vector3(0.5, 0.5, 0.5)   # PixelLab-Fläche: 64 px auf 2 m
	return m


func _box(size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.position = pos
	mi.material_override = mat
	add_child(mi)
	return mi


func _props() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	var w = main.world
	for o in w.obstacles:
		var p: Vector2 = o[0]
		var r: float = o[1]
		if o[2] == "tree":
			if rng.randf() < 0.6:
				tall.append(spr("pine%d" % rng.randi_range(0, 2), to3(p), 1, clampf(r / 22.0, 0.8, 1.1)))
			else:
				tall.append(spr("oak%d" % rng.randi_range(0, 1), to3(p), 1, clampf(r / 24.0, 0.75, 1.0)))
	# Beerensträucher
	for b in w.bushes:
		spr("bush%d" % rng.randi_range(0, 2), to3(b), 1, 1.2)
	spr("alchemy", to3(w.stations["alchemie"]), 1, 1.3)
	spr("anvil", to3(w.stations["schmieden"]), 1, 1.3)
	# Knochenkreis um den Drachenhorst
	for i in 18:
		var a := float(i) / 18.0 * TAU
		tall.append(spr("pillar", to3(w.dragon_pos + Vector2.RIGHT.rotated(a) * 330.0), 1, 1.1))


func _village() -> void:
	var w = main.world
	var plank := _tex_mat("t_plank")
	var stone := _tex_mat("t_wall")
	var roof := _tex_mat("t_roof")
	var glow := StandardMaterial3D.new()
	glow.albedo_color = Color(1, 0.7, 0.35)
	glow.emission_enabled = true
	glow.emission = Color(1, 0.65, 0.3)
	glow.emission_energy_multiplier = 3.0
	var door := StandardMaterial3D.new()
	door.albedo_color = Color(0.16, 0.1, 0.07)
	# Lager
	for i in 3:
		spr("crate", to3(w.storage_pos + Vector2(-22 + i * 22, (i % 2) * 8)), 1, 1.1)
	# Laternen
	for off in [Vector2(-150, -90), Vector2(160, 90), Vector2(-60, 170)]:
		var lp: Vector2 = w.camp_pos + off
		var ls := spr("lantern", to3(lp))
		glow_spr(ls, "lantern_glow", 5.0)
		var l := OmniLight3D.new()
		l.light_color = Color(1, 0.75, 0.45)
		l.omni_range = 6.0
		l.position = to3(lp, 1.9)
		add_child(l)
		night_lights.append(l)
	spr("sign", to3(w.camp_pos + Vector2(330, 110)))
	for i in 4:
		spr("fence", to3(w.camp_pos + Vector2(-330 + i * 34, 230)))
	# Lagerfeuer
	var fp := to3(w.camp_pos)
	spr("campfire", fp, 1, 1.3)
	fire_light = OmniLight3D.new()
	fire_light.light_color = Color(1, 0.55, 0.2)
	fire_light.omni_range = 8.0
	fire_light.shadow_enabled = true
	fire_light.position = fp + Vector3(0, 0.7, 0)
	add_child(fire_light)
	add_child(_particles(fp + Vector3(0, 0.3, 0), Color(1, 0.55, 0.15), 40, 0.1, Vector3(0.15, 0.05, 0.15), Vector3(0, 1.6, 0), 0.7, 5.0))
	add_child(_particles(fp + Vector3(0, 0.4, 0), Color(1, 0.8, 0.4), 18, 0.04, Vector3(0.2, 0.1, 0.2), Vector3(0, 2.5, 0), 1.8, 8.0))


func _waystones() -> void:
	for wsn in main.world.waystones:
		var s := spr("waystone", to3(wsn.position), 1, 1.2)
		var g := glow_spr(s, "waystone_on_glow", 5.0)
		var l := OmniLight3D.new()
		l.light_color = Color(0.45, 0.7, 1.0)
		l.omni_range = 4.5
		l.light_energy = 1.4
		l.position = to3(wsn.position, 1.4)
		add_child(l)
		stones[wsn.id] = {"spr": s, "glow": g, "light": l}


func _effects() -> void:
	var c := to3(main.world.camp_pos)
	fireflies = _particles(c + Vector3(6, 1.2, 0), Color(0.8, 1.0, 0.4), 70, 0.05, Vector3(16, 1.0, 14), Vector3(0, 0.1, 0), 6.0, 6.0)
	add_child(fireflies)
	# Asche, die im Drachenhorst herabrieselt
	var d := to3(main.world.dragon_pos)
	add_child(_particles(d + Vector3(-6, 4, 0), Color(1, 0.45, 0.15), 120, 0.05, Vector3(22, 3, 18), Vector3(0.2, -0.3, 0), 8.0, 4.0))


func _particles(pos: Vector3, col: Color, amount: int, size: float, box: Vector3, vel: Vector3, life: float, energy: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.position = pos
	p.amount = amount
	p.lifetime = life
	p.preprocess = life
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = box
	p.direction = vel.normalized() if vel.length() > 0 else Vector3.UP
	p.initial_velocity_min = vel.length() * 0.5
	p.initial_velocity_max = vel.length()
	p.spread = 25.0
	p.gravity = Vector3.ZERO
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.2
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.albedo_color = col
	m.emission_enabled = true
	m.emission = col
	m.emission_energy_multiplier = energy
	m.vertex_color_use_as_albedo = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	q.material = m
	p.mesh = q
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	p.color_ramp = g
	return p


# ---------- Tag und Nacht ----------
# Stimmungen: [Sonnenwinkel, Sonnenfarbe, Sonnenkraft, Himmel oben, Horizont, Umgebungslicht, Umgebungskraft, Nebelfarbe, Lampen]
const MOODS := {
	"nacht": [Vector3(-48, 35, 0), Color(0.66, 0.76, 1.0), 0.95, Color(0.03, 0.05, 0.12), Color(0.12, 0.16, 0.3), Color(0.4, 0.46, 0.7), 1.05, Color(0.14, 0.17, 0.28), 3.0],
	"morgen": [Vector3(-20, 70, 0), Color(1.0, 0.75, 0.6), 1.1, Color(0.25, 0.3, 0.55), Color(0.9, 0.65, 0.5), Color(0.45, 0.42, 0.55), 0.5, Color(0.55, 0.45, 0.5), 0.8],
	"tag": [Vector3(-52, -30, 0), Color(1.0, 0.95, 0.85), 1.5, Color(0.3, 0.45, 0.75), Color(0.7, 0.78, 0.85), Color(0.6, 0.65, 0.75), 0.6, Color(0.6, 0.66, 0.75), 0.0],
	"abend": [Vector3(-18, -60, 0), Color(1.0, 0.62, 0.38), 1.3, Color(0.16, 0.14, 0.3), Color(0.85, 0.45, 0.3), Color(0.38, 0.33, 0.5), 0.55, Color(0.5, 0.36, 0.42), 2.2],
}
# Ablauf über den Tag: [Tageszeit, Stimmung]
const TIMELINE := [[0.0, "nacht"], [0.2, "nacht"], [0.27, "morgen"], [0.36, "tag"], [0.66, "tag"], [0.74, "abend"], [0.82, "nacht"], [1.0, "nacht"]]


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
	var span: float = maxf(0.0001, b[0] - a[0])
	var k: float = clampf((time_of_day - a[0]) / span, 0.0, 1.0)
	var ma: Array = MOODS[a[1]]
	var mb: Array = MOODS[b[1]]
	# Gebiet: Dunkelwald und Sumpf düster, beim Drachenhorst rötlich (weich überblendet)
	var w = main.world
	var bio: int = w.biome_at(main.player.position)
	var g_want := 0.0
	if bio == w.WorldGen.DUNKELWALD:
		g_want = 0.8
	elif bio == w.WorldGen.SUMPF:
		g_want = 0.5
	gloom_cur = move_toward(gloom_cur, g_want, frame_dt * 0.4)
	var gloom: float = gloom_cur
	var ember: float = (1.0 - smoothstep(1500.0, 4000.0, main.player.position.distance_to(w.dragon_pos))) * 0.6
	# Mond: nachts Wolken-Schatten schwächer
	var cloud_k: float = 0.35 * clampf(lerpf(ma[2], mb[2], k) / 1.5, 0.3, 1.0)
	for gm in ground_mats:
		(gm as ShaderMaterial).set_shader_parameter("cloud_amt", cloud_k)
	var ra: Vector3 = ma[0]
	var rb: Vector3 = mb[0]
	sun.rotation_degrees = ra.lerp(rb, k)
	var sc: Color = (ma[1] as Color).lerp(mb[1], k)
	sun.light_color = sc.lerp(Color(1.0, 0.5, 0.35), ember * 0.6)
	sun.light_energy = lerpf(ma[2], mb[2], k) * (1.0 - gloom * 0.5)
	sky_mat.sky_top_color = (ma[3] as Color).lerp(mb[3], k).lerp(Color(0.12, 0.04, 0.03), ember * 0.6)
	sky_mat.sky_horizon_color = (ma[4] as Color).lerp(mb[4], k).lerp(Color(0.5, 0.15, 0.08), ember * 0.6)
	sky_mat.ground_horizon_color = sky_mat.sky_horizon_color.darkened(0.4)
	env.ambient_light_color = (ma[5] as Color).lerp(mb[5], k).lerp(Color(0.4, 0.2, 0.18), ember * 0.5)
	env.ambient_light_energy = lerpf(ma[6], mb[6], k) * (1.0 - gloom * (0.2 if is_night() else 0.45))
	var fogc: Color = (ma[7] as Color).lerp(mb[7], k)
	fogc = fogc.lerp(Color(0.08, 0.12, 0.1), gloom * 0.7).lerp(Color(0.45, 0.16, 0.1), ember * 0.7)
	env.fog_light_color = fogc
	env.volumetric_fog_albedo = fogc.lightened(0.3)
	env.volumetric_fog_density = (0.003 + gloom * 0.008) * (0.5 if is_night() else 1.0)
	var lamp: float = lerpf(ma[8], mb[8], k)
	for l in night_lights:
		l.light_energy = lamp
	fireflies.emitting = is_night()


# ---------- Jedes Bild ----------
func _process(delta: float) -> void:
	if main == null:
		return
	t += delta
	frame_dt = 0.0 if get_tree().paused else delta
	if not get_tree().paused:
		time_of_day = fmod(time_of_day + delta / Settings.day_length(), 1.0)
	if fire_light:
		fire_light.light_energy = 2.6 + sin(t * 13.0) * 0.35 + sin(t * 7.3) * 0.25
	apply_light()
	_sync_bodies()
	_sync_shots()
	_sync_loot()
	_sync_herbs()
	_sync_pois()
	_sync_stones()
	_sync_village(delta)
	_fade_occluders()
	_draw_fx()
	if not get_tree().paused:
		vfx.update(main.player, delta)
	_place_camera(delta)


func _place_camera(delta: float) -> void:
	var p = main.player
	var want := to3(p.position)
	# Kamera bleibt innerhalb der Karte
	var bd: Rect2 = main.world.bounds
	want.x = clampf(want.x, bd.position.x * S + 12.0, bd.end.x * S - 12.0)
	want.z = clampf(want.z, bd.position.y * S + 6.0, bd.end.y * S - 2.0)
	cam_target = cam_target.lerp(want, clampf(delta * 6.0, 0.0, 1.0))
	shake = maxf(0.0, shake - delta * 2.5)
	var sh := Vector3(randf_range(-1, 1), randf_range(-1, 1), 0) * shake * 0.25
	cam.position = cam_target + Vector3(0, 15.5, 21.0) + sh
	cam.look_at(cam_target + Vector3(0, 0.8, 0) + sh)


# Bäume vor dem Helden werden durchsichtig, damit man ihn immer sieht
func _fade_occluders() -> void:
	var hp: Vector3 = to3(main.player.position)
	for s in tall:
		var d: Vector3 = s.position - hp
		var hide: bool = d.z > -0.3 and d.z < 6.0 and absf(d.x) < 2.4
		var faded: bool = s.alpha_cut == SpriteBase3D.ALPHA_CUT_DISABLED
		if hide == faded:
			continue
		s.alpha_cut = SpriteBase3D.ALPHA_CUT_DISABLED if hide else SpriteBase3D.ALPHA_CUT_DISCARD
		var c: Color = s.modulate
		c.a = 0.35 if hide else 1.0
		s.modulate = c


func add_shake(a: float) -> void:
	if Settings.values["shake"]:
		shake = minf(1.0, shake + a)


# Grafikqualität: 0 = niedrig (schnell), 1 = mittel, 2 = hoch (alle Effekte)
func apply_quality(q: int, dof: bool) -> void:
	sun.shadow_enabled = q >= 1
	sun.directional_shadow_max_distance = 55.0 if q >= 2 else 35.0
	fire_light.shadow_enabled = q >= 2
	env.ssao_enabled = q >= 2
	env.volumetric_fog_enabled = q >= 2
	env.glow_enabled = q >= 1
	attrs.dof_blur_far_enabled = dof and q >= 1
	attrs.dof_blur_near_enabled = dof and q >= 1
	get_viewport().scaling_3d_scale = 1.0 if q >= 1 else 0.75
	for s in deco_sprites:
		s.visible = q >= 1


func _look_of(n) -> Array:
	if n == main.player:
		var ps: Array = Data.PLAYER["sprite"]
		return [n.sprite_name(), ps[1], ps[2]]
	if n.is_in_group("npcs"):
		return Data.ROLES[n.role]["sprite"]
	return Data.ENEMIES[n.type_id].get("sprite", ["goblin", 2, 1.0])


func _sync_bodies() -> void:
	var seen := {}
	var list: Array = [main.player]
	list.append_array(get_tree().get_nodes_in_group("npcs"))
	list.append_array(get_tree().get_nodes_in_group("enemies"))
	for n in list:
		var id: int = n.get_instance_id()
		seen[id] = true
		if not bodies.has(id):
			var look: Array = _look_of(n)
			var s := spr(look[0], to3(n.position), look[1], look[2])
			var g := glow_spr(s, look[0] + "_glow", 6.0)
			bodies[id] = {"spr": s, "glow": g, "h": s.texture.get_height() * s.pixel_size if s.texture else 1.5, "last": n.position, "walk": 0.0}
		var b: Dictionary = bodies[id]
		if (n == main.player or n.is_in_group("npcs")) and "race" in n and b.get("dirkey", "") != _dir_key(n):
			b["dirkey"] = _dir_key(n)
			var dt: Dictionary = HeroLook.dir_textures(str(n.race), _gender_of(n))
			b["dirs"] = dt
			if not dt.is_empty():
				var ds: Sprite3D = b["spr"]
				ds.hframes = 1
				ds.frame = 0
				ds.flip_h = false
				ds.texture = dt["south"]
				ds.offset = Vector2(0, float(dt["h"]) / 2.0 - (float(dt["h"]) - float(dt["foot"])))
				ds.pixel_size = PX * PL_SCALE * float(RACE_SIZE.get(str(n.race), 1.0)) * (0.62 if n.is_in_group("npcs") and n.is_child() else 1.0)
				b["h"] = float(dt["foot"]) * ds.pixel_size
				b["look"] = n.look_key()
		if not (b.get("dirs", {}) as Dictionary).is_empty():
			pass
		elif n == main.player and b.get("look", "") != n.look_key():
			# Aussehen gewechselt (Charakter-Editor): neues Bild zusammensetzen
			b["look"] = n.look_key()
			(b["spr"] as Sprite3D).texture = n.look_texture()
		elif n.is_in_group("npcs") and "look" in n and not n.look.is_empty() and b.get("look", "") != n.look_key():
			# Dorfbewohner: eigenes Aussehen; Kinder sind kleiner
			b["look"] = n.look_key()
			var ns: Sprite3D = b["spr"]
			var nt: Texture2D = HeroLook.texture(n.race, n.look)
			ns.texture = nt
			ns.hframes = int(Data.PLAYER["sprite"][1])
			ns.offset = Vector2(0, nt.get_height() / 2.0)
			ns.pixel_size = PX * (0.62 if n.is_child() else 1.0)
			b["h"] = nt.get_height() * ns.pixel_size
		# Weit entfernte Figuren nicht zeichnen (spart Rechenzeit)
		var far: bool = absf(n.position.x * S - cam_target.x) > 34.0 or absf(n.position.y * S - cam_target.z) > 26.0
		var sp: Sprite3D = b["spr"]
		if far:
			sp.visible = false
			b["last"] = n.position
			continue
		sp.visible = true
		_update_body(n, b)
	for id in bodies.keys():
		if not seen.has(id):
			var b: Dictionary = bodies[id]
			(b["spr"] as Sprite3D).queue_free()
			bodies.erase(id)


const PL_SCALE := 0.95   # Größe der PixelLab-Figuren
const RACE_SIZE := {"mensch": 1.0, "elf": 1.04, "zwerg": 0.75, "ork": 1.1}


func _dir_key(n) -> String:
	var kid: bool = n.is_in_group("npcs") and n.is_child()
	return str(n.race) + "_" + _gender_of(n) + ("k" if kid else "")


func _gender_of(n) -> String:
	if n == main.player:
		return str(n.look.get("gender", "m"))
	return str(n.gender) if "gender" in n else "m"


func _update_body(n, b: Dictionary) -> void:
	var s: Sprite3D = b["spr"]
	var pos: Vector2 = n.position
	var moved: float = pos.distance_to(b["last"])
	var step: Vector2 = pos - (b["last"] as Vector2)
	b["last"] = pos
	s.position = to3(pos)
	var face := Vector2.RIGHT
	if n == main.player:
		face = n.facing
	elif "face" in n:
		face = n.face
	var dirs: Dictionary = b.get("dirs", {})
	if not dirs.is_empty():
		# Figur in 4 Richtungen: Bild nach Blick- oder Laufrichtung wählen
		var look_dir: Vector2 = step if moved > 0.4 and n != main.player else face
		s.texture = dirs[HeroLook.dir_name(look_dir)]
	elif absf(face.x) > 0.15:
		s.flip_h = face.x < 0.0
	# Laufen: Bilder wechseln
	if moved > 0.4:
		b["walk"] = float(b["walk"]) + moved * 0.06
	var frames: int = s.hframes
	if frames > 1:
		s.frame = int(b["walk"]) % frames if moved > 0.4 else 0
	var has_dirs: bool = not dirs.is_empty()
	var col := Color(1, 1, 1)
	var squash := 1.0
	if n == main.player:
		if n.hurt_flash > 0.0:
			col = Color(2.0, 0.6, 0.6)
		elif n.dodge_t >= 0.0:
			col = Color(0.7, 0.9, 1.6)
		elif n.perfect_flash > 0.0:
			col = Color(2.0, 1.7, 0.9)
		if n.downed:
			col = Color(0.4, 0.4, 0.45)
			squash = 0.35
		if (n.atk_t >= 0.0 or n.ab.spin_t > 0.0) and not has_dirs:
			s.frame = 2
		if n.ab.stone_t > 0.0:
			col = col * Color(0.85, 0.8, 0.75)
		if n.ab.hidden_t > 0.0:
			col.a = 0.3
	elif n.is_in_group("npcs"):
		if n.flash > 0.0:
			col = Color(2.0, 0.7, 0.7)
		s.visible = n.visible and not n.downed
		var lying: bool = "sleeping" in n and n.sleeping
		if lying:
			# im Bett: nur sichtbar, wenn der Held im selben Haus ist (Dach ausgeblendet)
			s.visible = main.settlement != null and main.settlement.house_at(main.player.position) == n.home and n.home >= 0
			s.billboard = BaseMaterial3D.BILLBOARD_DISABLED
			s.rotation = Vector3(-PI / 2.0, 0, 0)
			s.position = to3(pos + Vector2(0, 14), 0.42)
			s.frame = 0
			s.scale = Vector3(0.55, 0.55, 0.55)
			s.modulate = Color(0.85, 0.85, 0.95)
			return
		elif s.billboard != BaseMaterial3D.BILLBOARD_FIXED_Y:
			s.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
			s.rotation = Vector3.ZERO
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
		if n.legendary and n.enraged:
			col = col * Color(1.3, 0.8, 0.7)
	s.modulate = col
	# Lebendig wirken: im Stand leicht atmen und wippen, beim Laufen kleine Hüpfer.
	# Jede Figur hat ihren eigenen Takt, damit nicht alle gleichzeitig wippen.
	var sx := 1.0
	var lift := 0.0
	var alive: bool = squash > 0.9 and not (("hp" in n) and float(n.hp) <= 0.0)
	if alive and Settings.get_bob():
		var ph: float = float(n.get_instance_id() % 997) * 0.37
		if moved > 0.4:
			var hop: float = absf(sin(float(b["walk"]) * PI))
			lift = hop * 0.07
			squash *= 1.0 + (hop - 0.5) * 0.06
		else:
			var w: float = sin(t * 3.4 + ph)
			squash *= 1.0 + w * 0.045
			sx = 1.0 - w * 0.03
			lift = maxf(0.0, w) * 0.025
	s.position.y += lift
	s.scale = Vector3(sx, squash, 1)


# ---------- Dorf: Häuser, Felder, Palisade ----------
func _vmat(key: String) -> StandardMaterial3D:
	if village_mats.has(key):
		return village_mats[key]
	var m: StandardMaterial3D
	match key:
		"plank":
			m = _tex_mat("t_plank")
		"stone":
			m = _tex_mat("t_wall")
		"roof":
			m = _tex_mat("t_roof")
		"floor":
			m = _tex_mat("t_plank", Color(0.75, 0.65, 0.55))
		"soil":
			m = StandardMaterial3D.new()
			m.albedo_color = Color(0.3, 0.2, 0.12)
			m.roughness = 1.0
		"bed":
			m = StandardMaterial3D.new()
			m.albedo_color = Color(0.45, 0.3, 0.2)
		"pillow":
			m = StandardMaterial3D.new()
			m.albedo_color = Color(0.9, 0.88, 0.8)
		"glow":
			m = StandardMaterial3D.new()
			m.albedo_color = Color(1, 0.7, 0.35)
			m.emission_enabled = true
			m.emission = Color(1, 0.65, 0.3)
			m.emission_energy_multiplier = 3.0
		"scaffold":
			m = StandardMaterial3D.new()
			m.albedo_color = Color(0.62, 0.48, 0.3)
		_:
			m = StandardMaterial3D.new()
	village_mats[key] = m
	return m


func _hbox(parent: Node3D, size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.position = pos
	mi.material_override = mat
	parent.add_child(mi)
	return mi


const BLANKETS := [Color(0.55, 0.15, 0.18), Color(0.2, 0.35, 0.6), Color(0.3, 0.5, 0.25), Color(0.6, 0.45, 0.2)]


func _build_house(i: int, h: Dictionary) -> Dictionary:
	var st = main.settlement
	var r: Rect2 = h["rect"]
	var root := Node3D.new()
	add_child(root)
	var c := to3(r.get_center())
	var sx: float = r.size.x * S
	var sz: float = r.size.y * S
	var t: float = 10.0 * S   # Wanddicke
	var wh := 2.6
	var node := {"root": root, "state": "", "alpha": 1.0, "fade": []}
	if not h["built"]:
		# Baustelle: Fundament, Pfosten, Wände wachsen mit dem Fortschritt
		node["state"] = "bau"
		_hbox(root, Vector3(sx, 0.3, sz), c + Vector3(0, 0.15, 0), _vmat("stone"))
		for dx in [-1, 1]:
			for dz in [-1, 1]:
				_hbox(root, Vector3(0.18, wh + 0.6, 0.18), c + Vector3(dx * (sx / 2 - 0.1), (wh + 0.6) / 2, dz * (sz / 2 - 0.1)), _vmat("scaffold"))
		var walls := Node3D.new()
		walls.name = "waende"
		walls.position = c
		root.add_child(walls)
		_hbox(walls, Vector3(sx, wh, t), Vector3(0, wh / 2, -sz / 2 + t / 2), _vmat("plank"))
		_hbox(walls, Vector3(t, wh, sz), Vector3(-sx / 2 + t / 2, wh / 2, 0), _vmat("plank"))
		_hbox(walls, Vector3(t, wh, sz), Vector3(sx / 2 - t / 2, wh / 2, 0), _vmat("plank"))
		walls.scale = Vector3(1, maxf(0.02, float(h["progress"])), 1)
		node["walls"] = walls
		return node
	node["state"] = "fertig"
	# Boden, Wände mit Tür, Dach
	_hbox(root, Vector3(sx, 0.06, sz), c + Vector3(0, 0.03, 0), _vmat("floor"))
	_hbox(root, Vector3(sx, wh, t), c + Vector3(0, wh / 2, -sz / 2 + t / 2), _vmat("plank"))
	_hbox(root, Vector3(t, wh, sz), c + Vector3(-sx / 2 + t / 2, wh / 2, 0), _vmat("plank"))
	_hbox(root, Vector3(t, wh, sz), c + Vector3(sx / 2 - t / 2, wh / 2, 0), _vmat("plank"))
	var front_mat: StandardMaterial3D = _vmat("plank").duplicate()
	var roof_mat: StandardMaterial3D = _vmat("roof").duplicate()
	node["fade"] = [front_mat, roof_mat]
	var door_w: float = 44.0 * S
	var side: float = (sx - door_w) / 2.0
	var fz: float = c.z + sz / 2 - t / 2
	_hbox(root, Vector3(side, wh, t), Vector3(c.x - sx / 2 + side / 2, wh / 2, fz), front_mat)
	_hbox(root, Vector3(side, wh, t), Vector3(c.x + sx / 2 - side / 2, wh / 2, fz), front_mat)
	_hbox(root, Vector3(door_w, wh - 1.6, t), Vector3(c.x, 1.6 + (wh - 1.6) / 2, fz), front_mat)
	_hbox(root, Vector3(0.45, 0.45, 0.04), Vector3(c.x - sx * 0.32, 1.55, fz + t / 2 + 0.02), _vmat("glow"))
	_hbox(root, Vector3(0.45, 0.45, 0.04), Vector3(c.x + sx * 0.32, 1.55, fz + t / 2 + 0.02), _vmat("glow"))
	var pr := MeshInstance3D.new()
	var pm := PrismMesh.new()
	pm.size = Vector3(sx + 0.6, 1.8, sz + 0.6)
	pr.mesh = pm
	pr.position = c + Vector3(0, wh + 0.9, 0)
	pr.material_override = roof_mat
	root.add_child(pr)
	# Betten an der Rückwand
	for b in Data.HOUSE_BEDS:
		var br: Rect2 = st.bed_rect(i, b)
		var bc := to3(br.get_center())
		_hbox(root, Vector3(br.size.x * S, 0.3, br.size.y * S), bc + Vector3(0, 0.15, 0), _vmat("bed"))
		var bm := StandardMaterial3D.new()
		bm.albedo_color = BLANKETS[(i + b) % BLANKETS.size()]
		_hbox(root, Vector3(br.size.x * S - 0.06, 0.08, br.size.y * S * 0.62), bc + Vector3(0, 0.33, br.size.y * S * 0.17), bm)
		_hbox(root, Vector3(br.size.x * S - 0.12, 0.1, 0.22), bc + Vector3(0, 0.34, -br.size.y * S * 0.36), _vmat("pillow"))
	# kleiner Tisch in der Mitte
	_hbox(root, Vector3(0.8, 0.5, 0.5), c + Vector3(0, 0.25, sz * 0.18), _vmat("bed"))
	var l := OmniLight3D.new()
	l.light_color = Color(1, 0.6, 0.3)
	l.omni_range = 4.0
	l.position = Vector3(c.x, 1.6, fz + 0.8)
	root.add_child(l)
	night_lights.append(l)
	node["light"] = l
	var il := OmniLight3D.new()
	il.light_color = Color(1, 0.7, 0.45)
	il.omni_range = 3.5
	il.light_energy = 0.0
	il.position = c + Vector3(0, 1.8, 0)
	root.add_child(il)
	node["inner"] = il
	return node


func _set_alpha(m: StandardMaterial3D, a: float) -> void:
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA if a < 0.99 else BaseMaterial3D.TRANSPARENCY_DISABLED
	var c := m.albedo_color
	c.a = a
	m.albedo_color = c


func _sync_village(delta: float) -> void:
	var st = main.settlement
	if st == null:
		return
	var inside: int = st.house_at(main.player.position)
	for i in st.houses.size():
		var h: Dictionary = st.houses[i]
		var want := "fertig" if h["built"] else "bau"
		var node: Dictionary = house_nodes.get(i, {})
		if node.is_empty() or node["state"] != want:
			if not node.is_empty():
				if node.has("light"):
					night_lights.erase(node["light"])
				(node["root"] as Node3D).queue_free()
			node = _build_house(i, h)
			house_nodes[i] = node
		if want == "bau":
			(node["walls"] as Node3D).scale = Vector3(1, maxf(0.02, float(h["progress"])), 1)
			continue
		# Dach und Vorderwand ausblenden, wenn der Held drinnen ist
		var target := 0.07 if inside == i else 1.0
		var a: float = move_toward(float(node["alpha"]), target, delta * 4.0)
		if a != float(node["alpha"]):
			node["alpha"] = a
			for m in node["fade"]:
				_set_alpha(m, a)
		(node["inner"] as OmniLight3D).light_energy = 1.4 if inside == i else 0.0
	# Felder
	for i in st.fields.size():
		var f: Dictionary = st.fields[i]
		var fr: Rect2 = f["rect"]
		var fnode: Dictionary = field_nodes.get(i, {})
		if fnode.is_empty():
			var root := Node3D.new()
			add_child(root)
			var soil := _hbox(root, Vector3(fr.size.x * S, 0.06, fr.size.y * S), to3(fr.get_center(), 0.03), _vmat("soil"))
			fnode = {"root": root, "soil": soil, "crops": [], "stage": -1}
			field_nodes[i] = fnode
		var soil_mi: MeshInstance3D = fnode["soil"]
		soil_mi.scale = Vector3(maxf(0.05, float(f["progress"])) if not f["built"] else 1.0, 1, 1)
		var stage: int = -1
		if f["built"]:
			var g: float = f["growth"]
			stage = 2 if g >= 1.0 else (1 if g >= 0.4 else 0)
		if stage != int(fnode["stage"]):
			fnode["stage"] = stage
			for sp in fnode["crops"]:
				(sp as Node).queue_free()
			fnode["crops"] = []
			if stage >= 0:
				var y := fr.position.y + 14.0
				while y < fr.end.y - 6.0:
					var x := fr.position.x + 12.0
					while x < fr.end.x - 8.0:
						var cs := spr("crop%d" % stage, to3(Vector2(x, y), 0.06), 1, 1.0, false)
						remove_child(cs)
						(fnode["root"] as Node3D).add_child(cs)
						fnode["crops"].append(cs)
						x += 20.0
					y += 22.0
	# Palisade
	for i in st.wall.size():
		var w: Dictionary = st.wall[i]
		var a: Vector2 = w["a"]
		var b: Vector2 = w["b"]
		var total: int = maxi(1, int(a.distance_to(b) / 22.0))
		var cnt: int = total if w["built"] else int(total * float(w["progress"]))
		var wn: Dictionary = wall_nodes.get(i, {})
		if wn.is_empty():
			var root := Node3D.new()
			add_child(root)
			wn = {"root": root, "count": 0}
			wall_nodes[i] = wn
		if int(wn["count"]) == cnt:
			continue
		while int(wn["count"]) < cnt:
			var k: int = wn["count"]
			var p: Vector2 = a.lerp(b, (float(k) + 0.5) / float(total))
			var ps := spr("palisade", to3(p), 1, 1.0)
			remove_child(ps)
			(wn["root"] as Node3D).add_child(ps)
			wn["count"] = k + 1


func _sync_shots() -> void:
	var seen := {}
	for p in get_tree().get_nodes_in_group("projectiles"):
		var id: int = p.get_instance_id()
		seen[id] = true
		if not shots.has(id):
			var mi := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(0.06, 0.06, 0.6)
			mi.mesh = bm
			var m := StandardMaterial3D.new()
			m.albedo_color = Color(0.9, 0.85, 0.7)
			m.emission_enabled = true
			m.emission = Color(1, 0.9, 0.6)
			m.emission_energy_multiplier = 1.5
			mi.material_override = m
			add_child(mi)
			shots[id] = mi
		var mesh: MeshInstance3D = shots[id]
		mesh.position = to3(p.position, 1.0)
		var v: Vector2 = p.vel
		if v.length() > 0.1:
			mesh.look_at(mesh.position + Vector3(v.x, 0, v.y), Vector3.UP)
	for id in shots.keys():
		if not seen.has(id):
			(shots[id] as MeshInstance3D).queue_free()
			shots.erase(id)


func _sync_herbs() -> void:
	var seen := {}
	for h in main.world.herbs:
		var uid: int = int(h[3])
		seen[uid] = true
		if not herb_sprites.has(uid):
			herb_sprites[uid] = spr("herb_" + str(h[1]), to3(h[0]), 1, 1.1, false)
		(herb_sprites[uid] as Sprite3D).visible = float(h[2]) <= 0.0
	for uid in herb_sprites.keys():
		if not seen.has(uid):
			(herb_sprites[uid] as Sprite3D).queue_free()
			herb_sprites.erase(uid)


func _sync_loot() -> void:
	var seen := {}
	for l in get_tree().get_nodes_in_group("loot"):
		var id: int = l.get_instance_id()
		seen[id] = true
		if not loots.has(id):
			var sp := spr(l.icon_name(), to3(l.position), 1, 0.85, false)
			sp.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			loots[id] = sp
		var s3: Sprite3D = loots[id]
		s3.position = to3(l.position, 0.25 + 0.12 * sin(float(l.age) * 4.0))
		# kurz vor dem Verschwinden blinken
		s3.visible = float(l.age) < l.LIFETIME - 10.0 or int(float(l.age) * 6.0) % 2 == 0
	for id in loots.keys():
		if not seen.has(id):
			(loots[id] as Sprite3D).queue_free()
			loots.erase(id)


func _sync_stones() -> void:
	var pp: Vector2 = main.player.position
	for wsn in main.world.waystones:
		var st: Dictionary = stones[wsn.id]
		var s: Sprite3D = st["spr"]
		var near: bool = wsn.position.distance_squared_to(pp) < 3200.0 * 3200.0
		s.visible = near
		if not near:
			(st["light"] as OmniLight3D).visible = false
			continue
		var on: bool = wsn.active
		s.texture = tex("waystone_on") if on else tex("waystone")
		if st["glow"] != null:
			(st["glow"] as Sprite3D).visible = on
		var l: OmniLight3D = st["light"]
		l.visible = on
		l.light_energy = 1.2 + 0.3 * sin(t * 2.5) + wsn.flash * 4.0


# ---------- Kampf-Anzeigen auf dem Boden ----------
func _tri(a: Vector2, b: Vector2, c: Vector2, col: Color, h: float = 0.04) -> void:
	for p in [a, b, c]:
		fx_mesh.surface_set_color(col)
		fx_mesh.surface_add_vertex(to3(p, h))


func fx_sector(center: Vector2, angle: float, half: float, r: float, col: Color, h: float = 0.04) -> void:
	if r <= 1.0:
		return
	var segs := 18
	for i in segs:
		var a0 := angle - half + 2.0 * half * float(i) / float(segs)
		var a1 := angle - half + 2.0 * half * float(i + 1) / float(segs)
		_tri(center, center + Vector2.RIGHT.rotated(a0) * r, center + Vector2.RIGHT.rotated(a1) * r, col, h)


func fx_circle(center: Vector2, r: float, col: Color, h: float = 0.04) -> void:
	fx_sector(center, 0.0, PI, r, col, h)


func fx_ring(center: Vector2, r: float, width: float, col: Color, a0: float = 0.0, a1: float = TAU, h: float = 0.06) -> void:
	var segs := 32
	for i in segs:
		var x0 := a0 + (a1 - a0) * float(i) / float(segs)
		var x1 := a0 + (a1 - a0) * float(i + 1) / float(segs)
		var i0 := center + Vector2.RIGHT.rotated(x0) * (r - width * 0.5)
		var o0 := center + Vector2.RIGHT.rotated(x0) * (r + width * 0.5)
		var i1 := center + Vector2.RIGHT.rotated(x1) * (r - width * 0.5)
		var o1 := center + Vector2.RIGHT.rotated(x1) * (r + width * 0.5)
		_tri(i0, o0, o1, col, h)
		_tri(i0, o1, i1, col, h)


func fx_line(a: Vector2, b: Vector2, width: float, col: Color, h: float = 0.05) -> void:
	var n := (b - a).normalized().orthogonal() * width * 0.5
	_tri(a - n, a + n, b + n, col, h)
	_tri(a - n, b + n, b - n, col, h)


func _draw_fx() -> void:
	fx_mesh.clear_surfaces()
	fx_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	# Dummy-Dreieck, damit die Fläche nie leer ist
	_tri(Vector2.ZERO, Vector2(0.1, 0), Vector2(0, 0.1), Color(0, 0, 0, 0))
	var p = main.player
	for e in get_tree().get_nodes_in_group("enemies"):
		if e.state == e.S.WINDUP:
			_telegraph(e, p)
		if e.legendary and e.enraged:
			fx_ring(e.position, e.radius * 1.6 + sin(t * 10.0) * 4.0, 5.0, Color(1, 0.3, 0.1, 0.5))
	# Beute: farbiger Ring je nach Seltenheit
	for l in get_tree().get_nodes_in_group("loot"):
		var lr: int = l.rarity()
		if lr >= 1 or l.item["id"] == "gold":
			var lc: Color = l.color()
			fx_ring(l.position, 12.0 + sin(t * 3.0) * 2.0, 3.0, Color(lc, 0.7), 0.0, TAU, 0.05)
			if lr >= 3:
				fx_circle(l.position, 9.0, Color(lc, 0.25), 0.04)
	# Held: Waffenhieb, Schild, Perfekt-Block
	if not p.downed:
		var fa: float = p.facing.angle()
		if p.atk_t >= 0.0:
			var q: float = clampf(p.atk_t / 0.2, 0.0, 1.0)
			var reach: float = p.weapon_stat("reach")
			var arc: float = p.weapon_stat("arc")
			fx_ring(p.position, reach, 14.0, Color(1, 1, 1, 0.45 * (1.0 - q * 0.5)), fa - arc, fa - arc + 2.0 * arc * q, 0.5)
		if p.blocking:
			var c := Color(1, 0.85, 0.35, 0.9) if p.block_since <= p.perfect_window() else Color(0.75, 0.8, 0.9, 0.8)
			fx_ring(p.position, p.RADIUS + 9.0, 6.0, c, fa - 0.95, fa + 0.95, 0.4)
		if p.perfect_flash > 0.0:
			var k: float = 1.0 - p.perfect_flash / 0.4
			fx_ring(p.position, p.RADIUS + 10.0 + k * 40.0, 4.0, Color(1, 0.85, 0.35, 1.0 - k))
		if p.riposte_t > 0.0:
			fx_ring(p.position, p.RADIUS + 4.0, 3.0, Color(1, 0.8, 0.4, 0.5 + 0.3 * sin(t * 12.0)))
		_draw_ability_fx(p)
		# kleiner Richtungs-Pfeil unter dem Helden
		fx_sector(p.position + p.facing * 18.0, fa, 0.5, 10.0, Color(1, 0.95, 0.8, 0.35))
	fx_mesh.surface_end()


func ability_fx(kind: String, a: Vector2, b: Vector2, r: float, col: Color = Color(1, 0.9, 0.6)) -> void:
	fx_list.append([kind, a, b, r, 0.45, col])
	# dazu Funken in der Farbe der Fähigkeit
	match kind:
		"circle":
			vfx.burst(a, col, clampi(int(r * 0.4), 14, 60), r * S * 4.0, 0.13, 0.45, 0.3, 0.0, true)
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
				# Schockwelle: wächst nach außen und verblasst
				fx_circle(f[1], rr * (1.1 - 0.1 * k), Color(base, 0.22 * k), 0.06)
				fx_ring(f[1], rr * (1.25 - 0.25 * k), 8.0 * k + 2.0, col)
				fx_ring(f[1], rr * (0.6 + 0.6 * (1.0 - k)), 3.0, Color(base.lightened(0.5), 0.5 * k))
			"line":
				fx_line(f[1], f[2], rr * 2.0 * k, col)
				fx_line(f[1], f[2], rr * 0.5 * k, Color(base.lightened(0.6), 0.7 * k), 0.06)
			"cone":
				var dir: Vector2 = (f[2] - f[1])
				fx_sector(f[1], dir.angle(), 1.0, rr, Color(base, 0.5 * k), 0.06)
				fx_ring(f[1], rr, 6.0, col, dir.angle() - 1.0, dir.angle() + 1.0)
			"puff":
				fx_ring(f[1], rr + (1.0 - k) * 40.0, 5.0, col)
				fx_circle(f[1], rr * 0.8, Color(base, 0.25 * k), 0.05)
	# Dauer-Effekte am Helden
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
		fx_circle(cl[0], 80.0 + sin(t * 3.0) * 4.0, Color(0.4, 0.9, 0.3, 0.22), 0.05)
	if a.sharp_t > 0.0 or a.kraft_t > 0.0:
		fx_ring(p.position, p.RADIUS + 16.0, 2.0, Color(1, 0.7, 0.3, 0.5))
	# blutende / vergiftete Monster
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
			fx_sector(pos, a, 1.0, r * q, Color(c, 0.4), 0.05)
		"slam":
			var center: Vector2 = pos + e.attack_dir * e.reach * 0.6
			fx_circle(center, e.reach * 1.1, Color(c, 0.18))
			fx_circle(center, e.reach * 1.1 * q, Color(c, 0.4), 0.05)
		"breath":
			fx_sector(pos, a, 0.4, 300.0, Color(c, 0.18))
			fx_sector(pos, a, 0.4, 300.0 * q, Color(c, 0.4), 0.05)
		"tail":
			fx_circle(pos, e.radius + 110.0, Color(c, 0.18))
			fx_circle(pos, (e.radius + 110.0) * q, Color(c, 0.35), 0.05)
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


# ---------- Für Texte über den Köpfen ----------
func head_height(n) -> float:
	var b = bodies.get(n.get_instance_id())
	if b == null:
		return 1.6
	return float(b["h"])


func to_screen(p: Vector2, h: float) -> Vector2:
	var w := to3(p, h)
	if cam.is_position_behind(w):
		return Vector2(-9999, -9999)
	return cam.unproject_position(w)
