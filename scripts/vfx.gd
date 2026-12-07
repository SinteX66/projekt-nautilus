# Leuchtende Effekte für Fähigkeiten: Funkenregen, Lichtsäulen, Schockwellen,
# Rauch, Blitze und Dauer-Auren am Helden. Alles wird hier erzeugt, es gibt
# keine Bild-Dateien dafür. Positionen kommen in 2D-Weltkoordinaten (Pixel).
extends Node3D

const S := 1.0 / 32.0

# Farbe je Fähigkeit: [Hauptfarbe, Zweitfarbe]
const STYLE := {
	"wirbelhieb": [Color(0.75, 0.9, 1.0), Color(1, 1, 1)],
	"durchbohren": [Color(0.5, 0.8, 1.0), Color(0.9, 0.97, 1.0)],
	"spalter": [Color(1.0, 0.55, 0.2), Color(1.0, 0.85, 0.5)],
	"blutende_wunde": [Color(1.0, 0.12, 0.12), Color(0.6, 0.0, 0.05)],
	"schattenschritt": [Color(0.55, 0.25, 1.0), Color(0.15, 0.05, 0.3)],
	"giftklinge": [Color(0.4, 1.0, 0.3), Color(0.15, 0.5, 0.1)],
	"sturmstoss": [Color(0.4, 0.9, 1.0), Color(0.85, 1.0, 1.0)],
	"wurfspeer": [Color(1.0, 0.85, 0.4), Color(1.0, 1.0, 0.8)],
	"erdbeben": [Color(1.0, 0.5, 0.2), Color(0.55, 0.4, 0.28)],
	"wirbelwind": [Color(0.85, 0.95, 1.0), Color(0.5, 0.75, 1.0)],
	"zweiter_atem": [Color(0.45, 1.0, 0.6), Color(1.0, 0.95, 0.6)],
	"mondschritt": [Color(0.6, 0.7, 1.0), Color(0.9, 0.92, 1.0)],
	"steinhaut": [Color(0.85, 0.72, 0.5), Color(0.5, 0.45, 0.4)],
	"kraeuterkauen": [Color(0.4, 1.0, 0.5), Color(0.8, 1.0, 0.6)],
	"giftflasche": [Color(0.5, 1.0, 0.2), Color(0.2, 0.6, 0.1)],
	"schaerfen": [Color(1.0, 0.8, 0.35), Color(1.0, 1.0, 0.85)],
	"blutrausch": [Color(1.0, 0.1, 0.05), Color(1.0, 0.45, 0.1)],
	"kriegsschrei": [Color(1.0, 0.4, 0.12), Color(1.0, 0.8, 0.3)],
	"unbaendig": [Color(0.95, 0.1, 0.3), Color(0.5, 0.0, 0.1)],
	"heiliger_schild": [Color(1.0, 0.88, 0.45), Color(1.0, 1.0, 0.85)],
	"lichtschlag": [Color(1.0, 0.95, 0.6), Color(1.0, 0.8, 0.3)],
	"weihe": [Color(1.0, 0.82, 0.35), Color(1.0, 1.0, 0.8)],
	"hinterhalt": [Color(0.7, 0.3, 1.0), Color(0.2, 0.05, 0.35)],
	"rauchbombe": [Color(0.55, 0.55, 0.62), Color(0.3, 0.3, 0.35)],
	"todesmarke": [Color(0.95, 0.2, 0.6), Color(0.4, 0.0, 0.25)],
	"runenfalle": [Color(0.3, 0.7, 1.0), Color(0.7, 0.95, 1.0)],
	"runenbann": [Color(0.3, 0.7, 1.0), Color(0.7, 0.95, 1.0)],
	"runensturm": [Color(0.35, 0.6, 1.0), Color(0.9, 0.95, 1.0)],
	"schwachstelle": [Color(0.5, 0.85, 1.0), Color(1.0, 1.0, 1.0)],
	"studie": [Color(0.6, 0.8, 1.0), Color(0.9, 0.95, 1.0)],
	"erkenntnis": [Color(0.8, 0.6, 1.0), Color(1.0, 0.9, 1.0)],
}

