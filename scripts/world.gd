# Die Welt: zufällig erzeugt (worldgen.gd), riesig (32 × 24 km) und in Stücken geladen.
# Das Dorf liegt immer an derselben Spielposition; die erzeugte Welt wird so verschoben,
# dass der gefundene Startplatz genau unter dem Dorf liegt.
extends Node2D

const Data = preload("res://scripts/data.gd")
const WorldGen = preload("res://scripts/worldgen.gd")
const CHUNK := 32                    # Felder pro Stück (32 × 64 px = 2048 px = 64 m)
const CHUNK_PX := 2048.0
const LOAD_R := 1                    # Stücke rund um den Helden (1 = 3×3)
const VILLAGE_R := 900.0             # um das Dorf herum keine wilde Natur

signal chunk_loaded(key: Vector2i, data: Dictionary)
signal chunk_unloaded(key: Vector2i)

var gen                               # WorldGen
var world_seed := 1
var origin := Vector2.ZERO            # Spiel-Pixel + origin = Generator-Pixel
var bounds := Rect2()                 # Weltgrenzen in Spiel-Pixeln
var chunks := {}                      # Vector2i -> Daten
var chunk_queue := []                 # noch zu ladende Stücke
var overview: Image                   # Übersichtskarte (1 Pixel = 32 Felder)
const OVERVIEW_STEP := 32

var obstacles := []      # [Position, Radius, Art]
var chop_trees := []     # Bäume, die der Holzfäller fällt
var bushes := []         # Beerensträucher für die Sammlerin
var mine_spots := []     # Felsen im Steinbruch (Bergleute)
var herb_spots := []     # Kräuterstellen (Kräuterkundige)
var herbs := []          # Kräuter: [Position, Kraut-ID, Nachwachs-Zeit (0 = da)]
var stations := {}       # Handwerk im Dorf: "alchemie"/"schmieden" -> Position
var houses := []         # Rect2
var camp_pos := Vector2(520, 1600)
var storage_pos := Vector2(390, 1480)
var dragon_pos := Vector2(5900, 1600)   # wird beim Bauen der Welt in ein fernes Gebirge gelegt
var waystones := []      # Waystone-Knoten (siehe unten)
var rng := RandomNumberGenerator.new()


class Campfire extends Node2D:
	var t := 0.0
	func _process(delta: float) -> void:
		t += delta
		queue_redraw()
	func _draw() -> void:
		draw_circle(Vector2.ZERO, 70, Color(1.0, 0.6, 0.2, 0.06 + 0.02 * sin(t * 7.0)))
		draw_circle(Vector2.ZERO, 16, Color(0.25, 0.2, 0.18))
		for i in 6:
			var a := float(i) / 6.0 * TAU
			draw_circle(Vector2.RIGHT.rotated(a) * 15, 4, Color(0.4, 0.38, 0.36))
		var f := 1.0 + 0.15 * sin(t * 11.0)
		draw_circle(Vector2(0, -2), 9 * f, Color(1.0, 0.45, 0.1))
		draw_circle(Vector2(0, -4), 5 * f, Color(1.0, 0.85, 0.35))


# Wegstein: leuchtet blau, sobald er aktiviert wurde. Zwischen aktiven Steinen kann man reisen.
class Waystone extends Node2D:
	var id := ""
	var stone_name := ""
	var active := false
	var t := 0.0
	var flash := 0.0
	func _process(delta: float) -> void:
		t += delta
		flash = maxf(0.0, flash - delta)
		if is_visible_in_tree():
			queue_redraw()
	func _draw() -> void:
		draw_set_transform(Vector2(0, 14), 0, Vector2(1, 0.4))
		draw_circle(Vector2.ZERO, 34, Color(0, 0, 0, 0.35))
		draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)
		if active:
			var pulse := 0.5 + 0.5 * sin(t * 2.5)
			draw_circle(Vector2(0, -10), 60, Color(0.35, 0.6, 1.0, 0.06 + 0.04 * pulse))
		draw_circle(Vector2(0, 12), 26, Color(0.3, 0.3, 0.32))
		draw_arc(Vector2(0, 12), 26, 0, TAU, 24, Color(0.18, 0.18, 0.2), 2)
		var pts := PackedVector2Array([Vector2(-11, 12), Vector2(-8, -30), Vector2(0, -40), Vector2(8, -30), Vector2(11, 12)])
		draw_colored_polygon(pts, Color(0.42, 0.42, 0.46))
		draw_polyline(pts, Color(0.2, 0.2, 0.24), 2)
		var rune := Color(0.45, 0.75, 1.0, 0.75 + 0.25 * sin(t * 3.0)) if active else Color(0.25, 0.25, 0.28)
		draw_line(Vector2(0, -28), Vector2(0, 0), rune, 3)
		draw_line(Vector2(-5, -18), Vector2(5, -10), rune, 2)
		draw_line(Vector2(5, -20), Vector2(-5, -6), rune, 2)
		if flash > 0.0:
			var k := 1.0 - flash / 1.2
			draw_arc(Vector2(0, -10), 20 + k * 110, 0, TAU, 40, Color(0.5, 0.8, 1.0, 1.0 - k), 4)
		var f := ThemeDB.fallback_font
		draw_string(f, Vector2(-90, 40), stone_name, HORIZONTAL_ALIGNMENT_CENTER, 180, 12, Color(0.75, 0.85, 1.0) if active else Color(0.7, 0.7, 0.7, 0.8))


