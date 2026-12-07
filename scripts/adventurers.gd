# Abenteurer: eigenständige Heldinnen und Helden, die durch die ganze Welt ziehen.
# Sie jagen Monster passend zu ihrer Stufe, verdienen Gold und geben es in Orten aus
# (Gasthaus, Laden, Trainingsplatz) – auch in Morgenrot. Weit weg vom Helden wird nur
# gerechnet; in seiner Nähe laufen sie als echte Figuren herum und kämpfen wirklich.
extends Node

const Data = preload("res://scripts/data.gd")
const HeroLook = preload("res://scripts/hero_look.gd")
const Adventurer = preload("res://scripts/adventurer.gd")

const COUNT := 40
const SHOW_R := 2400.0
const HIDE_R := 3200.0
const MAX_SHOWN := 12
const SPEED := 110.0
const LEVEL_DIST := 16000.0   # alle 500 m vom Dorf steigt die Monsterstufe um 1
const TITLES_M := ["", "", "der Tapfere", "der Unerschrockene", "Wolfsbann", "Klingentänzer", "der Graue", "Eisenfaust", "Sturmauge"]
const TITLES_W := ["", "", "die Tapfere", "die Unerschrockene", "Wolfsbann", "Klingentänzerin", "die Graue", "Eisenfaust", "Sturmauge"]

var main
var list := []      # Abenteurer (siehe _new)
var shown := {}     # id -> Figur
var tick_t := 0.0
var next_id := 0
var visits := 0     # Besuche in Morgenrot (für die Anzeige)
var earned := 0     # Gold, das Abenteurer in Morgenrot gelassen haben


func setup(m) -> void:
	main = m
	for i in COUNT:
		list.append(_new(i < 10))


# Ein neuer Abenteurer. near_home = startet bei Morgenrot (die ersten 10)
func _new(near_home: bool) -> Dictionary:
	var g: String = "m" if randf() < 0.55 else "w"
	var races := ["mensch", "mensch", "mensch", "elf", "zwerg", "ork"]
	var race: String = races[randi() % races.size()]
	var nl: Array = Data.NAMES_M if g == "m" else Data.NAMES_W
	var lk := HeroLook.random_look(g)
	lk["cape"] = randi() % HeroLook.CAPE_COLORS.size()
	var lvl: int = randi_range(1, 4) if near_home else randi_range(1, 14)
	var home := -1
	var pos: Vector2 = main.world.camp_pos + Vector2(randf_range(-300, 300), randf_range(-300, 300))
	if not near_home and main.towns != null and not main.towns.list.is_empty():
		var t: Dictionary = main.towns.list[randi() % main.towns.list.size()]
		home = int(t["id"])
		pos = (t["pos"] as Vector2) + Vector2(randf_range(-200, 200), randf_range(-200, 200))
	next_id += 1
	var a := {"id": next_id, "name": nl[randi() % nl.size()], "gender": g, "race": race, "look": lk,
		"level": lvl, "xp": 0.0, "gold": randi_range(5, 30) * lvl, "hp": 1.0, "weapon": 0 if lvl < 5 else (1 if lvl < 10 else 2),
		"pos": pos, "goal": pos, "mode": "stadt", "town": home, "mode_t": randf_range(0.0, 60.0), "kills": 0,
		"title": (TITLES_M if g == "m" else TITLES_W)[randi() % TITLES_M.size()], "alive": true, "home": home}
	_plan_hunt(a)
	return a


func display_name(a: Dictionary) -> String:
	return str(a["name"]) + ((" " + str(a["title"])) if str(a["title"]) != "" else "")


# ---------- Orte, die Abenteurer besuchen ----------
# Morgenrot hat die id -1. Rückgabe: Position der Ortsmitte
func town_pos(id: int) -> Vector2:
	if id < 0 or main.towns == null or id >= main.towns.list.size():
		return main.world.camp_pos
	return main.towns.list[id]["pos"]


func _has(id: int, kind: String) -> bool:
	if id < 0:
		return main.settlement != null and main.settlement.count_buildings(kind) > 0
	return (main.towns.list[id]["build"] as Array).has(kind)


# Wie gern kommen Abenteurer in diesen Ort? (Gasthaus, Laden, Training, Größe)
func attraction(id: int) -> float:
	var v := 0.4
	for k in ["gasthaus", "laden", "training"]:
		if _has(id, k):
			v += 1.0
	var tier: int = main.settlement.tier if id < 0 else int(main.towns.list[id]["tier"])
	return v + tier * 0.3


func _pick_town(a: Dictionary) -> int:
	var best := -1
	var bs := -1.0
	var p: Vector2 = a["pos"]
	var ids: Array = [-1]
	if main.towns != null:
		for t in main.towns.list:
			ids.append(int(t["id"]))
	for id in ids:
		var d: float = p.distance_to(town_pos(id))
		var sc: float = attraction(id) / (1.0 + d / 12000.0) * randf_range(0.8, 1.2)
		# Morgenrot ist bekannt als Ort des Wiedergeborenen; wer dort angefangen hat, kehrt gern zurück
		if id < 0:
			sc *= 1.3 * (1.5 if int(a.get("home", 0)) < 0 else 1.0)
		if sc > bs:
			bs = sc
			best = id
	return best


