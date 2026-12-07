# Die Siedlung: Häuser mit Betten, Familien, Kinder, Felder, Palisade und die Bauliste.
# Ideen aus Banished und Manor Lords (Familien brauchen Wohnraum, das Dorf wächst nur mit Häusern),
# RimWorld (Beziehungen entstehen von selbst) und Stardew Valley (fester Tagesablauf).
extends Node

const Data = preload("res://scripts/data.gd")
const NPC = preload("res://scripts/npc.gd")
const HeroLook = preload("res://scripts/hero_look.gd")
const Settings = preload("res://scripts/settings.gd")

var main
var houses := []     # {"rect": Rect2, "built": bool, "progress": float, "kind": "haus"/Werkstatt}
var fields := []     # {"rect": Rect2, "built": bool, "progress": float, "growth": float}
var wall := []       # {"a": Vector2, "b": Vector2, "built": bool, "progress": float}
var project := {}    # {"kind": "haus"/"feld"/"mauer", "idx": int}
var day := 0
var hungry := false
var last_tod := -1.0
var tick_t := 0.0
var plan_t := 0.0
var born := 0
var tier := 0        # Ausbaustufe (Data.TIERS)
var arrived := 0     # zugezogene Siedler
var used_names := {}

const WALL_CENTER := Vector2(520, 1600)
const WALL_RX := 500.0
const WALL_RY := 620.0
const WALL_SEGMENTS := 30


func setup(m) -> void:
	main = m
	for r in main.world.houses:
		houses.append({"rect": r, "built": true, "progress": 1.0, "kind": "haus"})
	# Palisade als Ellipse um das Dorf, mit Toren, wo der Weg hindurchführt
	for i in WALL_SEGMENTS:
		var a0 := float(i) / WALL_SEGMENTS * TAU
		var a1 := float(i + 1) / WALL_SEGMENTS * TAU
		var pa := WALL_CENTER + Vector2(cos(a0) * WALL_RX, sin(a0) * WALL_RY)
		var pb := WALL_CENTER + Vector2(cos(a1) * WALL_RX, sin(a1) * WALL_RY)
		var mid := (pa + pb) * 0.5
		if absf(mid.y - main.world.road_y(mid.x)) < 110.0:
			continue   # Tor
		pa.x = maxf(pa.x, 16.0)
		pb.x = maxf(pb.x, 16.0)
		wall.append({"a": pa, "b": pb, "built": false, "progress": 0.0})


# Die Startbewohner einziehen lassen
func spawn_start_villagers() -> void:
	for v in Data.VILLAGERS:
		var n = add_villager(v[0], v[1], v[2], v[3], float(v[4]), {})
		used_names[n.npc_name] = true
	# Wer zusammenpasst, wohnt am Anfang nicht automatisch zusammen: das entsteht am Lagerfeuer.


func add_villager(role: String, nm: String, pos: Vector2, g: String, years: float, lk: Dictionary):
	var npc := NPC.new()
	npc.setup(main, role, nm, pos, g, years, lk)
	main.entities.add_child(npc)
	assign_home(npc)
	return npc


func villagers() -> Array:
	var out := []
	for n in main.get_tree().get_nodes_in_group("npcs"):
		if n.resident:
			out.append(n)
	return out


func find(nm: String):
	for n in villagers():
		if n.npc_name == nm:
			return n
	return null


# ---------- Tageszeit ----------
func tod() -> float:
	return main.view3d.time_of_day if main.view3d != null else 0.45


func phase() -> String:
	var t := tod()
	if t >= 0.86 or t < 0.24:
		return "nacht"
	if t >= 0.75:
		return "abend"
	return "tag"


func days_per_year() -> float:
	# 2 Stunden Spielzeit = 1 Jahr
	return 7200.0 / maxf(60.0, Settings.day_length())


# ---------- Häuser und Betten ----------
func residents(idx: int) -> Array:
	var out := []
	for n in villagers():
		if n.home == idx:
			out.append(n)
	return out


func free_beds_in(idx: int) -> int:
	if idx < 0 or idx >= houses.size() or not houses[idx]["built"] or houses[idx].get("kind", "haus") != "haus":
		return 0
	return Data.HOUSE_BEDS - residents(idx).size()


func free_beds() -> int:
	var f := 0
	for i in houses.size():
		f += free_beds_in(i)
	return f


func beds_total() -> int:
	var b := 0
	for h in houses:
		if h["built"] and h.get("kind", "haus") == "haus":
			b += Data.HOUSE_BEDS
	return b


