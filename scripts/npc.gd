# Dorfbewohner mit eigenem Tagesablauf, Familie und eigenen Stufen.
# Tag: arbeiten (Holz, Beeren, Feld, Bauen, Jagen) · Abend: Feierabend am Lagerfeuer
# (dort entstehen Freundschaften und Liebe) · Nacht: zu Hause im Bett schlafen.
# Kinder spielen im Dorf und suchen sich mit 14 Jahren einen Beruf.
extends CharacterBody2D

const RADIUS := 12.0
const Data = preload("res://scripts/data.gd")
const HeroLook = preload("res://scripts/hero_look.gd")

var main
var role := ""
var npc_name := ""
var level := 1
var xp := 0.0
var prof_lvl := 1
var prof_xp := 0.0
var max_hp := 70.0
var hp := 70.0
var state := "rest"
var state_t := 0.0
var wait := 1.0
var goal := Vector2.ZERO
var work_target := Vector2.ZERO
var action := ""
var carrying := 0
var foe = null
var atk_cd := 0.0
var downed := false
var downed_t := 0.0
var swing := 0.0
var scan_t := 0.0
var patrol := []
var patrol_i := 0
var face := Vector2.RIGHT
var last_flee_log := -99.0
var kills := 0
var flash := 0.0
var lod_t := 0.0  # Sammelt Zeit, wenn der Bewohner weit weg ist (vereinfachte Simulation)
# Leben im Dorf
var resident := true     # false = nur für Tests, gehört keinem Haus
var gender := "m"
var age := 25.0          # in Jahren
var race := "mensch"
var look := {}
var home := -1           # Index des Hauses (Siedlung)
var partner := ""        # Name des Partners
var affection := {}      # Name -> Zuneigung 0..100
var parents := []        # Namen der Eltern
var last_child_day := -99
var sleeping := false
var carry_res := ""      # was gerade getragen wird: holz / nahrung
var job := ""            # aktuelle Arbeit: holz, beeren, feld, bauen
var job_idx := -1
var profs := {}          # Beruf -> [Stufe, Erfahrung] (Erfahrung bleibt beim Berufswechsel erhalten)
var talents := {}        # Beruf -> Talent 0.7 … 1.4 (wie gut und gern jemand das macht)
var fav := ""            # Lieblingsberuf
var carry_extra := {}    # was zusätzlich getragen wird (z. B. Felle vom Jäger)
var patrol_rounds := 0


func setup(m, r: String, n: String, pos: Vector2, g: String = "", years: float = 25.0, lk: Dictionary = {}) -> void:
	main = m
	role = r
	npc_name = n
	position = pos
	gender = g if g != "" else ("w" if r == "sammlerin" else "m")
	age = years
	look = lk if not lk.is_empty() else HeroLook.random_look(gender)
	look["gender"] = gender
	look = HeroLook.sanitize(look)
	for j in Data.JOBS:
		talents[j] = snappedf(randf_range(0.7, 1.4), 0.01)
	fav = Data.JOBS[randi() % Data.JOBS.size()]
	if r != "kind":
		talents[r] = maxf(float(talents[r]), 1.1)
	set_role(r)


func set_role(r: String) -> void:
	# Berufserfahrung merken und die des neuen Berufs holen
	if role != "" and role != "kind":
		profs[role] = [prof_lvl, prof_xp]
	var pl: Array = profs.get(r, [1, 0.0])
	prof_lvl = int(pl[0])
	prof_xp = float(pl[1])
	role = r
	max_hp = Data.ROLES[role]["hp"] + float(Data.ROLES[role]["hp_per_level"]) * (level - 1)
	hp = max_hp
	look["cape"] = int(Data.ROLES[role]["cape"])
	if role == "jaeger":
		patrol = [Vector2(960, 1300), Vector2(1180, 1600), Vector2(960, 1950), Vector2(820, 1600)]
		_go("patrol")
	else:
		_go("rest")


func is_child() -> bool:
	return role == "kind"


func look_key() -> String:
	return HeroLook.key(race, look) + ("k" if is_child() else "")


func _ready() -> void:
	add_to_group("targets")
	add_to_group("npcs")
	collision_layer = 8
	collision_mask = 1
	var cs := CollisionShape2D.new()
	var c := CircleShape2D.new()
	c.radius = RADIUS
	cs.shape = c
	add_child(cs)