func _plan_hunt(a: Dictionary) -> void:
	# Jagdgebiet passend zur Stufe: so weit vom Dorf weg, dass die Monster etwa gleich stark sind
	var lvl: int = int(a["level"])
	var w = main.world
	var want: float = clampf(lvl * LEVEL_DIST * randf_range(0.6, 1.0), 2600.0, 400000.0)
	var here: Vector2 = a["pos"]
	for i in 12:
		var p: Vector2 = w.camp_pos + Vector2.RIGHT.rotated(randf() * TAU) * want
		if p.distance_to(here) > 90000.0:
			p = here + (p - here).normalized() * 90000.0
		if w.bounds.has_point(p) and w.walkable(p):
			a["goal"] = p
			a["mode"] = "reise_jagd"
			return
	a["goal"] = here + Vector2.RIGHT.rotated(randf() * TAU) * 3000.0
	a["mode"] = "reise_jagd"


func _go_town(a: Dictionary) -> void:
	var id := _pick_town(a)
	a["town"] = id
	a["goal"] = town_pos(id) + Vector2(randf_range(-120, 120), randf_range(-80, 80))
	a["mode"] = "reise_stadt"


# ---------- Rechnen ----------
func _process(delta: float) -> void:
	if main == null or main.player == null or get_tree().paused:
		return
	tick_t += delta
	if tick_t < 1.0:
		return
	var dt: float = tick_t
	tick_t = 0.0
	var pp: Vector2 = main.player.position
	for a in list:
		if not a["alive"]:
			continue
		var fig = shown.get(a["id"])
		if fig != null and is_instance_valid(fig):
			a["pos"] = fig.position
		else:
			_far_step(a, dt)
		_mode_step(a, dt)
		# auftauchen / verschwinden
		var d: float = (a["pos"] as Vector2).distance_to(pp)
		if fig == null and d < SHOW_R and shown.size() < MAX_SHOWN:
			_show(a)
		elif fig != null and (d > HIDE_R or not is_instance_valid(fig)):
			_hide(a)
	# Gefallene ersetzen: neue, junge Abenteurer brechen auf
	for i in list.size():
		if not list[i]["alive"] and randf() < 0.002 * dt:
			list[i] = _new(randf() < 0.3)


func _far_step(a: Dictionary, dt: float) -> void:
	var p: Vector2 = a["pos"]
	var g: Vector2 = a["goal"]
	if p.distance_to(g) > 20.0:
		a["pos"] = p.move_toward(g, SPEED * dt)


func _mode_step(a: Dictionary, dt: float) -> void:
	a["mode_t"] = float(a["mode_t"]) + dt
	var arrived: bool = (a["pos"] as Vector2).distance_to(a["goal"]) < 40.0
	match str(a["mode"]):
		"reise_jagd":
			if arrived:
				a["mode"] = "jagd"
				a["mode_t"] = 0.0
		"jagd":
			if not shown.has(a["id"]) and float(a["mode_t"]) > 8.0:
				a["mode_t"] = 0.0
				_far_fight(a)
				if not a["alive"]:
					return
				# neues Wild in der Nähe suchen
				a["goal"] = (a["pos"] as Vector2) + Vector2.RIGHT.rotated(randf() * TAU) * 400.0
			if float(a["hp"]) < 0.35 or int(a["gold"]) > 40 + int(a["level"]) * 25:
				_go_town(a)
		"reise_stadt":
			if arrived:
				a["mode"] = "stadt"
				a["mode_t"] = 0.0
				_visit(a)
		"stadt":
			if float(a["mode_t"]) > 70.0:
				_plan_hunt(a)


# Kampf aus der Ferne: Erfolg hängt vom Unterschied zwischen Stufe und Gebiet ab
func _far_fight(a: Dictionary) -> void:
	var zl: int = maxi(1, main.world.level_at(a["pos"]))
	var lvl: int = int(a["level"])
	var power: float = lvl + int(a["weapon"]) * 1.5
	var win: float = clampf(0.55 + (power - zl) * 0.1, 0.05, 0.97)
	if randf() < win:
		a["kills"] = int(a["kills"]) + 1
		a["gold"] = int(a["gold"]) + randi_range(2, 6) * zl
		gain_xp(a, 10.0 * zl)
	else:
		a["hp"] = float(a["hp"]) - 0.22 * (1.0 + maxf(0.0, zl - power) * 0.25)
		if float(a["hp"]) <= 0.0:
			# meist gerettet, manchmal tödlich
			if randf() < 0.35:
				_die(a, "fiel im Kampf")
			else:
				a["hp"] = 0.15
				_go_town(a)


func gain_xp(a: Dictionary, x: float) -> void:
	a["xp"] = float(a["xp"]) + x
	var need: float = 60.0 * pow(int(a["level"]), 1.4)
	while float(a["xp"]) >= need:
		a["xp"] = float(a["xp"]) - need
		a["level"] = int(a["level"]) + 1
		need = 60.0 * pow(int(a["level"]), 1.4)
		var fig = shown.get(a["id"])
		if fig != null and is_instance_valid(fig):
			fig.on_level()
			main.log_msg("%s erreicht Stufe %d." % [display_name(a), int(a["level"])], Color(0.7, 0.9, 1.0))