func assign_home(n) -> bool:
	var best := -1
	var best_free := 0
	for i in houses.size():
		var fb := free_beds_in(i)
		if fb > best_free:
			best_free = fb
			best = i
	n.home = best
	return best >= 0


func door_out(idx: int) -> Vector2:
	var r: Rect2 = houses[idx]["rect"]
	return Vector2(r.get_center().x, r.end.y + 24.0)


func bed_slot(n) -> int:
	var list := residents(n.home)
	return maxi(0, list.find(n))


func bed_rect(idx: int, slot: int) -> Rect2:
	var r: Rect2 = houses[idx]["rect"]
	var inner := r.size.x - 24.0
	var w := minf(24.0, inner / Data.HOUSE_BEDS - 4.0)
	var gap := (inner - w * Data.HOUSE_BEDS) / float(Data.HOUSE_BEDS - 1)
	return Rect2(r.position.x + 12.0 + slot * (w + gap), r.position.y + 14.0, w, 38.0)


func bed_pos(n) -> Vector2:
	if n.home < 0:
		return n.position
	var br := bed_rect(n.home, bed_slot(n))
	return br.get_center() + Vector2(0, 4)


func house_at(p: Vector2) -> int:
	for i in houses.size():
		if houses[i]["built"] and (houses[i]["rect"] as Rect2).grow(-6).has_point(p):
			return i
	return -1


# ---------- Ablauf ----------
func _process(delta: float) -> void:
	if main == null or get_tree().paused:
		return
	var t := tod()
	if last_tod >= 0.0 and t < last_tod - 0.5:
		_new_day()
	last_tod = t
	for f in fields:
		if f["built"] and float(f["growth"]) < 1.0:
			f["growth"] = minf(1.0, float(f["growth"]) + delta / 300.0)
	tick_t -= delta
	if tick_t <= 0.0:
		tick_t = 1.0
		_social(1.0)
	plan_t -= delta
	if plan_t <= 0.0:
		plan_t = 4.0
		_plan()


# Lagerfeuer: Gespräche, Freundschaft, Liebe
func fire_talk(n) -> String:
	if n.partner != "":
		var p = find(n.partner)
		if p != null and p.state == "fire":
			return "sitzt bei %s" % p.npc_name
	var best := ""
	var bv := 0.0
	for k in n.affection:
		if float(n.affection[k]) > bv:
			bv = float(n.affection[k])
			best = k
	if bv >= 60.0:
		return "plaudert mit %s ♥" % best
	if bv >= 20.0:
		return "plaudert mit %s" % best
	return "wärmt sich am Feuer"


func _social(dt: float) -> void:
	var at_fire := []
	for n in villagers():
		if n.state == "fire" and not n.is_child():
			at_fire.append(n)
	for i in at_fire.size():
		for j in range(i + 1, at_fire.size()):
			var a = at_fire[i]
			var b = at_fire[j]
			if a.position.distance_to(b.position) > 240.0:
				continue
			var gain := 0.35 * dt
			var romantic: bool = a.gender != b.gender and a.partner == "" and b.partner == "" and absf(a.age - b.age) < 15.0 and a.age >= 18.0 and b.age >= 18.0
			if romantic:
				# jeder mag nicht jeden gleich: der Name entscheidet über die „Chemie“
				var chem: float = 0.6 + float((a.npc_name + b.npc_name).hash() % 100) / 100.0
				gain = 0.9 * dt * chem
			a.affection[b.npc_name] = minf(100.0, float(a.affection.get(b.npc_name, 0.0)) + gain)
			b.affection[a.npc_name] = minf(100.0, float(b.affection.get(a.npc_name, 0.0)) + gain)
			if romantic and float(a.affection[b.npc_name]) >= 100.0 and float(b.affection[a.npc_name]) >= 100.0:
				_make_couple(a, b)


func _make_couple(a, b) -> void:
	a.partner = b.npc_name
	b.partner = a.npc_name
	main.log_msg("%s und %s haben sich verliebt und sind jetzt ein Paar." % [a.npc_name, b.npc_name], Color(1, 0.6, 0.75))
	main.float_text(a.position + Vector2(0, -50), "♥", Color(1, 0.4, 0.6), 22)
	main.float_text(b.position + Vector2(0, -50), "♥", Color(1, 0.4, 0.6), 22)
	_move_together(a, b)