func road_y(x: float) -> float:
	return 1600.0 + sin(x / 520.0) * 140.0 + sin(x / 210.0) * 40.0


func build(s: int = 1) -> void:
	rng.seed = 1337
	z_index = -10
	world_seed = s
	gen = WorldGen.new(s)
	n_hill = FastNoiseLite.new()
	n_hill.seed = s * 3 + 11
	n_hill.frequency = 1.0 / 28.0
	n_hill.fractal_octaves = 3
	var st: Vector2i = gen.find_start()
	# Raster genau ausrichten: Spiel-Felder = Generator-Felder
	var camp_tile := Vector2(floorf(camp_pos.x / WorldGen.TILE), floorf(camp_pos.y / WorldGen.TILE)) * WorldGen.TILE
	origin = Vector2(st) * WorldGen.TILE - camp_tile
	bounds = Rect2(-origin, Vector2(WorldGen.W, WorldGen.H) * WorldGen.TILE)
	_edge_walls()
	village_h = maxf(0.3, _height_gen((camp_pos.x + origin.x) / WorldGen.TILE, (camp_pos.y + origin.y) / WorldGen.TILE))
	# Dorf
	houses = [Rect2(230, 1290, 130, 95), Rect2(610, 1300, 150, 105), Rect2(270, 1760, 130, 95), Rect2(640, 1770, 125, 95)]
	for h in houses:
		_house_walls(h)
	var fire := Campfire.new()
	fire.position = camp_pos
	add_child(fire)
	# Bäume für den Holzfäller (nah am Dorf)
	for i in 9:
		var p := Vector2(rng.randf_range(760, 960), rng.randf_range(1150, 2050))
		if abs(p.y - road_y(p.x)) < 70:
			p.y += 160
		chop_trees.append(p)
		_add_obstacle(p, 16, "tree")
	for i in 7:
		bushes.append(Vector2(rng.randf_range(120, 480), rng.randf_range(1080, 2120)))
	# Steinbruch und Kräuterstellen rund ums Dorf (fest aus dem Seed)
	var quarry := Vector2.INF
	for i in 60:
		var q := camp_pos + Vector2.RIGHT.rotated(rng.randf() * TAU) * rng.randf_range(720.0, 950.0)
		if bounds.has_point(q) and walkable(q) and absf(q.y - road_y(q.x)) > 120.0:
			quarry = q
			break
	if quarry == Vector2.INF:
		quarry = camp_pos + Vector2(-80, -720)
	for i in 30:
		if mine_spots.size() >= 5:
			break
		var mp := quarry + Vector2(rng.randf_range(-110, 110), rng.randf_range(-80, 80))
		if _near_obstacle(mp, 40.0):
			continue
		mine_spots.append(mp)
		_add_obstacle(mp, 18, "rock")
	if mine_spots.is_empty():
		mine_spots.append(quarry)
	for i in 40:
		if herb_spots.size() >= 6:
			break
		var hp := camp_pos + Vector2.RIGHT.rotated(rng.randf() * TAU) * rng.randf_range(300.0, 640.0)
		if walkable(hp) and not _near_obstacle(hp, 30.0):
			herb_spots.append(hp)
	if herb_spots.is_empty():
		herb_spots.append(camp_pos + Vector2(-200, 200))
	# Handwerksplätze im Dorf
	stations = {"alchemie": Vector2(300, 1430), "schmieden": Vector2(700, 1450)}
	for stp in stations.values():
		_add_obstacle(stp, 14, "station")
	_place_waystones()
	_place_dragon()
	overview = gen.overview(OVERVIEW_STEP)


