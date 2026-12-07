# Andere Siedlungen in der Welt: eigene Namen, Völker, Bewohner und Wirtschaft.
# Weit weg werden sie nur als Zahlen weitergerechnet (einmal pro Spieltag).
# Kommt der Held näher als SHOW_R, entstehen Häuser, Wege und Bewohner wirklich.
extends Node

const Data = preload("res://scripts/data.gd")
const WorldGen = preload("res://scripts/worldgen.gd")
const Folk = preload("res://scripts/folk.gd")
const HeroLook = preload("res://scripts/hero_look.gd")

const COUNT := 12
const SHOW_R := 2600.0     # ab dieser Entfernung wird der Ort aufgebaut
const HIDE_R := 3400.0     # ab dieser Entfernung wieder abgebaut
const SEEN_R := 4000.0     # ab hier gilt der Ort als entdeckt
const NAMES := ["Eichenfurt", "Grauhall", "Silberbach", "Dornwacht", "Rabenstein", "Lindhain", "Kaltenbrunn", "Falkenruh",
	"Mooswinkel", "Steinhag", "Birkenau", "Wolfsklamm", "Nebelsee", "Sonnfeld", "Eisenhut", "Tannweiler", "Rotbuche", "Hirschgrund"]
const NAMES_ELF := ["Lethanil", "Sylvaren", "Aelmora", "Thirindel", "Caelwyn", "Mirithel"]
const NAMES_ZWERG := ["Khazdrum", "Barak Tor", "Grimmhall", "Eisenhalle", "Dolgrim", "Thrainsfeste"]
const NAMES_ORK := ["Gorzak", "Ugrash", "Mok Dur", "Krazhal", "Burzog", "Narghul"]
const RACE_NAMES := {"mensch": "Menschen", "elf": "Elfen", "zwerg": "Zwerge", "ork": "Orks"}

var main
var list := []            # Orte: siehe _new_town
var near := -1            # Ort, der gerade aufgebaut ist
var folk := []            # Bewohner des aufgebauten Orts
var bodies := []          # Wände der Häuser des aufgebauten Orts
var check_t := 0.0
var built_pop := -1


func setup(m) -> void:
	main = m
	generate()


# ---------- Erzeugen ----------
func _race_for(biome: int, rng: RandomNumberGenerator) -> String:
	var r := rng.randf()
	match biome:
		WorldGen.WALD, WorldGen.DSCHUNGEL, WorldGen.DUNKELWALD:
			return "elf" if r < 0.6 else "mensch"
		WorldGen.GEBIRGE, WorldGen.TUNDRA, WorldGen.TAIGA, WorldGen.SCHNEE:
			return "zwerg" if r < 0.65 else "mensch"
		WorldGen.STEPPE, WorldGen.WUESTE, WorldGen.SUMPF:
			return "ork" if r < 0.6 else "mensch"
	return "mensch" if r < 0.75 else ["elf", "zwerg"][rng.randi() % 2]


func _site_ok(p: Vector2) -> bool:
	var w = main.world
	if not w.bounds.grow(-3000.0).has_point(p):
		return false
	# Mitte und ein Ring drumherum müssen begehbar sein
	if not w.walkable(p):
		return false
	for i in 8:
		if not w.walkable(p + Vector2.RIGHT.rotated(i * TAU / 8.0) * 420.0):
			return false
	if p.distance_to(w.camp_pos) < 5000.0 or p.distance_to(w.dragon_pos) < 6000.0:
		return false
	for t in list:
		if p.distance_to(t["pos"]) < 14000.0:
			return false
	return true