# Paar zieht zusammen (in das Haus, in dem Platz ist)
func _move_together(a, b) -> bool:
	if a.home >= 0 and a.home == b.home:
		return true
	if a.home >= 0 and free_beds_in(a.home) >= 1:
		b.home = a.home
		return true
	if b.home >= 0 and free_beds_in(b.home) >= 1:
		a.home = b.home
		return true
	for i in houses.size():
		if free_beds_in(i) >= 2:
			a.home = i
			b.home = i
			return true
	return false


func _new_day() -> void:
	day += 1
	var people := villagers()
	# Essen: jeder Bewohner isst eine Portion am Tag
	# Erwachsene essen eine Portion am Tag, Kinder eine halbe
	var need := 0
	for pp in people:
		need += 1 if not pp.is_child() else 0
	need += ceili((people.size() - need) * 0.5)
	hungry = main.village["nahrung"] < need
	main.village["nahrung"] = maxi(0, main.village["nahrung"] - need)
	if hungry:
		main.log_msg("Im Dorf wird das Essen knapp. Es werden keine Kinder geboren.", Color(1, 0.7, 0.5))
	_economy_day()
	_reconsider_jobs()
	if main.towns != null:
		main.towns.simulate_day()
	_check_tier()
	_immigrants()
	# Älter werden
	var dpy := days_per_year()
	for n in people:
		n.age += 1.0 / dpy
		if n.is_child() and n.age >= Data.ADULT_AGE:
			n.level = 1
			n.set_role(choose_job(n))
			main.log_msg("%s ist erwachsen und wird %s." % [n.npc_name, n.role_name()], Color(0.8, 0.95, 0.7))
	# Paare ohne gemeinsames Haus versuchen erneut zusammenzuziehen; Kinder kommen nachts
	for n in people:
		if n.partner == "" or n.gender != "w":
			continue
		var p = find(n.partner)
		if p == null:
			continue
		if not _move_together(n, p):
			continue
		if hungry or n.age > 45.0 or n.age < 18.0:
			continue
		if day - int(n.last_child_day) < 2:
			continue
		if free_beds_in(n.home) < 1:
			continue
		if randf() < 0.6 or main.autotest:
			_birth(n, p)


func _birth(mother, father) -> void:
	var g: String = "m" if randf() < 0.5 else "w"
	var nm := _new_name(g)
	var lk := HeroLook.random_look(g)
	lk["hair_color"] = (mother.look if randf() < 0.5 else father.look).get("hair_color", 0)
	lk["skin"] = (mother.look if randf() < 0.5 else father.look).get("skin", 1)
	lk["eyes"] = (mother.look if randf() < 0.5 else father.look).get("eyes", 0)
	lk["beard"] = 0
	var kid = add_villager("kind", nm, door_out(mother.home), g, 0.0, lk)
	kid.home = mother.home
	kid.parents = [mother.npc_name, father.npc_name]
	if mother.sleeping:
		kid._sleep()
	mother.last_child_day = day
	father.last_child_day = day
	born += 1
	main.log_msg("%s und %s haben ein Kind bekommen: %s." % [mother.npc_name, father.npc_name, nm], Color(1, 0.85, 0.6))


func _new_name(g: String) -> String:
	var list: Array = Data.NAMES_M if g == "m" else Data.NAMES_W
	for i in 40:
		var nm: String = list[randi() % list.size()]
		if not used_names.has(nm):
			used_names[nm] = true
			return nm
	var nm2: String = "%s %d" % [list[randi() % list.size()], used_names.size()]
	used_names[nm2] = true
	return nm2


# ---------- Wirtschaft und Berufe ----------
func count_buildings(kind: String, planned: bool = false) -> int:
	var c := 0
	for h in houses:
		if h.get("kind", "haus") == kind and (planned or h["built"]):
			c += 1
	return c


func building_idx(kind: String) -> int:
	for i in houses.size():
		if houses[i].get("kind", "haus") == kind and houses[i]["built"]:
			return i
	return -1


func role_count(r: String, exclude = null) -> int:
	var c := 0
	for n in villagers():
		if n.role == r and n != exclude:
			c += 1
	return c


