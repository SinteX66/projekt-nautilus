# Die Karte: Zonen, Bäume, Ruinen, das Dorf. Alles mit Platzhalter-Grafik gezeichnet.
extends Node2D

const Data = preload("res://scripts/data.gd")

var obstacles := []      # [Position, Radius, Art]
var chop_trees := []     # Bäume, die der Holzfäller fällt
var bushes := []         # Beerensträucher für die Sammlerin
var herbs := []          # Kräuter: [Position, Kraut-ID, Nachwachs-Zeit (0 = da)]
var stations := {}       # Handwerk im Dorf: "alchemie"/"schmieden" -> Position
var houses := []         # Rect2
var deco := []           # [Position, Größe, Farbe, Art]
var ruin_walls := []     # Rect2
var camp_pos := Vector2(520, 1600)
var storage_pos := Vector2(390, 1480)
var dragon_pos := Vector2(5900, 1600)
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


func zone_at(x: float) -> int:
	for i in Data.ZONES.size():
		if x < Data.ZONES[i]["x1"]:
			return i
	return Data.ZONES.size() - 1


func road_y(x: float) -> float:
	return 1600.0 + sin(x / 520.0) * 140.0 + sin(x / 210.0) * 40.0


func build() -> void:
	rng.seed = 1337
	z_index = -10
	_walls()
	# Dorf
	houses = [Rect2(230, 1290, 130, 95), Rect2(610, 1300, 150, 105), Rect2(270, 1760, 130, 95), Rect2(640, 1770, 125, 95)]
	for h in houses:
		_house_walls(h)
	var fire := Campfire.new()
	fire.position = camp_pos
	add_child(fire)
	# Wegsteine (Dorf ist von Anfang an aktiv)
	for w in Data.WAYSTONES:
		var wx: float = w[2]
		var wy: float = road_y(wx) + float(w[3])
		if w[0] == "dorf":
			wy = camp_pos.y + float(w[3])
		_add_waystone(w[0], w[1], Vector2(wx, wy), w[4])
	# Bäume für den Holzfäller (nah am Dorf)
	for i in 9:
		var p := Vector2(rng.randf_range(760, 960), rng.randf_range(1150, 2050))
		if abs(p.y - road_y(p.x)) < 70:
			p.y += 160
		chop_trees.append(p)
		_add_obstacle(p, 16, "tree")
	for i in 7:
		bushes.append(Vector2(rng.randf_range(120, 480), rng.randf_range(1080, 2120)))
	# Handwerksplätze im Dorf
	stations = {"alchemie": Vector2(300, 1430), "schmieden": Vector2(700, 1450)}
	for st in stations.values():
		_add_obstacle(st, 14, "station")
	# Wald und Gelände pro Zone
	var counts := [0, 80, 150, 70, 55]
	for z in range(1, Data.ZONES.size()):
		var zd: Dictionary = Data.ZONES[z]
		var placed := 0
		var tries := 0
		while placed < counts[z] and tries < 4000:
			tries += 1
			var p := Vector2(rng.randf_range(zd["x0"] + 20, zd["x1"] - 20), rng.randf_range(80, Data.MAP_H - 80))
			if abs(p.y - road_y(p.x)) < 95:
				continue
			if p.distance_to(dragon_pos) < 480:
				continue
			if _near_obstacle(p, 60) or _near_waystone(p, 90.0):
				continue
			var kind := "tree"
			var r := rng.randf_range(16, 26)
			if z == 2:
				kind = "darktree"
			elif z == 3:
				kind = "pillar" if rng.randf() < 0.5 else "deadtree"
				r = rng.randf_range(14, 22)
			elif z == 4:
				kind = "rock"
				r = rng.randf_range(20, 38)
			_add_obstacle(p, r, kind)
			placed += 1
	# Ruinenmauern
	for i in 14:
		var p := Vector2(rng.randf_range(3900, 5100), rng.randf_range(200, Data.MAP_H - 200))
		if abs(p.y - road_y(p.x)) < 140:
			continue
		if _near_waystone(p, 320.0):
			continue
		var horizontal := rng.randf() < 0.5
		var r := Rect2(p, Vector2(rng.randf_range(120, 260), 22) if horizontal else Vector2(22, rng.randf_range(120, 260)))
		ruin_walls.append(r)
		_static_rect(r)
	# Dekoration (Gras, Steine, Knochen, Lava)
	for i in 3200:
		var p := Vector2(rng.randf_range(0, Data.MAP_W), rng.randf_range(0, Data.MAP_H))
		var z := zone_at(p.x)
		var col: Color = Data.ZONES[z]["color"].lightened(rng.randf_range(0.05, 0.2))
		var kind := "grass"
		if z >= 3 and rng.randf() < 0.25:
			kind = "bone"
			col = Color(0.75, 0.72, 0.65)
		if z == 4 and rng.randf() < 0.12:
			kind = "lava"
			col = Color(1.0, 0.35, 0.08)
		deco.append([p, rng.randf_range(2, 5), col, kind])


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