var v                     # view3d
var soft: Texture2D       # weicher runder Lichtpunkt
var mats := {}            # Material-Zwischenspeicher
var auras := {}           # Name -> CPUParticles3D (dauerhaft am Helden)
var ticks := {}           # Zähler für wiederkehrende Funken
var live := 0             # wie viele Einmal-Effekte gerade laufen


func _ready() -> void:
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	g.add_point(0.35, Color(1, 1, 1, 0.7))
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.0, 0.5)
	gt.width = 32
	gt.height = 32
	soft = gt


static func col_of(id: String) -> Color:
	return STYLE.get(id, [Color(1, 0.9, 0.6)])[0]


static func col2_of(id: String) -> Color:
	var s: Array = STYLE.get(id, [Color(1, 0.9, 0.6), Color(1, 1, 1)])
	return s[1]


func p3(p: Vector2, h: float = 0.0) -> Vector3:
	return Vector3(p.x * S, h, p.y * S)


func _mat(additive: bool) -> StandardMaterial3D:
	var key := "add" if additive else "mix"
	if mats.has(key):
		return mats[key]
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = soft
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if additive:
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.no_depth_test = false
	mats[key] = m
	return m


func _emitter(col: Color, size: float, life: float, additive: bool = true) -> CPUParticles3D:
	var e := CPUParticles3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	q.material = _mat(additive)
	e.mesh = q
	e.lifetime = life
	e.scale_amount_min = 0.5
	e.scale_amount_max = 1.2
	var g := Gradient.new()
	var bright := Color(col.r * 2.2, col.g * 2.2, col.b * 2.2, 1.0) if additive else Color(col, 0.8)
	g.set_color(0, bright)
	g.set_color(1, Color(col, 0.0))
	e.color_ramp = g
	var sc := Curve.new()
	sc.add_point(Vector2(0, 1))
	sc.add_point(Vector2(1, 0.2))
	e.scale_amount_curve = sc
	return e


# Einmaliger Funkenregen
func burst(pos: Vector2, col: Color, amount: int = 24, speed: float = 3.0, size: float = 0.14, life: float = 0.55, h: float = 0.6, up: float = 0.0, flat: bool = false, gravity: float = 0.0, additive: bool = true) -> void:
	if live > 60:
		return   # Schutz bei sehr vielen gleichzeitigen Effekten
	var e := _emitter(col, size * 1.35, life, additive)
	e.one_shot = true
	e.explosiveness = 0.92
	e.amount = amount
	e.position = p3(pos, h)
	e.direction = Vector3(0, 1, 0) if up > 0.0 else Vector3(1, 0, 0)
	e.spread = 180.0
	if flat:
		e.flatness = 1.0
		e.direction = Vector3(1, 0, 0)
	e.initial_velocity_min = speed * 0.4
	e.initial_velocity_max = speed
	e.gravity = Vector3(0, -gravity + up, 0)
	e.damping_min = 1.0
	e.damping_max = 3.0
	e.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	e.emission_sphere_radius = 0.15
	add_child(e)
	e.emitting = true
	live += 1
	get_tree().create_timer(life + 0.3, false).timeout.connect(func() -> void:
		live -= 1
		e.queue_free())


# Kurzer Lichtblitz, der echte Schatten und Farbe auf den Boden wirft
func flash(pos: Vector2, col: Color, energy: float = 4.0, rng: float = 4.0, life: float = 0.35) -> void:
	var l := OmniLight3D.new()
	l.light_color = col
	l.light_energy = energy
	l.omni_range = rng
	l.position = p3(pos, 1.0)
	add_child(l)
	var tw := create_tween()
	tw.tween_property(l, "light_energy", 0.0, life)
	tw.tween_callback(l.queue_free)


# Lichtsäule von oben (heilig, Heilung, Runen)
func pillar(pos: Vector2, col: Color, height: float = 5.0, radius: float = 0.6, life: float = 0.6) -> void:
	var mi := MeshInstance3D.new()
	var cy := CylinderMesh.new()
	cy.top_radius = radius * 0.6
	cy.bottom_radius = radius
	cy.height = height
	cy.cap_top = false
	cy.cap_bottom = false
	mi.mesh = cy
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.albedo_color = Color(col.r * 1.6, col.g * 1.6, col.b * 1.6, 0.55)
	m.albedo_texture = _beam_tex()
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = p3(pos, height * 0.5)
	mi.scale = Vector3(0.3, 1, 0.3)
	add_child(mi)
	var tw := create_tween()
	tw.tween_property(mi, "scale", Vector3(1, 1, 1), life * 0.25)
	tw.parallel().tween_property(m, "albedo_color:a", 0.0, life).set_delay(life * 0.15)
	tw.tween_callback(mi.queue_free)


