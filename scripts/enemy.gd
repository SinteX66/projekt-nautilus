# Monster mit einfacher taktischer KI:
# - Rudel/Gruppen alarmieren sich gegenseitig
# - höchstens 2 greifen gleichzeitig an, die anderen umkreisen und flankieren
# - Goblins fliehen bei wenig Leben und rufen Hilfe
# - Schützen halten Abstand, schwere Gegner nutzen unblockbare Wuchtangriffe
# - der Drache hat mehrere Angriffe und wird rasend
extends CharacterBody2D

const Data = preload("res://scripts/data.gd")
const Projectile = preload("res://scripts/projectile.gd")

enum S { IDLE, CHASE, POSITION, WINDUP, RECOVER, STUNNED, FLEE, RETURN }

var main
var type_id := ""
var d := {}
var display_name := ""
var level := 1
var zone := 0
var max_hp := 10.0
var hp := 10.0
var dmg := 5.0
var speed := 100.0
var radius := 14.0
var reach := 34.0
var behavior := "melee"
var legendary := false
var xp_value := 10.0
var state := S.IDLE
var state_t := 0.0
var target = null
var token_id := 0
var home := Vector2.ZERO
var wander_to := Vector2.ZERO
var wander_wait := 0.0
var pack_id := -1
var attack_dir := Vector2.RIGHT
var attack_kind := "melee"
var unblockable := false
var cur_windup := 0.5
var flash := 0.0
var kb := Vector2.ZERO
var slot_angle := 0.0
var slot_dir := 1.0
var hurt_by_player := false
var fled := false
var scan_t := 0.0
var token_t := 0.0
var stun_time := 0.0
var vuln_t := 0.0      # Schwachstelle: nimmt mehr Schaden
var last_crit := false
var dot_dps := 0.0     # Schaden über Zeit (Blutung, Gift)
var dot_t := 0.0
var dot_from = null
var dot_tick := 0.0
var enraged := false
var face := Vector2.RIGHT
var anim := 0.0


func setup(m, tid: String, lvl: int, pos: Vector2, pack: int) -> void:
	main = m
	type_id = tid
	d = Data.ENEMIES[tid]
	level = lvl
	position = pos
	home = pos
	wander_to = pos
	pack_id = pack
	display_name = d["name"]
	behavior = d["behavior"]
	legendary = d.get("legendary", false)
	max_hp = d["hp"] * (1.0 + 0.28 * (lvl - 1))
	hp = max_hp
	dmg = d["dmg"] * (1.0 + 0.16 * (lvl - 1))
	speed = d["speed"]
	radius = d["radius"]
	reach = d["range"]
	xp_value = d["xp"] * (1.0 + 0.35 * (lvl - 1))
	slot_angle = randf() * TAU
	slot_dir = 1.0 if randf() < 0.5 else -1.0
	anim = randf() * 10.0
	zone = m.world.zone_at_pos(pos)


func _ready() -> void:
	add_to_group("enemies")
	collision_layer = 4
	collision_mask = 1 | 2 | 4 | 16
	var cs := CollisionShape2D.new()
	var c := CircleShape2D.new()
	c.radius = radius * 0.85
	cs.shape = c
	add_child(cs)


func _set_state(s: int) -> void:
	state = s
	state_t = 0.0