func generate() -> void:
	list.clear()
	var w = main.world
	var rng := RandomNumberGenerator.new()
	rng.seed = int(w.world_seed) * 31 + 7
	var used := {}
	# ein Nachbardorf in Reichweite, die anderen über die ganze Welt verteilt
	for tries in 400:
		if list.size() >= COUNT:
			break
		var p: Vector2
		if list.is_empty():
			p = w.camp_pos + Vector2.RIGHT.rotated(rng.randf() * TAU) * rng.randf_range(6000.0, 9000.0)
		elif list.size() < 4:
			p = w.camp_pos + Vector2.RIGHT.rotated(rng.randf() * TAU) * rng.randf_range(18000.0, 60000.0)
		else:
			p = w.bounds.position + Vector2(rng.randf() * w.bounds.size.x, rng.randf() * w.bounds.size.y)
		if not _site_ok(p):
			continue
		var race := _race_for(w.biome_at(p), rng)
		var pool: Array = NAMES
		if race == "elf":
			pool = NAMES_ELF
		elif race == "zwerg":
			pool = NAMES_ZWERG
		elif race == "ork":
			pool = NAMES_ORK
		var nm: String = pool[rng.randi() % pool.size()]
		var k := 0
		while used.has(nm) and k < 20:
			nm = pool[rng.randi() % pool.size()]
			k += 1
		if used.has(nm):
			nm = NAMES[rng.randi() % NAMES.size()] + " " + str(list.size())
		used[nm] = true
		var pop: int = rng.randi_range(6, 30)
		if list.size() == COUNT - 1:
			pop = 44   # eine große Hauptstadt irgendwo in der Welt
		list.append(_new_town(list.size(), nm, race, p, pop, rng.randi()))
	for t in list:
		_update_tier(t, true)


func _new_town(id: int, nm: String, race: String, p: Vector2, pop: int, sd: int) -> Dictionary:
	var stock := {}
	for g in Data.GOODS_ORDER:
		stock[g] = 0
	stock["nahrung"] = pop * 6
	stock["holz"] = 40 + pop * 2
	stock["gold"] = pop * 25
	return {"id": id, "name": nm, "race": race, "pos": p, "pop": pop, "stock": stock, "tier": 0, "seed": sd,
		"build": [], "seen": false}


func _update_tier(t: Dictionary, quiet: bool) -> void:
	while int(t["tier"]) < Data.TIERS.size() - 1:
		var nt: Array = Data.TIERS[int(t["tier"]) + 1]
		if int(t["pop"]) < int(nt[1]) or int(t["stock"]["gold"]) < int(nt[2]) / 2:
			break
		t["tier"] = int(t["tier"]) + 1
		for b in nt[3]:
			if not (t["build"] as Array).has(b):
				(t["build"] as Array).append(b)
		if not quiet and bool(t["seen"]):
			main.log_msg("%s ist zu einem %s gewachsen." % [t["name"], Data.TIERS[int(t["tier"])][0]], Color(0.85, 0.85, 0.7))
	# Werkstätten, die zur Größe passen
	for wk in [["schmiede", 6], ["gerberei", 8], ["laden", 9], ["gasthaus", 11], ["training", 14]]:
		if int(t["pop"]) >= int(wk[1]) and not (t["build"] as Array).has(wk[0]):
			(t["build"] as Array).append(wk[0])


func tier_name(t: Dictionary) -> String:
	return str(Data.TIERS[int(t["tier"])][0])


func describe(t: Dictionary) -> String:
	return "%s · %s der %s · %d Bewohner" % [t["name"], tier_name(t), RACE_NAMES.get(t["race"], "Menschen"), int(t["pop"])]