# Unsichtbare Wände am Weltrand
func _edge_walls() -> void:
	var b := bounds
	_static_rect(Rect2(b.position.x - 100, b.position.y - 100, b.size.x + 200, 100))
	_static_rect(Rect2(b.position.x - 100, b.end.y, b.size.x + 200, 100))
	_static_rect(Rect2(b.position.x - 100, b.position.y, 100, b.size.y))
	_static_rect(Rect2(b.end.x, b.position.y, 100, b.size.y))


# ---------- Höhen (Hügel, Hochebenen, Klippen) ----------
const H_STEP := 1.15          # Höhe einer Geländestufe in Metern
const H_BAND := 0.075         # Höhenstufe im Generator
var village_h := 0.3


var n_hill: FastNoiseLite


func _height_gen(gx: float, gy: float) -> float:
	var e: float = gen.elevation(gx, gy)
	if e < 0.0:
		return clampf(e * 5.0, -1.1, -0.35)
	var rv: float = gen.river(gx, gy, e, 1.6)
	# Hügel: kleine Erhebungen alle paar Dutzend Meter, im Hochland stärker
	var hill := n_hill.get_noise_2d(gx, gy) * 0.5 + 0.5
	var amp := clampf(e * 11.0, 0.5, 5.5) * smoothstep(0.0, 0.03, e)
	var t := e / H_BAND + hill * amp
	var f := floorf(t) + smoothstep(0.86, 1.0, t - floorf(t))
	var h := 0.12 + f * H_STEP
	if rv > 0.0:
		# Flussbett: eingegraben, Ufer sanft
		var bed := floorf(e / H_BAND) * H_STEP - 0.25
		h = lerpf(h, bed, smoothstep(0.0, 0.6, rv))
	return h


# Höhe ohne Zwischenspeicher (Dorf wird eingeebnet)
func height_raw_at(p: Vector2) -> float:
	var g := (p + origin) / WorldGen.TILE
	var h := _height_gen(g.x, g.y)
	var d := p.distance_to(camp_pos)
	if d < 1700.0:
		h = lerpf(village_h, h, smoothstep(1050.0, 1700.0, d))
	return h


# Bodenhöhe in Metern an einer Spielposition (schnell aus geladenen Stücken)
func height_at(p: Vector2) -> float:
	var kx := floori(p.x / CHUNK_PX)
	var ky := floori(p.y / CHUNK_PX)
	var c = chunks.get(Vector2i(kx, ky))
	if c == null:
		return height_raw_at(p)
	var hs: PackedFloat32Array = c["heights"]
	var lx := (p.x - kx * CHUNK_PX) / WorldGen.TILE
	var ly := (p.y - ky * CHUNK_PX) / WorldGen.TILE
	var ix := clampi(int(lx), 0, CHUNK - 1)
	var iy := clampi(int(ly), 0, CHUNK - 1)
	var fx := lx - ix
	var fy := ly - iy
	var i0 := iy * (CHUNK + 1) + ix
	var a := lerpf(hs[i0], hs[i0 + 1], fx)
	var b := lerpf(hs[i0 + CHUNK + 1], hs[i0 + CHUNK + 2], fx)
	return lerpf(a, b, fy)


# ---------- Erzeugte Welt ----------
func to_gen(p: Vector2) -> Vector2:
	return p + origin


func biome_at(p: Vector2) -> int:
	if p.distance_squared_to(camp_pos) < VILLAGE_R * VILLAGE_R:
		return WorldGen.WIESE
	return gen.biome_at(p + origin)


func walkable(p: Vector2) -> bool:
	return WorldGen.WALKABLE[biome_at(p)]


func biome_name(p: Vector2) -> String:
	return WorldGen.NAMES[biome_at(p)]


# Gefahr: Monsterstufe steigt mit dem Abstand zum Dorf (≈ 1 Stufe je 500 m)
func level_at(p: Vector2) -> int:
	var d := p.distance_to(camp_pos)
	if d < 1400.0:
		return 0
	return clampi(1 + int((d - 1400.0) / 16000.0), 1, 40)


# Gefahren-Ring für Monster-Tabellen (0 = Dorf … 4 = tödlich)
func zone_at_pos(p: Vector2) -> int:
	var lv := level_at(p)
	if lv <= 0:
		return 0
	if lv <= 4:
		return 1
	if lv <= 9:
		return 2
	if lv <= 16:
		return 3
	return 4


func zone_at(x: float) -> int:
	return zone_at_pos(Vector2(x, camp_pos.y))


# Begehbarer Punkt in einem Ring um eine Mitte
func land_point(center: Vector2, rmin: float, rmax: float, tries: int = 30) -> Vector2:
	for i in tries:
		var p := center + Vector2.RIGHT.rotated(randf() * TAU) * randf_range(rmin, rmax)
		if bounds.has_point(p) and walkable(p) and not blocked(p):
			return p
	return Vector2.INF