func role_name() -> String:
	if gender == "w":
		return Data.ROLES[role].get("name_w", Data.ROLES[role]["name"])
	return Data.ROLES[role]["name"]

func prof_name() -> String:
	return Data.ROLES[role]["prof"]

func is_dead() -> bool:
	return downed

func hit_radius() -> float:
	return RADIUS

func work_speed() -> float:
	# Werkzeug aus der Schmiede macht alle schneller
	var tools: float = 1.25 if main != null and int(main.village.get("werkzeug", 0)) > 0 else 1.0
	return (1.0 + (prof_lvl - 1) * 0.12) * tools * float(talents.get(role, 1.0))

func move_speed() -> float:
	return float(Data.ROLES[role]["speed"]) + level * 2.0

func _go(s: String) -> void:
	state = s
	state_t = 0.0


func _physics_process(delta: float) -> void:
	# Weit vom Helden entfernt: nur 4-mal pro Sekunde rechnen, ohne Kollisionen.
	# So können später Hunderte Bewohner in der Welt leben.
	var far: bool = position.distance_squared_to(main.player.position) > 1400.0 * 1400.0
	if far:
		lod_t += delta
		if lod_t < 0.25:
			return
		delta = lod_t
		lod_t = 0.0
	flash = maxf(0.0, flash - delta)
	if downed:
		downed_t -= delta
		if downed_t <= 0.0:
			_revive()
		return
	state_t += delta
	atk_cd -= delta
	swing = maxf(0.0, swing - delta)
	var v := Vector2.ZERO
	var sched := _schedule(delta)
	if sched.size() > 0:
		v = sched[0]
	elif role == "jaeger":
		v = _hunter(delta)
	elif role == "kind":
		v = _child(delta)
	else:
		v = _worker(delta)
	if v.length() > 1.0:
		face = v.normalized()
	velocity = v
	if sleeping:
		return
	if far:
		position += v * delta
	else:
		move_and_slide()
	if state != "fight" and state != "flee":
		hp = minf(max_hp, hp + max_hp * 0.015 * delta)
	if not far and main.hd == false:
		queue_redraw()


func _move_to(p: Vector2, mult: float = 1.0) -> Vector2:
	var to := p - position
	if to.length() < 8.0:
		return Vector2.ZERO
	return to.normalized() * move_speed() * mult


func _arrived(p: Vector2) -> bool:
	return position.distance_to(p) < 12.0


# ---------- Tagesablauf: Schlafen und Feierabend ----------
# Gibt [Geschwindigkeit] zurück, wenn der Tagesablauf gerade bestimmt, sonst [].
func _schedule(_delta: float) -> Array:
	var st = main.settlement
	if st == null or not resident:
		return []
	if state in ["fight", "flee", "retreat"]:
		return []
	var ph: String = st.phase()
	if ph == "nacht" and home >= 0:
		if sleeping:
			action = "schläft"
			return [Vector2.ZERO]
		if state != "to_home":
			_drop_carry()
			_go("to_home")
		action = "geht nach Hause"
		var door: Vector2 = st.door_out(home)
		# Ist der Weg zu lang oder hängt er an einer Hauswand, geht der Bewohner direkt ins Haus
		if _arrived(door) or state_t > 12.0:
			_sleep()
			return [Vector2.ZERO]
		return [_move_to(door)]
	if sleeping:
		_wake()
	if ph == "abend" and not is_child() and home >= 0:
		if state != "to_fire" and state != "fire":
			_drop_carry()
			_go("to_fire")
			goal = main.world.camp_pos + Vector2.RIGHT.rotated(randf() * TAU) * randf_range(60.0, 110.0)
		if state == "to_fire":
			action = "geht zum Lagerfeuer"
			if _arrived(goal) or state_t > 30.0:
				_go("fire")
			else:
				return [_move_to(goal)]
		action = st.fire_talk(self)
		face = (main.world.camp_pos - position).normalized()
		return [Vector2.ZERO]
	if state in ["to_home", "to_fire", "fire", "sleep"]:
		_go("patrol" if role == "jaeger" else "rest")
		wait = randf_range(0.2, 1.5)
	return []


func _drop_carry() -> void:
	if carrying > 0 and carry_res != "":
		main.village[carry_res] += carrying
	for k in carry_extra:
		main.village[k] += int(carry_extra[k])
	carry_extra = {}
	carrying = 0