# ---------- Wirtschaft aus der Ferne (einmal pro Spieltag) ----------
func simulate_day() -> void:
	for t in list:
		var s: Dictionary = t["stock"]
		var pop: int = int(t["pop"])
		var workers: float = pop * 0.75
		var tools: float = 1.25 if int(s["werkzeug"]) > 0 else 1.0
		s["nahrung"] += int(workers * 0.55 * 2.0 * tools * randf_range(0.8, 1.2)) - pop
		s["holz"] += int(workers * 0.25 * tools)
		s["stein"] += int(workers * 0.15 * tools)
		s["erz"] += int(workers * 0.05)
		s["fell"] += int(workers * 0.06)
		s["kraeuter"] += int(workers * 0.05)
		var b: Array = t["build"]
		if b.has("schmiede") and int(s["erz"]) >= 2:
			var n: int = mini(int(s["erz"]) / 2, 3)
			s["erz"] -= n * 2
			s["werkzeug"] += n
		if int(s["werkzeug"]) > 0:
			s["werkzeug"] = maxi(0, int(s["werkzeug"]) - maxi(1, pop / 8))
		if b.has("gerberei") and int(s["fell"]) >= 2:
			s["fell"] -= 2
			s["leder"] += 1
		# Handel und Gäste bringen Gold
		var gold_rate: float = 0.4 + (0.5 if b.has("laden") else 0.0) + (0.6 if b.has("gasthaus") else 0.0)
		s["gold"] += int(pop * gold_rate)
		# Hunger lässt Leute wegziehen, Überfluss lockt neue an
		if int(s["nahrung"]) < 0:
			s["nahrung"] = 0
			if pop > 4 and randf() < 0.5:
				t["pop"] = pop - 1
		elif int(s["nahrung"]) > pop * 4 and randf() < 0.25 + int(t["tier"]) * 0.08:
			t["pop"] = pop + 1
			s["nahrung"] -= 6
		_update_tier(t, false)


# ---------- Orte in der Nähe ----------
func town_at(p: Vector2, extra: float = 0.0) -> int:
	for t in list:
		if p.distance_to(t["pos"]) < radius(t) + extra:
			return int(t["id"])
	return -1


func radius(t: Dictionary) -> float:
	return 520.0 + float(Data.TIERS[int(t["tier"])][4]) * 260.0


# Häuser rund um den Platz: [Rect2, Art] (immer gleich für denselben Ort und dieselbe Größe)
func layout(t: Dictionary) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(t["seed"])
	var c: Vector2 = t["pos"]
	var homes: int = clampi(ceili(int(t["pop"]) / 4.0), 2, 18)
	var kinds: Array = []
	for b in t["build"]:
		kinds.append(b)
	for i in homes:
		kinds.append("haus")
	var out := []
	var slots := []
	# Plätze in Ringen um den Dorfplatz
	for ring in range(1, 7):
		var n: int = ring * 6
		for i in n:
			var a: float = (float(i) + rng.randf_range(-0.2, 0.2)) / n * TAU
			slots.append(c + Vector2(cos(a), sin(a) * 0.8) * (ring * 240.0 + rng.randf_range(-20, 20)))
	var w = main.world
	var si := 0
	for kd in kinds:
		var size: Vector2 = Vector2(150, 110) if kd == "haus" else Vector2(200, 120)
		while si < slots.size():
			var sp: Vector2 = slots[si]
			si += 1
			var r := Rect2(sp - size / 2.0, size)
			var ok: bool = w.walkable(r.position) and w.walkable(r.end) and w.walkable(r.get_center())
			for o in out:
				if (o[0] as Rect2).grow_individual(24.0, 70.0, 24.0, 16.0).intersects(r):
					ok = false
			if ok:
				out.append([r, kd])
				break
	return out


func door_out(r: Rect2) -> Vector2:
	return Vector2(r.get_center().x, r.end.y + 24.0)


func _process(delta: float) -> void:
	if main == null or main.player == null:
		return
	check_t -= delta
	if check_t > 0.0:
		return
	check_t = 0.5
	var pp: Vector2 = main.player.position
	for t in list:
		if not t["seen"] and pp.distance_to(t["pos"]) < SEEN_R:
			t["seen"] = true
			main.log_msg("Du entdeckst %s." % describe(t), Color(0.9, 0.85, 0.6))
	if near >= 0:
		var tn: Dictionary = list[near]
		if pp.distance_to(tn["pos"]) > HIDE_R:
			_unbuild()
		elif int(tn["pop"]) != built_pop and folk.size() < mini(int(tn["pop"]), 14):
			_spawn_folk(tn, 1)
			built_pop = int(tn["pop"])
	if near < 0:
		for t in list:
			if pp.distance_to(t["pos"]) < SHOW_R:
				_build(t)
				break