# Wie dringend braucht das Dorf diesen Beruf gerade? (0 = gar nicht)
func job_need(r: String) -> float:
	var v: Dictionary = main.village
	var pop: int = maxi(1, villagers().size())
	var food_days: float = float(v["nahrung"]) / float(pop)
	var lack: Dictionary = project_lack()
	match r:
		"sammlerin":
			return clampf(2.4 - food_days / 4.0, 0.3, 3.0)
		"jaeger":
			# Jäger schützen auch das Dorf
			return clampf(2.0 - food_days / 6.0, 0.6, 2.6) + (0.8 if role_count("jaeger") < 2 else 0.0)
		"bauer":
			var fields_built := 0
			for f in fields:
				if f["built"]:
					fields_built += 1
			return 0.0 if fields_built == 0 else clampf(2.6 - food_days / 4.0, 0.5, 3.0) * minf(1.0, float(fields_built) / 1.5)
		"holzfaeller":
			return clampf(2.0 - float(v["holz"]) / 50.0, 0.3, 2.5) + (1.2 if lack.has("holz") else 0.0)
		"bergmann":
			var n: float = clampf(1.4 - float(v["stein"]) / 40.0, 0.2, 1.6) + (1.5 if lack.has("stein") else 0.0)
			if count_buildings("schmiede") > 0:
				n += clampf(1.2 - float(v["erz"]) / 12.0, 0.0, 1.2)
			return n
		"kraeuterkundige":
			return clampf(1.1 - float(v["kraeuter"]) / 25.0, 0.15, 1.1)
		"baumeister":
			return (2.8 if role_count("baumeister") == 0 else 0.7) if has_project() else 0.1
		"schmied":
			return 0.0 if count_buildings("schmiede") == 0 else (1.6 if int(v["erz"]) >= 2 else 0.4)
		"gerber":
			return 0.0 if count_buildings("gerberei") == 0 else (1.3 if int(v["fell"]) >= 2 else 0.3)
		"wirt":
			return 0.0 if count_buildings("gasthaus") == 0 else (1.2 if food_days > 5.0 else 0.4)
		"haendler":
			return 0.0 if count_buildings("laden") == 0 else 1.0
	return 0.0


# Was fehlt der aktuellen Baustelle?
func project_lack() -> Dictionary:
	var out := {}
	if project.is_empty():
		return out
	var t := project_target()
	var cost: Dictionary = Data.BUILD_COST[project["kind"]]
	for k in cost:
		var left: int = ceili(float(cost[k]) * (1.0 - float(t.get("progress", 0.0))))
		if int(main.village[k]) < left:
			out[k] = left - int(main.village[k])
	return out


# Wie gern würde dieser Bewohner diesen Beruf machen?
func job_score(n, r: String) -> float:
	var need := job_need(r)
	if need <= 0.0:
		return 0.0
	var others := role_count(r, n)
	var sc: float = need / (1.0 + others * 0.75)
	sc *= float(n.talents.get(r, 1.0))
	if n.fav == r:
		sc *= 1.3
	if n.role == r:
		sc *= 1.25   # beim Gewohnten bleiben
	# Erfahrung im Beruf zählt auch
	var pl: Array = n.profs.get(r, [1, 0.0])
	sc *= 1.0 + (int(pl[0]) - 1) * 0.05
	return sc


func choose_job(n) -> String:
	var best := "holzfaeller"
	var bs := -1.0
	for r in Data.JOBS:
		var sc := job_score(n, r)
		if sc > bs:
			bs = sc
			best = r
	return best


# Morgens überlegt sich ein Teil der Bewohner, ob ein anderer Beruf gerade wichtiger ist
func _reconsider_jobs() -> void:
	for n in villagers():
		if n.is_child() or n.downed:
			continue
		if randf() > 0.4 and not main.autotest:
			continue
		var r := choose_job(n)
		if r == n.role:
			continue
		if job_score(n, r) < job_score(n, n.role) * 1.2:
			continue
		var old: String = n.role_name()
		n.set_role(r)
		main.log_msg("%s war %s und wird jetzt %s." % [n.npc_name, old, n.role_name()], Color(0.8, 0.9, 1.0))


func tier_name() -> String:
	return str(Data.TIERS[tier][0])


# Ist die nächste Ausbaustufe erreicht? Gibt fehlende Dinge als Text zurück (leer = erreicht)
func next_tier_missing() -> String:
	if tier >= Data.TIERS.size() - 1:
		return ""
	var t: Array = Data.TIERS[tier + 1]
	var miss: Array = []
	var pop := villagers().size()
	if pop < int(t[1]):
		miss.append("%d Bewohner" % int(t[1]))
	if int(main.village["gold"]) < int(t[2]):
		miss.append("%d Gold" % int(t[2]))
	for b in t[3]:
		if count_buildings(str(b)) == 0:
			miss.append(Data.BUILD_NAMES[str(b)])
	return ", ".join(miss)