func _sleep() -> void:
	sleeping = true
	_go("sleep")
	collision_layer = 0
	collision_mask = 0
	position = main.settlement.bed_pos(self)
	velocity = Vector2.ZERO


func _wake() -> void:
	sleeping = false
	collision_layer = 8
	collision_mask = 1
	if home >= 0:
		position = main.settlement.door_out(home) + Vector2(randf_range(-12, 12), 6)
	_go("patrol" if role == "jaeger" else "rest")
	wait = randf_range(0.2, 2.0)


# ---------- Kinder ----------
func _child(_delta: float) -> Vector2:
	if state != "play":
		if state_t < wait:
			action = "schaut sich um"
			return Vector2.ZERO
		var base: Vector2 = main.world.camp_pos
		if home >= 0 and randf() < 0.5:
			base = main.settlement.door_out(home)
		goal = base + Vector2.RIGHT.rotated(randf() * TAU) * randf_range(30.0, 160.0)
		_go("play")
	action = "spielt"
	if _arrived(goal) or state_t > 12.0:
		wait = randf_range(0.5, 3.0)
		_go("rest")
		return Vector2.ZERO
	return _move_to(goal, 1.0 + 0.3 * sin(state_t * 3.0))


# ---------- Arbeiter ----------
# Welche Arbeit gerade sinnvoll ist (Baumeister baut, Bauer bestellt Felder ...)
func _pick_job() -> void:
	var st = main.settlement
	job_idx = -1
	match role:
		"holzfaeller":
			job = "holz"
		"sammlerin":
			job = "beeren"
		"bauer":
			job_idx = st.field_to_work() if st != null else -1
			job = "feld" if job_idx >= 0 else "beeren"
		"baumeister":
			job = "bauen" if st != null and st.has_project() else "holz"
		"bergmann":
			job = "stein"
		"kraeuterkundige":
			job = "kraeuter"
		"schmied", "gerber", "wirt", "haendler":
			job = "werk"
		_:
			job = "holz"