func _die(a: Dictionary, how: String) -> void:
	a["alive"] = false
	if int(a["level"]) >= 8 or shown.has(a["id"]):
		main.log_msg("Abenteuer-Kunde: %s (Stufe %d) %s." % [display_name(a), int(a["level"]), how], Color(0.8, 0.7, 0.7))
	if shown.has(a["id"]):
		_hide(a)


# Besuch im Ort: übernachten, einkaufen, trainieren – das Gold bleibt im Ort
func _visit(a: Dictionary) -> void:
	var id: int = int(a["town"])
	var spent := 0
	var lvl: int = int(a["level"])
	var what := []
	if _has(id, "gasthaus"):
		var inn: int = 4 + lvl * 2
		if int(a["gold"]) >= inn:
			a["gold"] = int(a["gold"]) - inn
			spent += inn
			what.append("Gasthaus")
			_take(id, "nahrung", 2)
	a["hp"] = 1.0
	if _has(id, "laden"):
		var tier: int = int(a["weapon"])
		var price: int = [0, 120, 400][mini(tier + 1, 2)] if tier < 2 else 0
		if tier < 2 and int(a["gold"]) >= price and _stock(id, "werkzeug") >= 1:
			a["gold"] = int(a["gold"]) - price
			a["weapon"] = tier + 1
			spent += price
			_take(id, "werkzeug", 1)
			what.append("neue Waffe")
		elif int(a["gold"]) >= 15 and _stock(id, "leder") >= 1:
			a["gold"] = int(a["gold"]) - 15
			spent += 15
			_take(id, "leder", 1)
			what.append("Lederzeug")
		elif int(a["gold"]) >= 8 and _stock(id, "kraeuter") >= 2:
			a["gold"] = int(a["gold"]) - 8
			spent += 8
			_take(id, "kraeuter", 2)
			what.append("Heilkräuter")
	if _has(id, "training"):
		var fee: int = 10 + lvl * 4
		if int(a["gold"]) >= fee:
			a["gold"] = int(a["gold"]) - fee
			spent += fee
			gain_xp(a, 25.0 * lvl)
			what.append("Training")
	if spent <= 0:
		return
	if id < 0:
		main.village["gold"] += spent
		visits += 1
		earned += spent
		main.log_msg("%s (Stufe %d) besucht Morgenrot: %s, +%d Gold." % [display_name(a), lvl, ", ".join(what), spent], Color(1.0, 0.85, 0.45))
	else:
		main.towns.list[id]["stock"]["gold"] = int(main.towns.list[id]["stock"]["gold"]) + spent


func _stock(id: int, g: String) -> int:
	if id < 0:
		return int(main.village[g])
	return int(main.towns.list[id]["stock"][g])


func _take(id: int, g: String, n: int) -> void:
	if id < 0:
		main.village[g] = maxi(0, int(main.village[g]) - n)
	else:
		main.towns.list[id]["stock"][g] = maxi(0, int(main.towns.list[id]["stock"][g]) - n)


# ---------- Echte Figuren in Heldennähe ----------
func _show(a: Dictionary) -> void:
	var f := Adventurer.new()
	f.setup(main, self, a)
	main.entities.add_child(f)
	shown[a["id"]] = f


func _hide(a: Dictionary) -> void:
	var f = shown.get(a["id"])
	shown.erase(a["id"])
	if f != null and is_instance_valid(f):
		a["pos"] = f.position
		f.remove_from_group("adventurers")
		f.remove_from_group("targets")
		f.queue_free()


func alive_count() -> int:
	var n := 0
	for a in list:
		if a["alive"]:
			n += 1
	return n


# ---------- Speichern ----------
func to_dict() -> Dictionary:
	var out := []
	for a in list:
		var c: Dictionary = a.duplicate()
		c["pos"] = [(a["pos"] as Vector2).x, (a["pos"] as Vector2).y]
		c["goal"] = [(a["goal"] as Vector2).x, (a["goal"] as Vector2).y]
		out.append(c)
	return {"list": out, "visits": visits, "earned": earned, "next_id": next_id}


func from_dict(d: Dictionary) -> void:
	var l: Array = d.get("list", [])
	if l.is_empty():
		return
	for id in shown.keys():
		var f = shown[id]
		if is_instance_valid(f):
			f.queue_free()
	shown.clear()
	list.clear()
	for c in l:
		var a: Dictionary = c
		a["pos"] = Vector2(float(c["pos"][0]), float(c["pos"][1]))
		a["goal"] = Vector2(float(c["goal"][0]), float(c["goal"][1]))
		for k in ["id", "level", "gold", "weapon", "town", "kills"]:
			a[k] = int(a[k])
		list.append(a)
	visits = int(d.get("visits", 0))
	earned = int(d.get("earned", 0))
	next_id = int(d.get("next_id", list.size()))