func _check_tier() -> void:
	if tier >= Data.TIERS.size() - 1 or next_tier_missing() != "":
		return
	tier += 1
	main.log_msg("Morgenrot ist gewachsen und ist jetzt ein %s!" % tier_name(), Color(1.0, 0.85, 0.4))
	if main.has_method("announce"):
		main.announce("Morgenrot ist jetzt ein %s" % tier_name())


# Neue Siedler ziehen zu, wenn es Betten und genug Essen gibt (größere Orte ziehen mehr an)
func _immigrants() -> void:
	var pop := villagers().size()
	if free_beds() < 2 or float(main.village["nahrung"]) < pop * 2.5:
		return
	if randf() > 0.2 + tier * 0.12 and not main.autotest:
		return
	var g: String = "m" if randf() < 0.5 else "w"
	var nm := _new_name(g)
	var npc = add_villager("holzfaeller", nm, main.world.camp_pos + Vector2(420, randf_range(-40, 40)), g, randf_range(18.0, 40.0), {})
	npc.set_role(choose_job(npc))
	arrived += 1
	main.log_msg("%s zieht nach Morgenrot und wird %s." % [nm, npc.role_name()], Color(0.8, 0.95, 0.7))


# Tägliche Wirtschaft: Werkzeug nutzt sich ab
func _economy_day() -> void:
	var v: Dictionary = main.village
	var pop: int = villagers().size()
	if int(v["werkzeug"]) > 0:
		v["werkzeug"] = maxi(0, int(v["werkzeug"]) - maxi(1, pop / 8))


# Was der Händler gerade verkaufen kann: [Ware, Menge] oder leer
func surplus_good() -> Array:
	var v: Dictionary = main.village
	var pop: int = maxi(1, villagers().size())
	var keep := {"nahrung": pop * 6, "holz": 80, "stein": 60, "erz": 12, "fell": 8, "kraeuter": 25, "leder": 4, "werkzeug": 6}
	var best := ""
	var bv := 0
	for k in keep:
		var extra: int = int(v[k]) - int(keep[k])
		if extra >= 5 and extra * int(Data.GOODS[k][1]) > bv:
			bv = extra * int(Data.GOODS[k][1])
			best = k
	if best == "":
		return []
	return [best, mini(5, int(v[best]) - int(keep[best]))]


# Ein Arbeitsgang in einer Werkstatt. Gibt einen kurzen Text zurück oder "" (fehlt etwas)
func workshop_step(worker, kind: String) -> String:
	var v: Dictionary = main.village
	var w: Dictionary = Data.WORKSHOPS[kind]
	if kind == "laden":
		var sg := surplus_good()
		if sg.is_empty():
			return ""
		var amount: int = sg[1]
		v[sg[0]] -= amount
		var gold: int = int(ceilf(amount * int(Data.GOODS[sg[0]][1]) * (1.0 + worker.prof_lvl * 0.05)))
		v["gold"] += gold
		return "+%d Gold (%s verkauft)" % [gold, Data.GOODS[sg[0]][0]]
	var inp: Dictionary = w["in"]
	for k in inp:
		if int(v[k]) < int(inp[k]):
			return ""
	if kind == "gasthaus" and float(v["nahrung"]) < villagers().size() * 5.0:
		return ""
	for k in inp:
		v[k] -= int(inp[k])
	var out: Dictionary = w["out"]
	var txt := ""
	for k in out:
		var amt: int = int(out[k]) + (1 if randf() < worker.prof_lvl * 0.04 else 0)
		v[k] += amt
		txt = "+%d %s" % [amt, Data.GOODS[k][0]]
	return txt


func door_of(kind: String) -> Vector2:
	var i := building_idx(kind)
	return door_out(i) if i >= 0 else main.world.camp_pos


# ---------- Bauen ----------
func has_project() -> bool:
	return not project.is_empty()


func project_name() -> String:
	return Data.BUILD_NAMES.get(project.get("kind", ""), "")


func project_target() -> Dictionary:
	if project.is_empty():
		return {}
	match project["kind"]:
		"haus", "schmiede", "gerberei", "gasthaus", "laden", "training":
			return houses[project["idx"]]
		"feld":
			return fields[project["idx"]]
		"mauer":
			return wall[project["idx"]]
	return {}


func project_pos() -> Vector2:
	var t := project_target()
	if t.is_empty():
		return main.world.camp_pos
	if t.has("rect"):
		return (t["rect"] as Rect2).get_center()
	return (t["a"] + t["b"]) * 0.5