func _worker(delta: float) -> Vector2:
	scan_t -= delta
	if scan_t <= 0.0:
		scan_t = 0.4
		var e = main.nearest_enemy(position, 230.0)
		if e != null and state != "flee":
			_go("flee")
			action = "flieht ins Dorf!"
			main.call_hunter(e)
			if main.time_alive - last_flee_log > 15.0:
				last_flee_log = main.time_alive
				main.log_msg("%s flieht vor einem %s!" % [npc_name, e.display_name], Color(0.85, 0.85, 1.0))
		elif state == "flee" and e == null and position.distance_to(main.world.camp_pos) < 140.0:
			wait = 2.0
			_go("rest")
	var st = main.settlement
	match state:
		"rest":
			action = "macht Pause"
			if state_t > wait:
				_pick_job()
				match job:
					"holz":
						work_target = main.world.chop_trees[randi() % main.world.chop_trees.size()]
						goal = work_target + (main.world.storage_pos - work_target).normalized() * 30.0
						action = "geht zum Baum"
					"beeren":
						work_target = main.world.bushes[randi() % main.world.bushes.size()]
						goal = work_target + (main.world.storage_pos - work_target).normalized() * 24.0
						action = "geht zu den Beeren"
					"feld":
						var fr: Rect2 = st.fields[job_idx]["rect"]
						work_target = fr.position + Vector2(randf_range(10, fr.size.x - 10), randf_range(10, fr.size.y - 10))
						goal = work_target
						action = "geht aufs Feld"
					"bauen":
						work_target = st.project_pos()
						goal = work_target + Vector2.RIGHT.rotated(randf() * TAU) * 40.0
						action = "geht zur Baustelle"
					"stein":
						work_target = main.world.mine_spots[randi() % main.world.mine_spots.size()]
						goal = work_target + (main.world.storage_pos - work_target).normalized() * 30.0
						action = "geht zum Steinbruch"
					"kraeuter":
						work_target = main.world.herb_spots[randi() % main.world.herb_spots.size()]
						goal = work_target + Vector2(0, 18)
						action = "sucht Kräuter"
					"werk":
						var wk: String = str(Data.ROLES[role]["workshop"])
						work_target = st.door_of(wk) + Vector2(0, -30)
						goal = st.door_of(wk) + Vector2(randf_range(-16, 16), 0)
						action = "geht zur Arbeit (%s)" % Data.BUILD_NAMES[wk]
				_go("to_work")
		"to_work":
			if _arrived(goal) or state_t > 25.0:
				_go("work")
			else:
				return _move_to(goal)
		"work":
			face = (work_target - position).normalized() if work_target.distance_to(position) > 2.0 else face
			if swing <= 0.0:
				swing = 0.5
			match job:
				"holz":
					action = "fällt Holz …"
				"beeren":
					action = "sammelt Beeren …"
				"feld":
					action = "erntet …" if st.fields[job_idx]["growth"] >= 1.0 else "bestellt das Feld …"
				"bauen":
					action = "baut %s …" % st.project_name()
				"stein":
					action = "bricht Stein …"
				"kraeuter":
					action = "sammelt Kräuter …"
				"werk":
					action = str(Data.WORKSHOPS[str(Data.ROLES[role]["workshop"])]["text"])
			if job == "werk":
				if state_t >= 4.0 / work_speed():
					var wk2: String = str(Data.ROLES[role]["workshop"])
					var res2: String = st.workshop_step(self, wk2)
					if res2 == "":
						action = "wartet auf Rohstoffe"
						wait = 4.0
						_go("rest")
					else:
						main.float_text(position + Vector2(0, -30), res2, Color(1.0, 0.88, 0.5), 12)
						_gain_prof(0.8)
						gain_xp(4.0)
						state_t = 0.0
				return Vector2.ZERO
			if job == "bauen":
				# Bauen: Schritt für Schritt, solange Holz da ist
				if state_t >= 1.2 / work_speed():
					state_t = 0.0
					var res: String = st.build_step(self)
					if res == "fertig" or res == "kein_projekt":
						_gain_prof(1.0)
						gain_xp(10.0)
						wait = 1.0
						_go("rest")
					elif res.begins_with("fehlt:"):
						action = "wartet auf %s" % Data.GOODS[res.substr(6)][0]
						wait = 3.0
						_go("rest")
					else:
						_gain_prof(0.3)
				return Vector2.ZERO
			if state_t >= 3.2 / work_speed():
				carrying = 0
				carry_res = "nahrung"
				var goods := "Beeren"
				match job:
					"holz":
						carrying = 1 + int(prof_lvl / 3)
						carry_res = "holz"
						goods = "Holz"
					"beeren":
						carrying = 2 + int(prof_lvl / 3)
					"feld":
						carrying = st.work_field(job_idx, self)
						goods = "Getreide"
					"stein":
						carrying = 1 + int(prof_lvl / 3)
						carry_res = "stein"
						goods = "Stein"
						# manchmal steckt Erz im Gestein
						if randf() < 0.35 + prof_lvl * 0.03:
							carry_extra = {"erz": 1}
							goods = "Stein und Erz"
					"kraeuter":
						carrying = 1 + int(prof_lvl / 4)
						carry_res = "kraeuter"
						goods = "Kräuter"
				if carrying <= 0:
					_gain_prof(0.5)
					gain_xp(3.0)
					wait = randf_range(0.5, 1.5)
					_go("rest")
				else:
					goal = main.world.storage_pos + Vector2(randf_range(-30, 30), 40)
					action = "bringt %s ins Lager" % goods
					_go("to_store")
		"to_store":
			if _arrived(goal) or state_t > 25.0:
				_go("store")
			else:
				return _move_to(goal)
		"store":
			action = "lagert ein"
			if state_t >= 0.8:
				_store()
				wait = randf_range(1.0, 3.0)
				_go("rest")
		"flee":
			return _move_to(main.world.camp_pos + Vector2(randf_range(-20, 20), 0), 1.25)
		_:
			_go("rest")
	return Vector2.ZERO


func _store() -> void:
	if carrying <= 0:
		return
	main.village[carry_res] += carrying
	var txt := "+%d %s" % [carrying, Data.GOODS[carry_res][0]]
	for k in carry_extra:
		main.village[k] += int(carry_extra[k])
		txt += ", +%d %s" % [int(carry_extra[k]), Data.GOODS[k][0]]
	carry_extra = {}
	main.float_text(position + Vector2(0, -30), txt, Color(0.8, 0.95, 0.6), 12)
	carrying = 0
	_gain_prof(1.0)
	gain_xp(6.0)