func _physics_process(delta: float) -> void:
	state_t += delta
	anim += delta
	flash = maxf(0.0, flash - delta)
	vuln_t = maxf(0.0, vuln_t - delta)
	if dot_t > 0.0:
		dot_t -= delta
		dot_tick -= delta
		if dot_tick <= 0.0:
			dot_tick = 1.0
			take_damage(dot_dps, dot_from if is_instance_valid(dot_from) else null, false)
			if hp <= 0.0:
				return
	if target != null and (not is_instance_valid(target) or target.is_dead() or _hidden(target)):
		_lose_target()
	var desired := Vector2.ZERO
	match state:
		S.IDLE:
			scan_t -= delta
			if scan_t <= 0.0:
				scan_t = 0.3 + randf() * 0.2
				_scan()
			if state == S.IDLE:
				if position.distance_to(wander_to) > 10.0:
					desired = (wander_to - position).normalized() * speed * 0.3
				else:
					wander_wait -= delta
					if wander_wait <= 0.0:
						wander_wait = randf_range(1.5, 4.5)
						wander_to = home + Vector2(randf_range(-170, 170), randf_range(-170, 170))
		S.CHASE:
			desired = _chase()
		S.POSITION:
			desired = _position_around(delta)
		S.WINDUP:
			if target != null and (behavior == "ranged" or behavior == "dragon") and state_t < cur_windup * 0.5:
				attack_dir = attack_dir.slerp((target.position - position).normalized(), 0.15)
			if state_t >= cur_windup:
				_execute_attack()
				_set_state(S.RECOVER)
		S.RECOVER:
			if state_t >= d["recover"] * (0.75 if enraged else 1.0):
				_release_token()
				_set_state(S.CHASE)
		S.STUNNED:
			if state_t >= stun_time:
				_set_state(S.CHASE)
		S.FLEE:
			if target != null:
				desired = (position - target.position).normalized() * speed * 1.1
			hp = minf(max_hp, hp + max_hp * 0.04 * delta)
			if state_t > 3.5:
				_set_state(S.CHASE)
		S.RETURN:
			hp = minf(max_hp, hp + max_hp * 0.25 * delta)
			if position.distance_to(home) > 20.0:
				desired = (home - position).normalized() * speed * 0.8
			else:
				hp = max_hp
				hurt_by_player = false
				fled = false
				_set_state(S.IDLE)
	if desired.length() > 1.0:
		face = desired.normalized()
	if state == S.WINDUP or state == S.RECOVER:
		face = attack_dir
	velocity = desired + kb
	kb = kb.move_toward(Vector2.ZERO, 900.0 * delta)
	move_and_slide()
	queue_redraw()


func _scan() -> void:
	var best = null
	var bd: float = d["aggro"]
	for t in main.targets_near(position, bd):
		if t.is_dead() or _hidden(t):
			continue
		var dist := position.distance_to(t.position)
		if dist < bd:
			bd = dist
			best = t
	if best != null:
		aggro(best, true)


func aggro(t, alert: bool) -> void:
	if t == null or not is_instance_valid(t) or t.is_dead() or _hidden(t):
		return
	if target == t and state != S.IDLE and state != S.RETURN:
		return
	target = t
	_set_state(S.CHASE)
	main.float_text(position + Vector2(0, -radius - 26), "!", Color(1, 0.75, 0.2), 18)
	if alert:
		for e in get_tree().get_nodes_in_group("enemies"):
			if e == self or e.target != null:
				continue
			var dist := position.distance_to(e.position)
			if (pack_id >= 0 and e.pack_id == pack_id and dist < 600.0) or dist < 220.0:
				e.aggro(t, false)


func _lose_target() -> void:
	_release_token()
	target = null
	if state != S.RETURN:
		_set_state(S.RETURN)


func _leash() -> float:
	return 650.0 if legendary else 900.0


func _chase() -> Vector2:
	if target == null:
		return Vector2.ZERO
	if position.distance_to(home) > _leash():
		_lose_target()
		return Vector2.ZERO
	var to: Vector2 = target.position - position
	var dist := to.length()
	var dir := to.normalized()
	match behavior:
		"ranged":
			if dist > reach * 0.85:
				return dir * speed
			if dist < 150.0:
				return -dir * speed * 0.9
			if state_t > 0.7:
				_begin_attack()
				return Vector2.ZERO
			return dir.orthogonal() * speed * 0.55 * slot_dir
		"dragon":
			if dist < 320.0 and state_t > 0.5:
				_begin_attack()
				return Vector2.ZERO
			return dir * speed
	var need: float = reach + target.hit_radius() - 4.0
	if dist <= need + 6.0:
		if token_id != 0 or main.try_token(target, self):
			_begin_attack()
		else:
			_set_state(S.POSITION)
		return Vector2.ZERO
	if dist < need + 110.0 and token_id == 0 and not main.token_free(target):
		_set_state(S.POSITION)
		return Vector2.ZERO
	return dir * speed