# Ein Arbeitsschritt an der Baustelle. Antwort: "weiter", "fertig", "fehlt:<Rohstoff>", "kein_projekt"
func build_step(worker) -> String:
	if project.is_empty():
		return "kein_projekt"
	var t := project_target()
	var cost: Dictionary = Data.BUILD_COST[project["kind"]]
	var total := 0
	for k in cost:
		total += int(cost[k])
	var steps := maxi(4, total)
	var per_step := 1.0 / float(steps)
	# Baustoffe werden beim Bauen nach und nach verbraucht
	var pay := {}
	for k in cost:
		var c: int = int(cost[k])
		var paid := floori(float(t["progress"]) * c + 0.0001)
		var want := floori(minf(1.0, float(t["progress"]) + per_step) * c + 0.0001)
		if want > paid:
			if int(main.village[k]) < want - paid:
				return "fehlt:" + str(k)
			pay[k] = want - paid
	for k in pay:
		main.village[k] -= int(pay[k])
	t["progress"] = minf(1.0, float(t["progress"]) + per_step * worker.work_speed())
	if float(t["progress"]) >= 1.0:
		_finish(project["kind"], int(project["idx"]))
		project = {}
		return "fertig"
	return "weiter"


func _finish(kind: String, idx: int) -> void:
	match kind:
		"schmiede", "gerberei", "gasthaus", "laden", "training":
			houses[idx]["built"] = true
			main.world.add_house(houses[idx]["rect"])
			main.log_msg("%s ist fertig! Jetzt kann jemand dort arbeiten." % Data.BUILD_NAMES[kind], Color(0.9, 0.85, 0.5))
		"haus":
			houses[idx]["built"] = true
			main.world.add_house(houses[idx]["rect"])
			main.log_msg("Ein neues Wohnhaus ist fertig! %d Betten im Dorf." % beds_total(), Color(0.9, 0.85, 0.5))
			# Paare, die getrennt wohnen, ziehen jetzt zusammen
			for n in villagers():
				if n.partner != "":
					var p = find(n.partner)
					if p != null:
						_move_together(n, p)
			for n in villagers():
				if n.home < 0:
					assign_home(n)
		"feld":
			fields[idx]["built"] = true
			main.log_msg("Ein neues Feld ist angelegt.", Color(0.9, 0.85, 0.5))
		"mauer":
			wall[idx]["built"] = true
			main.world.add_wall_segment(wall[idx]["a"], wall[idx]["b"])
			var done := 0
			for w in wall:
				if w["built"]:
					done += 1
			if done == wall.size():
				main.log_msg("Die Palisade um das Dorf ist geschlossen!", Color(0.9, 0.85, 0.5))


func _plan() -> void:
	if not project.is_empty():
		return
	var pop := villagers().size()
	var fb := free_beds()
	if fb < 2:
		var r := find_plot(Vector2(150, 110))
		if r.size.x > 0:
			houses.append({"rect": r, "built": false, "progress": 0.0, "kind": "haus"})
			project = {"kind": "haus", "idx": houses.size() - 1}
			main.log_msg("Das Dorf plant ein neues Wohnhaus.", Color(0.8, 0.85, 0.95))
			return
	var want_fields := maxi(1, ceili(pop / 5.0))
	if fields.size() < want_fields:
		var r2 := find_plot(Vector2(170, 110))
		if r2.size.x > 0:
			fields.append({"rect": r2, "built": false, "progress": 0.0, "growth": 0.0})
			project = {"kind": "feld", "idx": fields.size() - 1}
			main.log_msg("Das Dorf legt ein neues Feld an.", Color(0.8, 0.85, 0.95))
			return
	# Werkstätten, sobald das Dorf groß genug ist
	for wk in [["schmiede", 6], ["gerberei", 8], ["laden", 9], ["gasthaus", 11], ["training", 13]]:
		if pop >= int(wk[1]) and count_buildings(str(wk[0]), true) == 0:
			var rw := find_plot(Vector2(200, 120))
			if rw.size.x > 0:
				houses.append({"rect": rw, "built": false, "progress": 0.0, "kind": str(wk[0])})
				project = {"kind": str(wk[0]), "idx": houses.size() - 1}
				main.log_msg("Das Dorf plant: %s." % Data.BUILD_NAMES[str(wk[0])], Color(0.8, 0.85, 0.95))
				return
	if pop >= 8:
		# nächstes offenes Palisaden-Stück (nah am Weg zuerst, dort kommen die Monster)
		var best := -1
		var bd := INF
		for i in wall.size():
			if wall[i]["built"]:
				continue
			var mid: Vector2 = (wall[i]["a"] + wall[i]["b"]) * 0.5
			var d: float = absf(mid.y - main.world.road_y(mid.x)) - mid.x * 0.2
			if d < bd:
				bd = d
				best = i
		if best >= 0:
			project = {"kind": "mauer", "idx": best}
			return
	var want_free: int = 4 + tier * 2
	if fb < want_free and int(main.village["holz"]) >= 30:
		var r3 := find_plot(Vector2(150, 110))
		if r3.size.x > 0:
			houses.append({"rect": r3, "built": false, "progress": 0.0, "kind": "haus"})
			project = {"kind": "haus", "idx": houses.size() - 1}