var _beam: Texture2D
func _beam_tex() -> Texture2D:
	if _beam != null:
		return _beam
	# hell in der Mitte, unten kräftig, nach oben verblassend
	var img := Image.create(16, 32, false, Image.FORMAT_RGBA8)
	for y in 32:
		for x in 16:
			var cx: float = 1.0 - absf((x + 0.5) / 16.0 - 0.5) * 2.0
			var fy: float = float(y) / 31.0
			var a: float = clampf(cx * 1.4, 0.0, 1.0) * clampf(0.15 + fy, 0.0, 1.0)
			img.set_pixel(x, y, Color(1, 1, 1, a))
	_beam = ImageTexture.create_from_image(img)
	return _beam


# Funken entlang einer Linie (Stöße, Sprints)
func trail(a: Vector2, b: Vector2, col: Color, steps: int = 6) -> void:
	for i in steps + 1:
		var q := a.lerp(b, float(i) / float(steps))
		burst(q, col, 8, 1.6, 0.12, 0.4, 0.6, 0.6)


# ---------- Treffer ----------
func hit(pos: Vector2, crit: bool, h: float = 0.7) -> void:
	if crit:
		burst(pos, Color(1.0, 0.85, 0.3), 26, 5.0, 0.13, 0.4, h, 0.0, false, 6.0)
		flash(pos, Color(1.0, 0.8, 0.4), 3.0, 3.0, 0.2)
	else:
		burst(pos, Color(1.0, 0.95, 0.85), 9, 3.2, 0.09, 0.3, h, 0.0, false, 6.0)