# Wartende Monster umkreisen das Ziel und warten auf ihre Chance (Flankieren).
func _position_around(delta: float) -> Vector2:
	if target == null:
		return Vector2.ZERO
	slot_angle += delta * 0.7 * slot_dir
	var ring := reach + 75.0
	var want: Vector2 = target.position + Vector2.RIGHT.rotated(slot_angle) * ring
	token_t += delta
	if token_t > 0.35:
		token_t = 0.0
		if main.try_token(target, self):
			_set_state(S.CHASE)
			return Vector2.ZERO
	var v := want - position
	if v.length() < 8.0:
		return Vector2.ZERO
	return v.normalized() * speed * 0.75


func _begin_attack() -> void:
	if target == null:
		return
	attack_dir = (target.position - position).normalized()
	var adapt: float = main.adapt_unblock
	var mult := 1.0
	match behavior:
		"brute":
			unblockable = randf() < d["unblock"] + adapt
			attack_kind = "slam" if unblockable else "melee"
			if unblockable:
				mult = 1.2
		"ranged":
			attack_kind = "shot"
			unblockable = false
		"dragon":
			var dist: float = position.distance_to(target.position)
			var r := randf()
			if dist < 150.0 and r < 0.5:
				attack_kind = "melee"
				unblockable = false
			elif dist < 170.0 and r < 0.8:
				attack_kind = "tail"
				unblockable = true
				mult = 0.9
			else:
				attack_kind = "breath"
				unblockable = true
				mult = 1.3
		_:
			unblockable = randf() < d["unblock"] + adapt * 0.6
			attack_kind = "melee"
	var feint: float = main.adapt_feint
	cur_windup = d["windup"] * mult * (0.8 if enraged else 1.0) * randf_range(1.0 - feint, 1.0 + feint)
	_set_state(S.WINDUP)


func _execute_attack() -> void:
	if target == null or not is_instance_valid(target):
		return
	if attack_kind == "shot":
		var p := Projectile.new()
		p.setup(main, self, position + attack_dir * (radius + 6.0), attack_dir * 430.0, dmg * randf_range(0.9, 1.1))
		main.effects.add_child(p)
		return
	for t in get_tree().get_nodes_in_group("targets"):
		if t.is_dead() or not _in_area(t):
			continue
		var res: String = t.take_hit(self, dmg * randf_range(0.9, 1.1), unblockable)
		if res == "perfect":
			stun(0.6 if legendary else 1.3)


func _in_area(t) -> bool:
	var tp: Vector2 = t.position
	var tr: float = t.hit_radius()
	match attack_kind:
		"melee":
			return _in_sector(tp, tr, reach + 10.0, 1.0)
		"slam":
			return tp.distance_to(position + attack_dir * reach * 0.6) <= reach * 1.1 + tr
		"breath":
			return _in_sector(tp, tr, 300.0, 0.4)
		"tail":
			return tp.distance_to(position) <= radius + 110.0 + tr
	return false


func _in_sector(tp: Vector2, tr: float, r: float, half: float) -> bool:
	var to := tp - position
	if to.length() > r + tr:
		return false
	if to.length() < radius + tr + 4.0:
		return true
	return abs(attack_dir.angle_to(to)) <= half


func add_dot(dps: float, dur: float, from) -> void:
	dot_dps = maxf(dot_dps if dot_t > 0.0 else 0.0, dps)
	dot_t = dur
	dot_from = from
	if dot_tick <= 0.0:
		dot_tick = 1.0


func _hidden(t) -> bool:
	return t.has_method("is_hidden") and t.is_hidden()


func stun(t: float) -> void:
	_release_token()
	stun_time = t
	_set_state(S.STUNNED)
	main.float_text(position + Vector2(0, -radius - 20), "Taumelt!", Color(0.7, 0.8, 1.0))


func _release_token() -> void:
	if token_id != 0:
		main.release_token(token_id)
		token_id = 0