# Freien Bauplatz suchen (nah am Lagerfeuer zuerst). Größere Orte bauen auch vor der Palisade.
func find_plot(size: Vector2) -> Rect2:
	# erst im normalen Bauland, wenn alles voll ist, etwas weiter draußen
	for extra in [0.0, 0.3, 0.6]:
		var r := _find_plot(size, float(Data.TIERS[tier][4]) + extra)
		if r.size.x > 0:
			return r
	return Rect2()


func _find_plot(size: Vector2, f: float) -> Rect2:
	var w = main.world
	var rx: float = (WALL_RX - 90.0) * f
	var ry: float = (WALL_RY - 90.0) * f
	var best := Rect2()
	var bd := INF
	var y := WALL_CENTER.y - ry
	while y < WALL_CENTER.y + ry - size.y:
		var x := WALL_CENTER.x - rx
		while x < WALL_CENTER.x + rx - size.x:
			var r := Rect2(x, y, size.x, size.y)
			x += 30.0
			var c := r.get_center()
			var e := Vector2((c.x - WALL_CENTER.x) / rx, (c.y - WALL_CENTER.y) / ry)
			if e.length() > 1.0:
				continue
			var d := c.distance_to(w.camp_pos)
			if d >= bd or d < 200.0:
				continue
			if absf(c.y - w.road_y(c.x)) < size.y * 0.5 + 60.0:
				continue
			# nicht auf der Palisade
			var ew := Vector2((c.x - WALL_CENTER.x) / WALL_RX, (c.y - WALL_CENTER.y) / WALL_RY).length()
			if ew > 0.8 and ew < 1.25:
				continue
			if not _plot_land(r) or not _plot_free(r.grow_individual(24.0, 70.0, 24.0, 16.0)):
				continue
			best = r
			bd = d
		y += 30.0
	return best


func _plot_land(r: Rect2) -> bool:
	var w = main.world
	for p in [r.position, r.end, Vector2(r.position.x, r.end.y), Vector2(r.end.x, r.position.y), r.get_center()]:
		if not w.bounds.has_point(p) or not w.walkable(p):
			return false
	return true


func _plot_free(r: Rect2) -> bool:
	var w = main.world
	for h in houses:
		if (h["rect"] as Rect2).grow(10.0).intersects(r):
			return false
	for f in fields:
		if (f["rect"] as Rect2).intersects(r):
			return false
	for o in w.obstacles:
		if r.grow(o[1]).has_point(o[0]):
			return false
	for b in w.bushes:
		if r.grow(16.0).has_point(b):
			return false
	for st in w.stations.values():
		if r.grow(20.0).has_point(st):
			return false
	if r.grow(50.0).has_point(w.storage_pos):
		return false
	for ws in w.waystones:
		if r.grow(40.0).has_point(ws.position):
			return false
	return true


# ---------- Felder ----------
func field_to_work() -> int:
	var best := -1
	var bg := -1.0
	for i in fields.size():
		if not fields[i]["built"]:
			continue
		var g: float = fields[i]["growth"]
		if g > bg:
			bg = g
			best = i
	return best


# Bauer arbeitet am Feld: reif = ernten (gibt Nahrung zurück), sonst pflegen (wächst schneller)
func work_field(idx: int, worker) -> int:
	if idx < 0 or idx >= fields.size():
		return 0
	var f: Dictionary = fields[idx]
	if float(f["growth"]) >= 1.0:
		f["growth"] = 0.0
		return 9 + int(worker.prof_lvl / 2)
	f["growth"] = minf(1.0, float(f["growth"]) + 0.12 * worker.work_speed())
	return 0