# ---------- Fähigkeit wurde ausgelöst ----------
# Jede Fähigkeit bekommt einen eigenen Auftritt in ihrer Farbe.
func cast(id: String, p) -> void:
	var c := col_of(id)
	var c2 := col2_of(id)
	var pos: Vector2 = p.position
	flash(pos, c, 3.5, 4.5, 0.4)
	match id:
		"wirbelhieb", "wirbelwind":
			burst(pos, c, 40, 6.0, 0.12, 0.45, 0.6, 0.0, true)
			burst(pos, c2, 16, 2.0, 0.2, 0.5, 0.9, 1.0)
		"durchbohren", "sturmstoss":
			var end: Vector2 = pos + p.facing * (170.0 if id == "durchbohren" else p.weapon_stat("reach") * 1.7)
			trail(pos, end, c, 8)
			burst(end, c2, 22, 4.0, 0.13, 0.4, 0.6)
		"spalter":
			var at: Vector2 = pos + p.facing * p.weapon_stat("reach") * 0.6
			burst(at, c, 30, 5.0, 0.14, 0.5, 0.3, 0.0, false, 9.0)
			burst(at, c2, 10, 1.5, 0.35, 0.35, 0.5)
			flash(at, c, 5.0, 3.0, 0.25)
		"blutende_wunde":
			var at2: Vector2 = pos + p.facing * 40.0
			burst(at2, c, 34, 4.5, 0.12, 0.6, 0.7, 0.0, false, 8.0, false)
			burst(at2, c, 12, 2.0, 0.2, 0.4, 0.7)
		"schattenschritt", "hinterhalt":
			burst(pos, c2, 30, 2.2, 0.45, 0.7, 0.6, 0.6, false, 0.0, false)
			burst(pos, c, 24, 3.5, 0.13, 0.5, 0.7)
		"giftklinge":
			burst(pos, c, 28, 2.0, 0.14, 0.9, 0.6, 1.5)
		"wurfspeer":
			burst(pos + p.facing * 20.0, c, 20, 4.0, 0.12, 0.35, 0.7)
		"erdbeben":
			var at3: Vector2 = pos + p.facing * 40.0
			burst(at3, c2, 50, 6.0, 0.22, 0.8, 0.2, 4.0, false, 12.0, false)
			burst(at3, c, 60, 7.0, 0.14, 0.6, 0.2, 0.0, true)
			flash(at3, c, 7.0, 6.0, 0.5)
		"zweiter_atem", "kraeuterkauen":
			pillar(pos, c, 4.0, 0.5, 0.8)
			burst(pos, c, 36, 1.2, 0.12, 1.2, 0.3, 2.5)
			burst(pos, c2, 14, 0.8, 0.2, 1.0, 0.8, 1.5)
		"mondschritt":
			burst(pos, c, 40, 2.5, 0.18, 0.9, 0.8, 0.8)
			pillar(pos, c, 3.0, 0.4, 0.5)
		"steinhaut":
			burst(pos, c, 30, 3.5, 0.18, 0.6, 1.2, 0.0, false, 10.0, false)
			burst(pos, c2, 20, 1.0, 0.25, 0.8, 0.5, 0.5, false, 0.0, false)
		"giftflasche":
			var e = p.main.nearest_enemy(pos, 320.0)
			var at4: Vector2 = e.position if e != null else pos + p.facing * 140.0
			burst(at4, c, 50, 3.0, 0.25, 1.0, 0.4, 1.2)
			burst(at4, c2, 20, 1.5, 0.45, 1.2, 0.5, 0.6, false, 0.0, false)
			flash(at4, c, 4.0, 4.0, 0.5)
		"schaerfen":
			burst(pos + p.facing * 20.0, c2, 30, 4.0, 0.08, 0.4, 0.8, 0.0, false, 6.0)
		"blutrausch", "unbaendig":
			burst(pos, c, 50, 3.0, 0.15, 0.8, 0.3, 3.0)
			pillar(pos, c, 3.0, 0.7, 0.5)
		"kriegsschrei":
			burst(pos, c, 70, 9.0, 0.15, 0.6, 0.5, 0.0, true)
			burst(pos, c2, 30, 2.0, 0.2, 0.8, 0.6, 2.0)
			flash(pos, c, 7.0, 7.0, 0.5)
		"heiliger_schild":
			pillar(pos, c, 6.0, 0.9, 0.9)
			burst(pos, c2, 40, 2.0, 0.12, 1.0, 1.0, 0.5, true)
		"lichtschlag":
			var at5: Vector2 = pos + p.facing * 34.0
			pillar(at5, c, 7.0, 1.1, 0.6)
			burst(at5, c, 50, 5.0, 0.13, 0.6, 0.4, 0.0, true)
			flash(at5, c, 8.0, 6.0, 0.4)
		"weihe":
			pillar(pos, c, 5.0, 1.6, 1.2)
			burst(pos, c, 60, 3.5, 0.13, 1.0, 0.2, 1.0, true)
		"rauchbombe":
			burst(pos, c, 40, 4.0, 0.9, 1.4, 0.5, 0.3, true, 0.0, false)
			burst(pos, c2, 30, 2.0, 0.7, 1.6, 1.0, 0.4, false, 0.0, false)
		"todesmarke", "schwachstelle":
			var e2 = p.main.nearest_enemy(pos, 320.0)
			if e2 != null:
				burst(e2.position, c, 30, 2.0, 0.15, 0.8, 1.6, 1.0)
				pillar(e2.position, c, 3.5, 0.45, 0.6)
		"runenfalle", "runenbann", "runensturm":
			burst(pos, c, 40, 3.0, 0.12, 0.8, 0.3, 0.5, true)
			pillar(pos, c, 4.0, 0.8, 0.6)
		"studie", "erkenntnis":
			burst(pos, c, 40, 1.5, 0.12, 1.2, 1.6, 0.8)
			pillar(pos, c2, 3.5, 0.5, 0.7)
		_:
			burst(pos, c, 30, 3.0, 0.13, 0.6, 0.6, 1.0)