# ---------- Jäger ----------
func _hunter(delta: float) -> Vector2:
	if foe != null and (not is_instance_valid(foe) or foe.hp <= 0.0):
		foe = null
		if state == "fight":
			_go("patrol")
	if hp < max_hp * 0.35 and state != "retreat":
		foe = null
		action = "zieht sich zurück"
		_go("retreat")
	scan_t -= delta
	if scan_t <= 0.0 and foe == null and state != "retreat":
		scan_t = 0.4
		var e = main.nearest_enemy(position, 380.0)
		if e != null and e.position.x < 1800.0:
			engage(e)
	match state:
		"retreat":
			if position.distance_to(main.world.camp_pos) > 60.0:
				return _move_to(main.world.camp_pos, 1.2)
			action = "verbindet Wunden"
			hp = minf(max_hp, hp + max_hp * 0.08 * delta)
			if hp >= max_hp * 0.9:
				_go("patrol")
		"fight":
			if foe == null:
				_go("patrol")
				return Vector2.ZERO
			action = "kämpft gegen %s" % foe.display_name
			var to: Vector2 = foe.position - position
			if foe.position.x > 2000.0 or position.distance_to(main.world.camp_pos) > 1500.0:
				foe = null
				_go("patrol")
				return Vector2.ZERO
			face = to.normalized()
			if to.length() > 36.0 + foe.radius:
				return to.normalized() * move_speed()
			if atk_cd <= 0.0:
				atk_cd = 1.1
				swing = 0.3
				_gain_prof(0.5)
				foe.take_damage((9.0 + level * 3.5) * randf_range(0.85, 1.15), self, false)
		"watch":
			action = "hält Ausschau"
			if state_t > 1.6:
				patrol_i = (patrol_i + 1) % patrol.size()
				if patrol_i == 0:
					patrol_rounds += 1
				_go("patrol")
				# nach jeder Runde auf die Jagd: Wild im Waldrand, Fleisch fürs Dorf
				if patrol_rounds >= 1:
					patrol_rounds = 0
					goal = main.world.land_point(main.world.camp_pos, 1000.0, 1500.0, 20)
					if goal != Vector2.INF:
						_go("to_hunt")
		"to_hunt":
			action = "geht auf die Jagd"
			if _arrived(goal) or state_t > 30.0:
				_go("hunt")
			else:
				return _move_to(goal, 0.85)
		"hunt":
			action = "pirscht sich an Wild heran …"
			if state_t > 2.5 and swing <= 0.0:
				swing = 0.3
			if state_t > 5.0:
				carrying = 3 + int(prof_lvl / 3)
				carry_res = "nahrung"
				carry_extra = {"fell": 1 + int(prof_lvl / 5)}
				_gain_prof(1.0)
				goal = main.world.storage_pos + Vector2(randf_range(-30, 30), 40)
				_go("hunt_home")
		"hunt_home":
			action = "bringt Fleisch und Felle ins Dorf"
			if _arrived(goal) or state_t > 40.0:
				_store()
				_go("patrol")
			else:
				return _move_to(goal)
		_:
			action = "patrouilliert"
			if _arrived(patrol[patrol_i]):
				_go("watch")
			else:
				return _move_to(patrol[patrol_i], 0.7)
	return Vector2.ZERO


func engage(e) -> void:
	if role != "jaeger" or downed or state == "retreat" or foe != null:
		return
	if e == null or e.position.x > 1800.0 or sleeping:
		return
	foe = e
	_go("fight")


# ---------- Schaden, Stufen ----------
func take_hit(_attacker, dmg: float, _unblockable: bool) -> String:
	if downed or sleeping:
		return "none"
	hp -= dmg
	flash = 0.15
	main.damage_text(position + Vector2(0, -RADIUS), dmg, false, true)
	if role == "jaeger" and foe == null and _attacker is CharacterBody2D:
		engage(_attacker)
	if hp <= 0.0:
		downed = true
		downed_t = 25.0
		visible = false
		collision_layer = 0
		foe = null
		position = main.world.camp_pos + Vector2(randf_range(-40, 40), 50)
		main.log_msg("%s wurde schwer verletzt und ins Dorf gebracht." % npc_name, Color(1, 0.6, 0.5))
	return "hit"