# ---------- Speichern ----------
func to_dict() -> Dictionary:
	var vs := []
	for n in villagers():
		vs.append({"name": n.npc_name, "role": n.role, "gender": n.gender, "age": n.age, "look": n.look,
			"home": n.home, "partner": n.partner, "affection": n.affection, "parents": n.parents,
			"last_child_day": n.last_child_day, "level": n.level, "xp": n.xp, "prof_lvl": n.prof_lvl,
			"prof_xp": n.prof_xp, "max_hp": n.max_hp, "kills": n.kills, "profs": n.profs, "talents": n.talents, "fav": n.fav,
			"pos": [n.position.x, n.position.y]})
	var hs := []
	for h in houses:
		var r: Rect2 = h["rect"]
		hs.append([r.position.x, r.position.y, r.size.x, r.size.y, h["built"], h["progress"], h.get("kind", "haus")])
	var fs := []
	for f in fields:
		var r: Rect2 = f["rect"]
		fs.append([r.position.x, r.position.y, r.size.x, r.size.y, f["built"], f["progress"], f["growth"]])
	var ws := []
	for w in wall:
		ws.append([w["built"], w["progress"]])
	return {"villagers": vs, "houses": hs, "fields": fs, "wall": ws, "project": project, "day": day, "born": born,
		"tier": tier, "arrived": arrived}


func from_dict(d: Dictionary) -> void:
	# Häuser (die ersten vier stehen schon in der Welt)
	var hs: Array = d.get("houses", [])
	for i in hs.size():
		var a: Array = hs[i]
		var r := Rect2(float(a[0]), float(a[1]), float(a[2]), float(a[3]))
		if i < houses.size():
			continue
		houses.append({"rect": r, "built": bool(a[4]), "progress": float(a[5]), "kind": str(a[6]) if a.size() > 6 else "haus"})
		if bool(a[4]):
			main.world.add_house(r)
	fields.clear()
	for a in d.get("fields", []):
		fields.append({"rect": Rect2(float(a[0]), float(a[1]), float(a[2]), float(a[3])), "built": bool(a[4]),
			"progress": float(a[5]), "growth": float(a[6])})
	var ws: Array = d.get("wall", [])
	for i in mini(ws.size(), wall.size()):
		wall[i]["built"] = bool(ws[i][0])
		wall[i]["progress"] = float(ws[i][1])
		if wall[i]["built"]:
			main.world.add_wall_segment(wall[i]["a"], wall[i]["b"])
	var pj: Dictionary = d.get("project", {})
	project = {}
	if pj.has("kind") and pj.has("idx"):
		project = {"kind": str(pj["kind"]), "idx": int(pj["idx"])}
		if project_target().is_empty() or project_target().get("built", false):
			project = {}
	day = int(d.get("day", 0))
	born = int(d.get("born", 0))
	tier = int(d.get("tier", 0))
	arrived = int(d.get("arrived", 0))
	var vs: Array = d.get("villagers", [])
	if vs.is_empty():
		return
	# Bewohner neu erschaffen
	for n in villagers():
		n.remove_from_group("npcs")
		n.queue_free()
	used_names.clear()
	for v in vs:
		var pos := Vector2(float(v["pos"][0]), float(v["pos"][1]))
		var role: String = str(v.get("role", "holzfaeller"))
		if not Data.ROLES.has(role):
			role = "holzfaeller"
		var npc := NPC.new()
		npc.level = int(v.get("level", 1))
		npc.setup(main, role, str(v["name"]), pos, str(v.get("gender", "m")), float(v.get("age", 25.0)), v.get("look", {}))
		npc.xp = float(v.get("xp", 0.0))
		npc.prof_lvl = int(v.get("prof_lvl", 1))
		npc.prof_xp = float(v.get("prof_xp", 0.0))
		npc.max_hp = float(v.get("max_hp", npc.max_hp))
		npc.hp = npc.max_hp
		npc.kills = int(v.get("kills", 0))
		if v.has("talents"):
			npc.talents = v["talents"]
			npc.fav = str(v.get("fav", npc.fav))
			npc.profs = v.get("profs", {})
		npc.home = int(v.get("home", -1))
		npc.partner = str(v.get("partner", ""))
		npc.affection = v.get("affection", {})
		npc.parents = v.get("parents", [])
		npc.last_child_day = int(v.get("last_child_day", -99))
		main.entities.add_child(npc)
		used_names[npc.npc_name] = true
	for n in villagers():
		if n.home >= houses.size() or (n.home >= 0 and not houses[n.home]["built"]):
			n.home = -1
		if n.home < 0:
			assign_home(n)