var houses_now := []      # [Rect2, Art] des aufgebauten Orts


func _build(t: Dictionary) -> void:
	near = int(t["id"])
	houses_now = layout(t)
	built_pop = int(t["pop"])
	for h in houses_now:
		var r: Rect2 = h[0]
		bodies.append_array(main.world.house_walls_tracked(r))
	_spawn_folk(t, mini(int(t["pop"]), 14))
	if main.view3d != null and main.view3d.has_method("build_town"):
		main.view3d.build_town(t, houses_now)


func _unbuild() -> void:
	for b in bodies:
		if is_instance_valid(b):
			(b as Node).queue_free()
	bodies.clear()
	for f in folk:
		if is_instance_valid(f):
			f.remove_from_group("townsfolk")
			f.queue_free()
	folk.clear()
	houses_now = []
	near = -1
	if main.view3d != null and main.view3d.has_method("clear_town"):
		main.view3d.clear_town()


func _spawn_folk(t: Dictionary, n: int) -> void:
	var homes := []
	var works := []
	for h in houses_now:
		if h[1] == "haus":
			homes.append(h[0])
		else:
			works.append(h[0])
	if homes.is_empty():
		return
	for i in n:
		var g: String = "m" if randf() < 0.5 else "w"
		var f := Folk.new()
		var home: Rect2 = homes[(folk.size()) % homes.size()]
		var kid: bool = randf() < 0.2
		var role: String = "kind" if kid else Data.JOBS[randi() % Data.JOBS.size()]
		var wk := Rect2()
		if not kid and not works.is_empty() and randf() < 0.4:
			wk = works[randi() % works.size()]
			role = _role_for(str(_kind_of(wk)), role)
		var nl: Array = Data.NAMES_M if g == "m" else Data.NAMES_W
		var nm: String = nl[randi() % nl.size()]
		for k in 20:
			if not _name_used(nm):
				break
			nm = nl[randi() % nl.size()]
		f.setup(main, self, nm, g, str(t["race"]), role, home, wk, t["pos"])
		main.entities.add_child(f)
		folk.append(f)


func _name_used(nm: String) -> bool:
	for f in folk:
		if f.npc_name == nm:
			return true
	return false


func _kind_of(r: Rect2) -> String:
	for h in houses_now:
		if h[0] == r:
			return str(h[1])
	return "haus"


func _role_for(kind: String, fallback: String) -> String:
	if Data.WORKSHOPS.has(kind):
		return str(Data.WORKSHOPS[kind]["role"])
	return fallback


# ---------- Speichern ----------
func to_dict() -> Dictionary:
	var out := {}
	for t in list:
		out[str(t["id"])] = {"pop": t["pop"], "stock": t["stock"], "tier": t["tier"], "build": t["build"], "seen": t["seen"]}
	return {"seed": main.world.world_seed, "towns": out}


func from_dict(d: Dictionary) -> void:
	if int(d.get("seed", -1)) != int(main.world.world_seed):
		return
	var ts: Dictionary = d.get("towns", {})
	for t in list:
		var k := str(t["id"])
		if not ts.has(k):
			continue
		var v: Dictionary = ts[k]
		t["pop"] = int(v.get("pop", t["pop"]))
		t["tier"] = int(v.get("tier", t["tier"]))
		t["build"] = v.get("build", t["build"])
		t["seen"] = bool(v.get("seen", false))
		var st: Dictionary = v.get("stock", {})
		for g in t["stock"]:
			t["stock"][g] = int(st.get(g, t["stock"][g]))
	if near >= 0:
		_unbuild()