func _place_waystones() -> void:
	_add_waystone("dorf", "Wegstein Morgenrot", camp_pos + Vector2(170, -110), true)
	# alle ≈ 1,6 km ein Wegstein auf festem Land (immer gleich für denselben Seed)
	var r := RandomNumberGenerator.new()
	r.seed = world_seed * 7919 + 13
	var step := 50.0 * CHUNK_PX / 2.0
	var count := {}
	var y := bounds.position.y + step * 0.5
	while y < bounds.end.y:
		var x := bounds.position.x + step * 0.5
		while x < bounds.end.x:
			var base := Vector2(x, y) + Vector2(r.randf_range(-0.3, 0.3), r.randf_range(-0.3, 0.3)) * step
			x += step
			if base.distance_to(camp_pos) < step * 0.6:
				continue
			var found := Vector2.INF
			for k in 12:
				var q := base + Vector2(r.randf_range(-1, 1), r.randf_range(-1, 1)) * step * 0.3
				var b: int = biome_at(q)
				if WorldGen.WALKABLE[b] and b != WorldGen.GEBIRGE:
					found = q
					break
			if found == Vector2.INF:
				continue
			var bn: String = biome_name(found)
			count[bn] = int(count.get(bn, 0)) + 1
			var id := "ws_%d_%d" % [int(found.x / 1000.0), int(found.y / 1000.0)]
			_add_waystone(id, "Wegstein %s %s" % [bn, _roman(int(count[bn]))], found, false)
		y += step


static func _roman(n: int) -> String:
	var vals := [[10, "X"], [9, "IX"], [5, "V"], [4, "IV"], [1, "I"]]
	var out := ""
	var k := n
	for v in vals:
		while k >= int(v[0]):
			out += str(v[1])
			k -= int(v[0])
	return out


# Drachenhorst: ein hohes Gebirge weit weg vom Dorf
func _place_dragon() -> void:
	var r := RandomNumberGenerator.new()
	r.seed = world_seed * 31 + 7
	var best := camp_pos + Vector2(120000, 0)
	var best_e := -INF
	for i in 1500:
		var p := Vector2(r.randf_range(bounds.position.x, bounds.end.x), r.randf_range(bounds.position.y, bounds.end.y))
		var d := p.distance_to(camp_pos)
		if d < 110000.0 or d > 260000.0:
			continue
		var g := p + origin
		var e: float = gen.elevation(g.x / WorldGen.TILE, g.y / WorldGen.TILE)
		if e > best_e and e < 0.6 and WorldGen.WALKABLE[biome_at(p)]:
			best_e = e
			best = p
	dragon_pos = best


# ---------- Stücke laden ----------
func chunk_of(p: Vector2) -> Vector2i:
	return Vector2i(floori(p.x / CHUNK_PX), floori(p.y / CHUNK_PX))


# Jedes Bild: Stücke rund um den Helden anfordern, weit entfernte entladen
func update_chunks(center: Vector2, budget: int = 1) -> void:
	var c := chunk_of(center)
	var want := {}
	for dy in range(-LOAD_R, LOAD_R + 1):
		for dx in range(-LOAD_R, LOAD_R + 1):
			var k := c + Vector2i(dx, dy)
			want[k] = true
			if not chunks.has(k) and not chunk_queue.has(k):
				chunk_queue.append(k)
	chunk_queue.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return (a - c).length_squared() < (b - c).length_squared())
	var n := 0
	while chunk_queue.size() > 0 and n < budget:
		var k: Vector2i = chunk_queue.pop_front()
		if not want.has(k) or chunks.has(k):
			continue
		_load_chunk(k)
		n += 1
	for k in chunks.keys():
		var dk: Vector2i = k - c
		if absi(dk.x) > LOAD_R + 1 or absi(dk.y) > LOAD_R + 1:
			_unload_chunk(k)


func load_all_now(center: Vector2) -> void:
	update_chunks(center, 99)