func take_damage(amount: float, from, crit: bool) -> void:
	if hp <= 0.0:
		return
	if vuln_t > 0.0:
		amount *= 1.35
	last_crit = crit
	if from == main.player and main.player.ab != null:
		main.player.ab.on_dealt(self, amount)
	hp -= amount
	flash = 0.12
	if main.view3d != null and main.view3d.vfx != null and main.view3d.visible:
		main.view3d.vfx.hit(position, crit, radius * 0.045 + 0.4)
	main.damage_text(position + Vector2(0, -radius), amount, crit, false)
	if from == main.player:
		hurt_by_player = true
	if not legendary and behavior != "brute" and is_instance_valid(from):
		kb = (position - from.position).normalized() * 170.0
	if hp <= 0.0:
		_die(from)
		return
	if target == null or state == S.IDLE or state == S.RETURN:
		aggro(from, true)
	if behavior == "melee" and not fled and hp < max_hp * 0.3:
		fled = true
		_release_token()
		_set_state(S.FLEE)
		main.float_text(position + Vector2(0, -radius - 24), "Hilfe!", Color(1, 0.9, 0.5))
		for e in get_tree().get_nodes_in_group("enemies"):
			if e != self and e.target == null and position.distance_to(e.position) < 520.0:
				e.aggro(from, false)
	if legendary and not enraged and hp < max_hp * 0.4:
		enraged = true
		main.big_notice("VHARZUL IST RASEND", "Seine Angriffe werden schneller.")


func _die(killer) -> void:
	_release_token()
	main.on_enemy_killed(self, killer)
	queue_free()