func _revive() -> void:
	downed = false
	visible = true
	collision_layer = 8
	hp = max_hp
	_go("patrol" if role == "jaeger" else "rest")
	main.log_msg("%s ist wieder auf den Beinen." % npc_name, Color(0.8, 0.95, 0.7))


func gain_xp(a: float) -> void:
	xp += a
	var need := 40.0 * pow(level, 1.5)
	while xp >= need:
		xp -= need
		level += 1
		max_hp += float(Data.ROLES[role]["hp_per_level"])
		hp = max_hp
		need = 40.0 * pow(level, 1.5)
		main.log_msg("%s (%s) erreicht Stufe %d." % [npc_name, role_name(), level], Color(0.7, 0.9, 1.0))
		main.float_text(position + Vector2(0, -40), "Stufe %d!" % level, Color(0.7, 0.9, 1.0), 13)


func _gain_prof(a: float) -> void:
	prof_xp += a
	var need := 3.0 + prof_lvl * 1.5
	if prof_xp >= need:
		prof_xp -= need
		prof_lvl += 1
		main.log_msg("%s: %s steigt auf %d." % [npc_name, prof_name(), prof_lvl], Color(0.7, 0.9, 1.0))


# ---------- Zeichnen ----------
func _draw() -> void:
	var col := Color(0.5, 0.35, 0.2)
	if role == "sammlerin":
		col = Color(0.5, 0.3, 0.5)
	elif role == "jaeger":
		col = Color(0.25, 0.42, 0.25)
	if flash > 0.0:
		col = col.lerp(Color(1, 0.3, 0.3), 0.6)
	draw_set_transform(Vector2(0, 9), 0, Vector2(1, 0.45))
	draw_circle(Vector2.ZERO, RADIUS, Color(0, 0, 0, 0.35))
	draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)
	draw_circle(Vector2.ZERO, RADIUS, col)
	draw_circle(face * 4.0, 5.0, Color(0.85, 0.72, 0.6))
	var sw := 0.0
	if swing > 0.0:
		sw = sin(swing * 12.0) * 0.9
	var ta := face.angle() + 0.7 + sw
	var hand := Vector2.RIGHT.rotated(ta) * RADIUS
	match role:
		"holzfaeller":
			draw_line(hand, hand + Vector2.RIGHT.rotated(ta) * 18.0, Color(0.45, 0.32, 0.2), 3)
			draw_circle(hand + Vector2.RIGHT.rotated(ta) * 18.0, 4.0, Color(0.7, 0.7, 0.72))
		"sammlerin":
			draw_circle(-face * 10.0, 6.0, Color(0.6, 0.45, 0.25))
		"jaeger":
			draw_line(hand - Vector2.RIGHT.rotated(ta) * 8.0, hand + Vector2.RIGHT.rotated(ta) * 26.0, Color(0.5, 0.38, 0.22), 2.5)
			draw_circle(hand + Vector2.RIGHT.rotated(ta) * 26.0, 2.5, Color(0.8, 0.8, 0.85))
	if carrying > 0:
		var cc := Color(0.55, 0.38, 0.2) if carry_res == "holz" else Color(0.75, 0.15, 0.25)
		draw_rect(Rect2(-8, -RADIUS - 8, 16, 6), cc)
	var f := ThemeDB.fallback_font
	if sleeping:
		return
	var title := "%s · %s · Lv %d" % [npc_name, role_name(), level]
	draw_string_outline(f, Vector2(-120, -RADIUS - 14), title, HORIZONTAL_ALIGNMENT_CENTER, 240, 10, 3, Color(0, 0, 0, 0.7))
	draw_string(f, Vector2(-120, -RADIUS - 14), title, HORIZONTAL_ALIGNMENT_CENTER, 240, 10, Color(0.8, 0.9, 1.0))
	draw_string_outline(f, Vector2(-120, RADIUS + 16), action, HORIZONTAL_ALIGNMENT_CENTER, 240, 9, 3, Color(0, 0, 0, 0.6))
	draw_string(f, Vector2(-120, RADIUS + 16), action, HORIZONTAL_ALIGNMENT_CENTER, 240, 9, Color(0.8, 0.8, 0.75))
	if hp < max_hp:
		draw_rect(Rect2(-16, -RADIUS - 10, 32, 3), Color(0, 0, 0, 0.7))
		draw_rect(Rect2(-16, -RADIUS - 10, 32 * hp / max_hp, 3), Color(0.3, 0.8, 0.35))