# Pflanzen- und Felsdichte je Landschaft: [Art, Wahrscheinlichkeit pro Feld, Radius (0 = begehbar)]
const PROPS := {
	WorldGen.WIESE: [["oak", 0.010, 18.0], ["bush", 0.015, 0.0], ["grass", 0.05, 0.0]],
	WorldGen.WALD: [["tree", 0.075, 16.0], ["grass", 0.04, 0.0], ["bush", 0.01, 0.0]],
	WorldGen.DUNKELWALD: [["darktree", 0.10, 17.0], ["grass", 0.02, 0.0], ["bones", 0.002, 0.0]],
	WorldGen.SUMPF: [["swamptree", 0.04, 14.0], ["reed", 0.08, 0.0]],
	WorldGen.STEPPE: [["deadtree", 0.006, 12.0], ["grass", 0.06, 0.0], ["rock", 0.006, 14.0]],
	WorldGen.WUESTE: [["cactus", 0.01, 10.0], ["rock", 0.006, 16.0], ["bones", 0.004, 0.0]],
	WorldGen.DSCHUNGEL: [["jungletree", 0.11, 17.0], ["grass", 0.05, 0.0]],
	WorldGen.TAIGA: [["snowtree", 0.08, 16.0]],
	WorldGen.TUNDRA: [["rock", 0.01, 14.0], ["snowtree", 0.01, 16.0], ["grass", 0.02, 0.0]],
	WorldGen.SCHNEE: [["snowtree", 0.012, 16.0], ["snowrock", 0.01, 16.0]],
	WorldGen.GEBIRGE: [["rock", 0.07, 20.0]],
	WorldGen.STRAND: [["rock", 0.004, 12.0]],
	WorldGen.EIS: [["snowrock", 0.004, 14.0]],
}
# Kräuter je Landschaft
const BIOME_HERB := {
	WorldGen.WIESE: "heilkraut", WorldGen.WALD: "heilkraut", WorldGen.TAIGA: "heilkraut", WorldGen.STEPPE: "heilkraut",
	WorldGen.DUNKELWALD: "schattenmoos", WorldGen.SUMPF: "schattenmoos", WorldGen.DSCHUNGEL: "schattenmoos",
	WorldGen.WUESTE: "feuerbluete", WorldGen.GEBIRGE: "feuerbluete", WorldGen.TUNDRA: "feuerbluete",
}
var herb_uid := 0


func _load_chunk(k: Vector2i) -> void:
	var o := Vector2(k) * CHUNK_PX
	var T := float(WorldGen.TILE)
	# Landschaft je Feld, mit 1 Feld Rand (für weiche Übergänge im Boden)
	var bio := PackedByteArray()
	bio.resize(34 * 34)
	for j in 34:
		for i in 34:
			bio[j * 34 + i] = biome_at(o + Vector2((i - 1) * T + T * 0.5, (j - 1) * T + T * 0.5))
	# Höhen an den Feld-Ecken (33 × 33)
	var hs := PackedFloat32Array()
	hs.resize((CHUNK + 1) * (CHUNK + 1))
	for j in CHUNK + 1:
		for i in CHUNK + 1:
			hs[j * (CHUNK + 1) + i] = height_raw_at(o + Vector2(i * T, j * T))
	var body := StaticBody2D.new()
	body.collision_layer = 1
	body.position = o
	# Wasser und Gipfel: Reihen zu Rechtecken zusammenfassen
	for j in CHUNK:
		var i := 0
		while i < CHUNK:
			if WorldGen.WALKABLE[bio[(j + 1) * 34 + i + 1]]:
				i += 1
				continue
			var i0 := i
			while i < CHUNK and not WorldGen.WALKABLE[bio[(j + 1) * 34 + i + 1]]:
				i += 1
			var cs := CollisionShape2D.new()
			var sh := RectangleShape2D.new()
			sh.size = Vector2((i - i0) * T, T)
			cs.shape = sh
			cs.position = Vector2((i0 + i) * 0.5 * T, (j + 0.5) * T)
			body.add_child(cs)
	# Pflanzen und Felsen (für denselben Seed immer gleich)
	var r := RandomNumberGenerator.new()
	r.seed = hash(Vector3i(k.x, k.y, world_seed))
	var my_pois := _roll_poi(k, o, bio)
	var props := []
	var obst := []
	var my_herbs := []
	for j in CHUNK:
		for i in CHUNK:
			var b: int = bio[(j + 1) * 34 + i + 1]
			var roll := r.randf()
			var jit := Vector2(r.randf_range(-24, 24), r.randf_range(-24, 24))
			var p := o + Vector2((i + 0.5) * T, (j + 0.5) * T) + jit
			if p.distance_squared_to(camp_pos) < VILLAGE_R * VILLAGE_R or p.distance_squared_to(dragon_pos) < 450.0 * 450.0:
				continue
			var near_poi := false
			for pi in my_pois:
				if p.distance_squared_to(pi["pos"]) < 200.0 * 200.0:
					near_poi = true
			if near_poi:
				continue
			if not PROPS.has(b):
				continue
			var acc := 0.0
			for row in PROPS[b]:
				acc += float(row[1])
				if roll < acc:
					var rad: float = row[2]
					if rad > 0.0 and _near_waystone(p, 80.0):
						break
					props.append([p, row[0], rad, r.randf()])
					if rad > 0.0:
						obst.append([p, rad])
						var cs := CollisionShape2D.new()
						var sh := CircleShape2D.new()
						sh.radius = rad * 0.75
						cs.shape = sh
						cs.position = p - o
						body.add_child(cs)
					break
			if roll > 0.9965 and BIOME_HERB.has(b):
				herb_uid += 1
				var hb := [p + Vector2(20, 10), BIOME_HERB[b], 0.0, herb_uid]
				herbs.append(hb)
				my_herbs.append(hb)
	add_child(body)
	# Orte: Säulen der Ruine blockieren
	for pi in my_pois:
		pois[pi["id"]] = pi
		for q in pi.get("pillars", []):
			obst.append([q, 14.0])
			var cs := CollisionShape2D.new()
			var sh := CircleShape2D.new()
			sh.radius = 11.0
			cs.shape = sh
			cs.position = q - o
			body.add_child(cs)
	var data := {"biomes": bio, "heights": hs, "props": props, "obst": obst, "body": body, "herbs": my_herbs, "pois": my_pois}
	chunks[k] = data
	chunk_loaded.emit(k, data)