# ---------- Zeichnen ----------
func _draw() -> void:
	if state == S.WINDUP:
		_draw_telegraph()
	var col: Color = d["color"]
	if flash > 0.0:
		col = col.lerp(Color.WHITE, 0.7)
	if state == S.STUNNED:
		col = col.lerp(Color(0.6, 0.65, 1.0), 0.35)
	draw_set_transform(Vector2(0, radius * 0.6), 0, Vector2(1, 0.45))
	draw_circle(Vector2.ZERO, radius * 1.1, Color(0, 0, 0, 0.35))
	draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)
	var fa := face.angle()
	var eye := Color(1, 0.25, 0.15) if zone >= 2 else Color(1, 0.85, 0.3)
	match d["shape"]:
		"wolf":
			draw_set_transform(Vector2.ZERO, fa, Vector2(1.45, 0.8))
			draw_circle(Vector2.ZERO, radius, col)
			draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)
			draw_line(-face * radius * 1.3, -face * radius * 2.0 + face.orthogonal() * sin(anim * 8.0) * 4.0, col.darkened(0.2), 4)
			draw_circle(face * radius * 1.25, radius * 0.55, col.darkened(0.15))
			draw_circle(face * radius * 1.45 + face.orthogonal() * 3.0, 1.8, eye)
			draw_circle(face * radius * 1.45 - face.orthogonal() * 3.0, 1.8, eye)
		"goblin", "archer":
			draw_circle(Vector2.ZERO, radius, col)
			var ear := face.orthogonal() * radius
			draw_colored_polygon(PackedVector2Array([ear * 0.6, ear * 1.6 - face * 4.0, ear * 0.6 + face * 5.0]), col.darkened(0.2))
			draw_colored_polygon(PackedVector2Array([-ear * 0.6, -ear * 1.6 - face * 4.0, -ear * 0.6 + face * 5.0]), col.darkened(0.2))
			draw_circle(face * radius * 0.55 + face.orthogonal() * 3.5, 1.8, eye)
			draw_circle(face * radius * 0.55 - face.orthogonal() * 3.5, 1.8, eye)
			if d["shape"] == "archer":
				draw_arc(face * radius * 0.8, radius * 0.9, fa - 1.2, fa + 1.2, 12, Color(0.45, 0.3, 0.15), 2.5)
			else:
				draw_line(face.orthogonal() * radius * 0.8, face.orthogonal() * radius * 0.8 + face * 18.0, Color(0.4, 0.28, 0.18), 4)
		"skeleton":
			draw_circle(Vector2.ZERO, radius, col)
			draw_circle(face * 3.0 + face.orthogonal() * 4.0, 2.6, Color(0.1, 0.1, 0.1))
			draw_circle(face * 3.0 - face.orthogonal() * 4.0, 2.6, Color(0.1, 0.1, 0.1))
			draw_arc(face * radius * 0.8, radius * 0.9, fa - 1.2, fa + 1.2, 12, Color(0.3, 0.25, 0.2), 2.5)
		"orc":
			draw_circle(Vector2.ZERO, radius, col)
			draw_arc(Vector2.ZERO, radius, 0, TAU, 24, col.darkened(0.45), 4)
			draw_line(face * radius * 0.7 + face.orthogonal() * 5.0, face * radius * 1.1 + face.orthogonal() * 7.0, Color(0.95, 0.9, 0.8), 3)
			draw_line(face * radius * 0.7 - face.orthogonal() * 5.0, face * radius * 1.1 - face.orthogonal() * 7.0, Color(0.95, 0.9, 0.8), 3)
			var axe := face.orthogonal() * radius
			draw_line(axe, axe + face * 30.0, Color(0.35, 0.25, 0.18), 4)
			draw_circle(axe + face * 30.0, 7.0, Color(0.6, 0.6, 0.62))
		"wyvern", "dragon":
			var wing := face.orthogonal()
			var flap := sin(anim * (3.0 if d["shape"] == "dragon" else 6.0)) * 0.25 + 1.0
			var span := radius * 2.2 * flap
			var wc := col.darkened(0.3)
			draw_colored_polygon(PackedVector2Array([face * radius * 0.3, wing * span - face * radius * 0.4, -face * radius * 0.6]), wc)
			draw_colored_polygon(PackedVector2Array([face * radius * 0.3, -wing * span - face * radius * 0.4, -face * radius * 0.6]), wc)
			var tail := PackedVector2Array()
			for i in 8:
				var k := float(i) / 7.0
				tail.append(-face * radius * (0.8 + k * 1.6) + wing * sin(anim * 3.0 + k * 3.0) * radius * 0.3 * k)
			draw_polyline(tail, col, maxf(3.0, radius * 0.25 * 1.0))
			draw_set_transform(Vector2.ZERO, fa, Vector2(1.25, 0.85))
			draw_circle(Vector2.ZERO, radius, col)
			draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)
			draw_circle(face * radius * 1.25, radius * 0.45, col.lightened(0.1))
			var ec := Color(1, 0.55, 0.1)
			draw_circle(face * radius * 1.45 + wing * radius * 0.18, radius * 0.08 + 1.0, ec)
			draw_circle(face * radius * 1.45 - wing * radius * 0.18, radius * 0.08 + 1.0, ec)
			if enraged:
				draw_arc(Vector2.ZERO, radius * 1.6 + sin(anim * 10.0) * 4.0, 0, TAU, 40, Color(1, 0.3, 0.1, 0.5), 4)
	if state == S.STUNNED:
		for i in 3:
			var a := float(i) * TAU / 3.0 + anim * 6.0
			draw_circle(Vector2(0, -radius - 10) + Vector2(cos(a) * 10, sin(a) * 3), 2.5, Color(1, 1, 0.6))
	_draw_plate()


