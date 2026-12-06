# Dorfbewohner mit eigenem Tagesablauf und eigenen Stufen.
# Holzfäller/Sammlerin: gehen zu A, arbeiten, gehen zu B, lagern ein, Pause – und werden dabei besser.
# Jäger: patrouilliert, hält Ausschau, bekämpft Monster nahe dem Dorf, levelt durch Kämpfe.
extends CharacterBody2D

const RADIUS := 12.0
const Data = preload("res://scripts/data.gd")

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


func setup(m, r: String, n: String, pos: Vector2) -> void:
	main = m
	role = r
	npc_name = n
	position = pos
	max_hp = Data.ROLES[role]["hp"]
	hp = max_hp
	if role == "jaeger":
		patrol = [Vector2(960, 1300), Vector2(1180, 1600), Vector2(960, 1950), Vector2(820, 1600)]
		state = "patrol"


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
	return Data.ROLES[role]["name"]

func prof_name() -> String:
	return Data.ROLES[role]["prof"]

func is_dead() -> bool:
	return downed

func hit_radius() -> float:
	return RADIUS

func work_speed() -> float:
	return 1.0 + (prof_lvl - 1) * 0.12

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
	var v := _hunter(delta) if role == "jaeger" else _worker(delta)
	if v.length() > 1.0:
		face = v.normalized()
	velocity = v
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


# ---------- Arbeiter ----------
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
	match state:
		"rest":
			action = "macht Pause"
			if state_t > wait:
				var list: Array = main.world.chop_trees if role == "holzfaeller" else main.world.bushes
				work_target = list[randi() % list.size()]
				var off: Vector2 = (main.world.storage_pos - work_target).normalized()
				goal = work_target + off * (30.0 if role == "holzfaeller" else 24.0)
				action = "geht zum Baum" if role == "holzfaeller" else "geht zu den Beeren"
				_go("to_work")
		"to_work":
			if _arrived(goal) or state_t > 25.0:
				_go("work")
			else:
				return _move_to(goal)
		"work":
			action = "fällt Holz …" if role == "holzfaeller" else "sammelt Beeren …"
			face = (work_target - position).normalized()
			if swing <= 0.0:
				swing = 0.5
			if state_t >= 3.2 / work_speed():
				carrying = 1 + int(prof_lvl / 3)
				goal = main.world.storage_pos + Vector2(randf_range(-30, 30), 40)
				action = "bringt %s ins Lager" % Data.ROLES[role]["goods"]
				_go("to_store")
		"to_store":
			if _arrived(goal) or state_t > 25.0:
				_go("store")
			else:
				return _move_to(goal)
		"store":
			action = "lagert ein"
			if state_t >= 0.8:
				var res: String = Data.ROLES[role]["resource"]
				main.village[res] += carrying
				main.float_text(position + Vector2(0, -30), "+%d %s" % [carrying, "Holz" if res == "holz" else "Nahrung"], Color(0.8, 0.95, 0.6), 12)
				carrying = 0
				_gain_prof(1.0)
				gain_xp(6.0)
				wait = randf_range(1.0, 3.0)
				_go("rest")
		"flee":
			return _move_to(main.world.camp_pos + Vector2(randf_range(-20, 20), 0), 1.25)
	return Vector2.ZERO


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
				_go("patrol")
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
	if e == null or e.position.x > 1800.0:
		return
	foe = e
	_go("fight")


# ---------- Schaden, Stufen ----------
func take_hit(_attacker, dmg: float, _unblockable: bool) -> String:
	if downed:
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
		var cc := Color(0.55, 0.38, 0.2) if role == "holzfaeller" else Color(0.75, 0.15, 0.25)
		draw_rect(Rect2(-8, -RADIUS - 8, 16, 6), cc)
	var f := ThemeDB.fallback_font
	var title := "%s · %s · Lv %d" % [npc_name, role_name(), level]
	draw_string_outline(f, Vector2(-120, -RADIUS - 14), title, HORIZONTAL_ALIGNMENT_CENTER, 240, 10, 3, Color(0, 0, 0, 0.7))
	draw_string(f, Vector2(-120, -RADIUS - 14), title, HORIZONTAL_ALIGNMENT_CENTER, 240, 10, Color(0.8, 0.9, 1.0))
	draw_string_outline(f, Vector2(-120, RADIUS + 16), action, HORIZONTAL_ALIGNMENT_CENTER, 240, 9, 3, Color(0, 0, 0, 0.6))
	draw_string(f, Vector2(-120, RADIUS + 16), action, HORIZONTAL_ALIGNMENT_CENTER, 240, 9, Color(0.8, 0.8, 0.75))
	if hp < max_hp:
		draw_rect(Rect2(-16, -RADIUS - 10, 32, 3), Color(0, 0, 0, 0.7))
		draw_rect(Rect2(-16, -RADIUS - 10, 32 * hp / max_hp, 3), Color(0.3, 0.8, 0.35))