# ---------- Orte voller Überraschungen ----------
# ruine: Säulenring mit Truhe, bewacht von Untoten
# lager: Monsterlager mit Anführer, Truhe erst nach dem Sieg
# schrein: alter Stein, schenkt einen Segen
# truhe: einsame Truhe – manchmal ein Hinterhalt
const POI_KINDS := [["ruine", 3], ["lager", 4], ["schrein", 2], ["truhe", 3]]
const POI_NAMES := {"ruine": "Vergessene Ruine", "lager": "Monsterlager", "schrein": "Alter Schrein", "truhe": "Verlorene Truhe"}
var pois := {}          # id -> Ort (nur in geladenen Stücken)
var poi_done := {}      # id -> true (geplündert / besiegt) oder Zeitpunkt (Schrein)
var poi_seen := {}      # id -> [Position, Art] (auf der Karte sichtbar)


func _roll_poi(k: Vector2i, o: Vector2, bio: PackedByteArray) -> Array:
	var out := []
	var r2 := RandomNumberGenerator.new()
	r2.seed = hash(Vector3i(k.x * 7 + 3, k.y * 13 + 5, world_seed + 99))
	if r2.randf() > 0.34:
		return out
	# Platz in der Mitte des Stücks auf festem, flachem Land
	for t in 10:
		var i := r2.randi_range(6, CHUNK - 7)
		var j := r2.randi_range(6, CHUNK - 7)
		var b: int = bio[(j + 1) * 34 + i + 1]
		if not WorldGen.WALKABLE[b] or b == WorldGen.GEBIRGE or b == WorldGen.STRAND:
			continue
		var p := o + Vector2((i + 0.5) * WorldGen.TILE, (j + 0.5) * WorldGen.TILE)
		if p.distance_to(camp_pos) < 2600.0 or p.distance_to(dragon_pos) < 1500.0 or _near_waystone(p, 300.0):
			continue
		var total := 0
		for row in POI_KINDS:
			total += int(row[1])
		var roll := r2.randi() % total
		var kind: String = POI_KINDS[0][0]
		for row in POI_KINDS:
			roll -= int(row[1])
			if roll < 0:
				kind = row[0]
				break
		var id := "poi_%d_%d" % [k.x, k.y]
		var pi := {"id": id, "kind": kind, "pos": p, "level": maxi(1, level_at(p)), "rnd": r2.randf()}
		if kind == "ruine":
			var pil := []
			for a in 8:
				if a == 2:
					continue   # Lücke als Eingang
				pil.append(p + Vector2.RIGHT.rotated(float(a) / 8.0 * TAU) * 120.0)
			pi["pillars"] = pil
		out.append(pi)
		break
	return out


func poi_at(p: Vector2, dist: float):
	for id in pois:
		if p.distance_to(pois[id]["pos"]) < dist:
			return pois[id]
	return null


func _unload_chunk(k: Vector2i) -> void:
	var data: Dictionary = chunks[k]
	for pi in data["pois"]:
		pois.erase(pi["id"])
	for hb in data["herbs"]:
		herbs.erase(hb)
	(data["body"] as Node).queue_free()
	chunks.erase(k)
	chunk_unloaded.emit(k)


func _add_waystone(id: String, n: String, p: Vector2, on: bool) -> void:
	var w := Waystone.new()
	w.id = id
	w.stone_name = n
	w.position = p
	w.active = on
	add_child(w)
	waystones.append(w)