func _draw_plate() -> void:
	var f := ThemeDB.fallback_font
	var p = main.player
	var diff: int = level - p.level
	var nc := Color(1, 0.95, 0.6)
	if diff <= -5:
		nc = Color(0.6, 0.6, 0.6)
	elif diff <= -2:
		nc = Color(0.5, 0.9, 0.4)
	elif diff >= 5:
		nc = Color(1, 0.3, 0.25)
	elif diff >= 3:
		nc = Color(1, 0.6, 0.25)
	var lvl_txt := ("Lv ??" if diff >= 10 else "Lv %d" % level)
	var fs := 15 if legendary else 10
	var y := -radius - 14.0
	var w := maxf(radius * 2.6, 40.0)
	if legendary:
		draw_string(f, Vector2(-150, y - 16), "★ LEGENDÄR ★", HORIZONTAL_ALIGNMENT_CENTER, 300, 11, Color(1, 0.75, 0.3))
	draw_string_outline(f, Vector2(-150, y - 3), "%s  %s" % [display_name, lvl_txt], HORIZONTAL_ALIGNMENT_CENTER, 300, fs, 3, Color(0, 0, 0, 0.8))
	draw_string(f, Vector2(-150, y - 3), "%s  %s" % [display_name, lvl_txt], HORIZONTAL_ALIGNMENT_CENTER, 300, fs, nc)
	if hp < max_hp or legendary:
		draw_rect(Rect2(-w / 2, y, w, 4), Color(0, 0, 0, 0.7))
		draw_rect(Rect2(-w / 2, y, w * maxf(0.0, hp / max_hp), 4), Color(0.8, 0.15, 0.12))


func _draw_telegraph() -> void:
	var p: float = clamp(state_t / cur_windup, 0.0, 1.0)
	var c := Color(1, 0.18, 0.12) if unblockable else Color(1, 0.82, 0.3)
	var a := attack_dir.angle()
	match attack_kind:
		"melee":
			var r := reach + 10.0
			draw_colored_polygon(Data.sector(Vector2.ZERO, a, 1.0, r), Color(c, 0.15))
			draw_colored_polygon(Data.sector(Vector2.ZERO, a, 1.0, r * p), Color(c, 0.35))
		"slam":
			var center := attack_dir * reach * 0.6
			draw_circle(center, reach * 1.1, Color(c, 0.15))
			draw_circle(center, reach * 1.1 * p, Color(c, 0.35))
		"breath":
			draw_colored_polygon(Data.sector(Vector2.ZERO, a, 0.4, 300.0), Color(c, 0.15))
			draw_colored_polygon(Data.sector(Vector2.ZERO, a, 0.4, 300.0 * p), Color(c, 0.35))
		"tail":
			draw_circle(Vector2.ZERO, radius + 110.0, Color(c, 0.15))
			draw_circle(Vector2.ZERO, (radius + 110.0) * p, Color(c, 0.3))
		"shot":
			draw_line(Vector2.ZERO, attack_dir * 320.0, Color(c, 0.2 + 0.5 * p), 2)
	if target != main.player:
		return
	var remaining := cur_windup - state_t
	var f := ThemeDB.fallback_font
	if unblockable and remaining < 0.6:
		draw_string_outline(f, Vector2(-100, -radius - 44), "AUSWEICHEN!", HORIZONTAL_ALIGNMENT_CENTER, 200, 14, 3, Color(0, 0, 0))
		draw_string(f, Vector2(-100, -radius - 44), "AUSWEICHEN!", HORIZONTAL_ALIGNMENT_CENTER, 200, 14, Color(1, 0.3, 0.25))
	# Perfekt-Block-Hinweis: ein Ring schließt sich um den Helden. Wird er golden -> Block drücken!
	if main.hint_enabled and not unblockable and attack_kind != "shot":
		var lead := 0.6
		if remaining <= lead:
			var q := remaining / lead
			var lp: Vector2 = main.player.position - position
			var base_r: float = main.player.RADIUS + 7.0
			var in_window: bool = remaining <= main.player.perfect_window()
			draw_arc(lp, base_r, 0, TAU, 32, Color(1, 1, 1, 0.25), 1.0)
			draw_arc(lp, base_r + q * 50.0, 0, TAU, 32, Color(1, 0.85, 0.3) if in_window else Color(1, 1, 1, 0.75), 3.0 if in_window else 1.5)
			var ex := "!" if not in_window else "BLOCK!"
			draw_string_outline(f, Vector2(-100, -radius - 30), ex, HORIZONTAL_ALIGNMENT_CENTER, 200, 16, 3, Color(0, 0, 0))
			draw_string(f, Vector2(-100, -radius - 30), ex, HORIZONTAL_ALIGNMENT_CENTER, 200, 16, Color(1, 0.85, 0.3) if in_window else Color.WHITE)