# ---------- Dauer-Effekte, jedes Bild aufgerufen ----------
func update(p, delta: float) -> void:
	var a = p.ab
	if a == null:
		return
	var pos3 := p3(p.position, 0.0)
	_aura("stein", a.stone_t > 0.0, pos3, col_of("steinhaut"), 0.16, 0.8, 1.0, false)
	_aura("gift", a.poison_t > 0.0, pos3, col_of("giftklinge"), 0.1, 0.9, 0.6)
	_aura("rausch", a.rage_t > 0.0, pos3, col_of("blutrausch"), 0.13, 0.7, 2.5)
	_aura("leech", a.leech_t > 0.0, pos3, col_of("unbaendig"), 0.12, 0.8, 1.5)
	_aura("schild", a.shield_t > 0.0, pos3, col_of("heiliger_schild"), 0.1, 1.0, 0.8)
	_aura("kraft", a.kraft_t > 0.0 or a.sharp_t > 0.0, pos3, col_of("schaerfen"), 0.07, 0.6, 1.2)
	_aura("regen", a.regen_t > 0.0, pos3, col_of("kraeuterkauen"), 0.1, 1.1, 1.8)
	_aura("schatten", a.hidden_t > 0.0, pos3, col2_of("schattenschritt"), 0.4, 0.9, 0.5, false)
	_aura("krit", a.next_crit_t > 0.0, pos3, col_of("schattenschritt"), 0.1, 0.6, 1.5)
	_aura("wirbel", a.spin_t > 0.0, pos3, col_of("wirbelwind"), 0.12, 0.35, 0.2, true, 2.2)
	_aura("studie", a.study_t > 0.0, pos3, col_of("studie"), 0.08, 1.3, 0.7)
	# Wiederkehrende Funken an Orten in der Welt
	for cl in a.clouds:
		_every("wolke", delta, 0.18, func() -> void:
			var q: Vector2 = cl[0] + Vector2.RIGHT.rotated(randf() * TAU) * randf() * 75.0
			burst(q, col_of("giftflasche"), 5, 0.6, 0.3, 1.0, 0.2, 1.0, false, 0.0, false))
	if a.consecrate_t > 0.0:
		_every("weihe", delta, 0.1, func() -> void:
			var q: Vector2 = a.consecrate_pos + Vector2.RIGHT.rotated(randf() * TAU) * randf() * 105.0
			burst(q, col_of("weihe"), 4, 0.5, 0.12, 0.9, 0.1, 2.5))
	for r in a.runes:
		_every("rune", delta, 0.35, func() -> void:
			burst(r[0], col_of("runenfalle"), 4, 0.6, 0.1, 0.8, 0.1, 1.5))
	for m in a.marks:
		if is_instance_valid(m[0]):
			var e = m[0]
			_every("marke", delta, 0.2, func() -> void:
				burst(e.position, col_of("todesmarke"), 4, 0.6, 0.12, 0.6, 2.2, 0.5))
	for e in p.main.enemies_near(p.position, 900.0):
		if e.dot_t > 0.0:
			_every("dot%d" % e.get_instance_id(), delta, 0.3, func() -> void:
				burst(e.position, col_of("blutende_wunde"), 3, 0.5, 0.1, 0.6, 1.0, 0.0, false, 4.0, false))


func _every(key: String, delta: float, gap: float, f: Callable) -> void:
	var v2: float = float(ticks.get(key, 0.0)) - delta
	if v2 <= 0.0:
		v2 = gap
		f.call()
	ticks[key] = v2


func _aura(key: String, on: bool, pos: Vector3, col: Color, size: float, life: float, rise: float, additive: bool = true, ring: float = 0.5) -> void:
	var e: CPUParticles3D = auras.get(key)
	if e == null:
		if not on:
			return
		e = _emitter(col, size, life, additive)
		e.amount = 24
		e.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
		e.emission_ring_axis = Vector3.UP
		e.emission_ring_radius = ring
		e.emission_ring_inner_radius = ring * 0.6
		e.emission_ring_height = 1.2
		e.direction = Vector3.UP
		e.spread = 15.0
		e.initial_velocity_min = rise * 0.5
		e.initial_velocity_max = rise
		e.gravity = Vector3.ZERO
		if key == "wirbel":
			e.tangential_accel_min = 30.0
			e.tangential_accel_max = 40.0
			e.amount = 40
		auras[key] = e
		add_child(e)
	e.emitting = on
	e.position = pos + Vector3(0, 0.6, 0)