func _near_waystone(p: Vector2, dist: float) -> bool:
	for w in waystones:
		if p.distance_to(w.position) < dist:
			return true
	return false


func waystone_by_id(id: String):
	for w in waystones:
		if w.id == id:
			return w
	return null


# Die n-nächsten Wegsteine zu einem Punkt (ohne Dorf)
func nearest_waystones(p: Vector2, n: int) -> Array:
	var list := []
	for w in waystones:
		if w.id != "dorf":
			list.append(w)
	list.sort_custom(func(a, b) -> bool: return a.position.distance_squared_to(p) < b.position.distance_squared_to(p))
	return list.slice(0, n)


# Gibt true zurück, wenn der Stein neu aktiviert wurde.
func activate_waystone(id: String, effect: bool) -> bool:
	var w = waystone_by_id(id)
	if w == null or w.active:
		return false
	w.active = true
	if effect:
		w.flash = 1.2
	return true


# Haus mit vier Wänden und einer Tür vorne (unten), damit man hineingehen kann
const WALL_T := 10.0
const DOOR_W := 44.0
var wall_bodies := []


func _house_walls(r: Rect2) -> void:
	_static_rect(Rect2(r.position, Vector2(r.size.x, WALL_T)))
	_static_rect(Rect2(r.position, Vector2(WALL_T, r.size.y)))
	_static_rect(Rect2(Vector2(r.end.x - WALL_T, r.position.y), Vector2(WALL_T, r.size.y)))
	var side := (r.size.x - DOOR_W) / 2.0
	_static_rect(Rect2(Vector2(r.position.x, r.end.y - WALL_T), Vector2(side, WALL_T)))
	_static_rect(Rect2(Vector2(r.end.x - side, r.end.y - WALL_T), Vector2(side, WALL_T)))


# Hauswände, die später wieder entfernt werden (fremde Orte)
func house_walls_tracked(r: Rect2) -> Array:
	var out := []
	out.append(_static_rect(Rect2(r.position, Vector2(r.size.x, WALL_T))))
	out.append(_static_rect(Rect2(r.position, Vector2(WALL_T, r.size.y))))
	out.append(_static_rect(Rect2(Vector2(r.end.x - WALL_T, r.position.y), Vector2(WALL_T, r.size.y))))
	var side := (r.size.x - DOOR_W) / 2.0
	out.append(_static_rect(Rect2(Vector2(r.position.x, r.end.y - WALL_T), Vector2(side, WALL_T))))
	out.append(_static_rect(Rect2(Vector2(r.end.x - side, r.end.y - WALL_T), Vector2(side, WALL_T))))
	return out


func add_house(r: Rect2) -> void:
	if not houses.has(r):
		houses.append(r)
	_house_walls(r)
	queue_redraw()


# Palisaden-Stück: hält Monster ab (Ebene 16), Bewohner und Held gehen hindurch
func add_wall_segment(a: Vector2, b: Vector2) -> void:
	var body := StaticBody2D.new()
	body.collision_layer = 16
	body.position = (a + b) * 0.5
	body.rotation = (b - a).angle()
	var cs := CollisionShape2D.new()
	var shape := RectangleShape2D.new()
	shape.size = Vector2(a.distance_to(b) + 6.0, 14.0)
	cs.shape = shape
	body.add_child(cs)
	add_child(body)
	wall_bodies.append(body)


func _static_rect(r: Rect2) -> StaticBody2D:
	var body := StaticBody2D.new()
	body.collision_layer = 1
	body.position = r.get_center()
	var cs := CollisionShape2D.new()
	var shape := RectangleShape2D.new()
	shape.size = r.size
	cs.shape = shape
	body.add_child(cs)
	add_child(body)
	return body


func _add_obstacle(p: Vector2, r: float, kind: String) -> void:
	obstacles.append([p, r, kind])
	var body := StaticBody2D.new()
	body.collision_layer = 1
	body.position = p
	var cs := CollisionShape2D.new()
	var shape := CircleShape2D.new()
	shape.radius = r * 0.75
	cs.shape = shape
	body.add_child(cs)
	add_child(body)


func _near_obstacle(p: Vector2, dist: float) -> bool:
	for o in obstacles:
		if p.distance_to(o[0]) < dist + o[1]:
			return true
	return false


func blocked(p: Vector2) -> bool:
	for o in obstacles:
		if p.distance_squared_to(o[0]) < o[1] * o[1] * 0.5:
			return true
	var ck: Vector2i = chunk_of(p)
	if chunks.has(ck):
		for o in chunks[ck]["obst"]:
			if p.distance_squared_to(o[0]) < o[1] * o[1] * 0.5:
				return true
	return false