# Gibt true zurück, wenn der Stein neu aktiviert wurde.
func activate_waystone(id: String, effect: bool) -> bool:
	var w = waystone_by_id(id)
	if w == null or w.active:
		return false
	w.active = true
	if effect:
		w.flash = 1.2
	return true


func _walls() -> void:
	var w := Data.MAP_W
	var h := Data.MAP_H
	_static_rect(Rect2(-100, -100, w + 200, 100))
	_static_rect(Rect2(-100, h, w + 200, 100))
	_static_rect(Rect2(-100, 0, 100, h))
	_static_rect(Rect2(w, 0, 100, h))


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


func _static_rect(r: Rect2) -> void:
	var body := StaticBody2D.new()
	body.collision_layer = 1
	body.position = r.get_center()
	var cs := CollisionShape2D.new()
	var shape := RectangleShape2D.new()
	shape.size = r.size
	cs.shape = shape
	body.add_child(cs)
	add_child(body)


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
	for r in ruin_walls:
		if r.has_point(p):
			return true
	return false


# Kräuter verteilen (nach dem Wald, damit sie nicht in Bäumen stehen)
func place_herbs() -> void:
	herbs.clear()
	for z in Data.HERBS:
		for row in Data.HERBS[z]:
			for i in int(row[1]):
				var p := random_point(int(z))
				if int(z) == 0:
					p = Vector2(rng.randf_range(80, 940), rng.randf_range(1000, 2200))
					if _near_obstacle(p, 30) or blocked(p):
						continue
				herbs.append([p, row[0], 0.0])


func random_point(z: int) -> Vector2:
	var zd: Dictionary = Data.ZONES[z]
	for i in 40:
		var p := Vector2(rng.randf_range(zd["x0"] + 60, zd["x1"] - 60), rng.randf_range(120, Data.MAP_H - 120))
		if not _near_obstacle(p, 30) and not blocked(p):
			return p
	return Vector2((zd["x0"] + zd["x1"]) * 0.5, road_y((zd["x0"] + zd["x1"]) * 0.5))


func _draw() -> void:
	# Boden der Zonen mit weichem Übergang
	for z in Data.ZONES.size():
		var zd: Dictionary = Data.ZONES[z]
		draw_rect(Rect2(zd["x0"], 0, zd["x1"] - zd["x0"], Data.MAP_H), zd["color"])
		if z > 0:
			var prev: Color = Data.ZONES[z - 1]["color"]
			for s in 12:
				var f := float(s) / 12.0
				draw_rect(Rect2(zd["x0"] - 120 + s * 20, 0, 20, Data.MAP_H), prev.lerp(zd["color"], f))
	# Weg
	var pts := PackedVector2Array()
	var x := 0.0
	while x <= Data.MAP_W:
		pts.append(Vector2(x, road_y(x)))
		x += 40.0
	draw_polyline(pts, Color(0.32, 0.27, 0.2), 64.0)
	draw_polyline(pts, Color(0.38, 0.32, 0.24), 44.0)
	# Dekoration
	for d in deco:
		match d[3]:
			"grass":
				draw_line(d[0], d[0] + Vector2(-2, -d[1] * 1.6), d[2], 1.5)
				draw_line(d[0], d[0] + Vector2(2, -d[1] * 1.4), d[2], 1.5)
			"bone":
				draw_line(d[0], d[0] + Vector2(d[1] * 2.0, 1), d[2], 2.0)
			"lava":
				draw_circle(d[0], d[1] * 3.0, Color(1.0, 0.3, 0.05, 0.18))
				draw_circle(d[0], d[1] * 1.4, d[2])
	# Drachenhorst-Arena
	draw_circle(dragon_pos, 430, Color(0.12, 0.07, 0.06))
	draw_arc(dragon_pos, 430, 0, TAU, 64, Color(0.4, 0.15, 0.08), 6)
	for i in 18:
		var a := float(i) / 18.0 * TAU
		draw_line(dragon_pos + Vector2.RIGHT.rotated(a) * 300, dragon_pos + Vector2.RIGHT.rotated(a + 0.1) * 340, Color(0.8, 0.78, 0.7), 4)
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
	# Ruinenmauern
	for r in ruin_walls:
		draw_rect(Rect2(r.position + Vector2(5, 7), r.size), Color(0, 0, 0, 0.35))
		draw_rect(r, Color(0.42, 0.4, 0.37))
		draw_rect(r, Color(0.25, 0.24, 0.22), false, 2)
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