# Kräuter rund ums Dorf (draußen wachsen sie in den geladenen Stücken)
func place_herbs() -> void:
	for row in Data.HERBS[0]:
		for i in int(row[1]) + 4:
			var p := Vector2(camp_pos.x + rng.randf_range(-440, 420), camp_pos.y + rng.randf_range(-600, 600))
			if _near_obstacle(p, 30) or blocked(p):
				continue
			herb_uid += 1
			herbs.append([p, row[0], 0.0, herb_uid])


# Zufälliger begehbarer Punkt in einem Gefahren-Ring (0 = Dorf … 4 = tödlich)
const RING_DIST := [[200.0, 800.0], [2000.0, 30000.0], [70000.0, 110000.0], [140000.0, 200000.0], [220000.0, 300000.0]]
func random_point(z: int) -> Vector2:
	var rd: Array = RING_DIST[clampi(z, 0, 4)]
	var p := land_point(camp_pos, rd[0], rd[1], 80)
	return p if p != Vector2.INF else camp_pos + Vector2(200, 0)


# Alte Draufsicht (F3): nur das Dorf
func _draw() -> void:
	# Dorf
	draw_circle(camp_pos, 380, Color(0.3, 0.38, 0.22, 0.5))
	for b in bushes:
		draw_circle(b, 16, Color(0.15, 0.32, 0.15))
		draw_circle(b + Vector2(-5, -3), 3, Color(0.75, 0.15, 0.25))
		draw_circle(b + Vector2(5, 2), 3, Color(0.75, 0.15, 0.25))
		draw_circle(b + Vector2(1, -7), 3, Color(0.75, 0.15, 0.25))
	for h in houses:
		draw_rect(Rect2(h.position + Vector2(6, 8), h.size), Color(0, 0, 0, 0.3))
		draw_rect(h, Color(0.42, 0.3, 0.2))
		var roof := PackedVector2Array([h.position, h.position + Vector2(h.size.x, 0), h.get_center() + Vector2(0, -h.size.y * 0.15)])
		draw_rect(Rect2(h.position, Vector2(h.size.x, h.size.y * 0.55)), Color(0.5, 0.2, 0.15))
		draw_colored_polygon(roof, Color(0.58, 0.25, 0.18))
		draw_rect(h, Color(0.2, 0.14, 0.1), false, 2)
	# Lager
	draw_rect(Rect2(storage_pos - Vector2(34, 26), Vector2(68, 52)), Color(0.35, 0.26, 0.16))
	draw_rect(Rect2(storage_pos - Vector2(34, 26), Vector2(68, 52)), Color(0.2, 0.14, 0.08), false, 3)
	var f := ThemeDB.fallback_font
	draw_string(f, storage_pos + Vector2(-40, 44), "Lager", HORIZONTAL_ALIGNMENT_CENTER, 80, 13, Color(0.9, 0.85, 0.7))
	draw_string(f, camp_pos + Vector2(-150, -230), "DORF MORGENROT", HORIZONTAL_ALIGNMENT_CENTER, 300, 22, Color(0.95, 0.88, 0.65, 0.7))
	# Hindernisse
	for o in obstacles:
		var p: Vector2 = o[0]
		var r: float = o[1]
		draw_circle(p + Vector2(6, 9), r, Color(0, 0, 0, 0.3))
		match o[2]:
			"tree":
				draw_circle(p, r, Color(0.13, 0.27, 0.12))
				draw_circle(p + Vector2(-r * 0.3, -r * 0.3), r * 0.65, Color(0.18, 0.36, 0.16))
			"darktree":
				draw_circle(p, r, Color(0.06, 0.13, 0.08))
				draw_circle(p + Vector2(-r * 0.3, -r * 0.3), r * 0.6, Color(0.09, 0.19, 0.11))
			"deadtree":
				draw_circle(p, r * 0.35, Color(0.25, 0.2, 0.16))
				for i in 5:
					var a := float(i) * 1.3
					draw_line(p, p + Vector2.RIGHT.rotated(a) * r, Color(0.28, 0.22, 0.17), 3)
			"pillar":
				draw_rect(Rect2(p - Vector2(r, r) * 0.7, Vector2(r, r) * 1.4), Color(0.45, 0.43, 0.4))
				draw_rect(Rect2(p - Vector2(r, r) * 0.7, Vector2(r, r) * 1.4), Color(0.25, 0.24, 0.22), false, 2)
			"rock":
				draw_circle(p, r, Color(0.16, 0.13, 0.13))
				draw_line(p + Vector2(-r * 0.5, 0), p + Vector2(r * 0.3, r * 0.3), Color(1.0, 0.4, 0.1, 0.6), 2)
