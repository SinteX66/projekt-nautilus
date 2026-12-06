# Der Held: Bewegung, aktiver Kampf, nutzungsbasierte Fertigkeiten, Stufen.
extends CharacterBody2D

const Data = preload("res://scripts/data.gd")
const RADIUS := 14.0
const ATTACK_TIME := 0.34
const DODGE_TIME := 0.32

var main
var display_name: String = Data.PLAYER["name"]
var facing := Vector2.RIGHT
var level := 1
var xp := 0.0
var max_hp: float = Data.PLAYER["hp"]
var hp: float = max_hp
var max_st: float = Data.PLAYER["stamina"]
var st: float = max_st
var strength: int = Data.PLAYER["strength"]
var vitality: int = Data.PLAYER["vitality"]
var agility: int = Data.PLAYER["agility"]
var skills := {}

var atk_t := -1.0
var atk_hit_done := false
var dodge_t := -1.0
var dodge_dir := Vector2.ZERO
var blocking := false
var block_since := 99.0
var stagger_t := 0.0
var st_delay := 0.0
var since_hurt := 99.0
var riposte_t := 0.0
var exhausted_t := 0.0
var downed := false
var downed_t := 0.0
var hurt_flash := 0.0
var perfect_flash := 0.0
var cap_warned := {}
var deaths := 0
var bot := {}  # nur für den automatischen Test


func _ready() -> void:
	add_to_group("targets")
	add_to_group("player")
	collision_layer = 2
	collision_mask = 1 | 4
	var cs := CollisionShape2D.new()
	var c := CircleShape2D.new()
	c.radius = RADIUS
	cs.shape = c
	add_child(cs)
	for id in Data.SKILL_ORDER:
		skills[id] = {"lvl": 1, "xp": 0.0}
	var cam := Camera2D.new()
	cam.zoom = Vector2(1.35, 1.35)
	cam.position_smoothing_enabled = true
	cam.position_smoothing_speed = 7.0
	cam.limit_left = 0
	cam.limit_top = 0
	cam.limit_right = Data.MAP_W
	cam.limit_bottom = Data.MAP_H
	add_child(cam)
	cam.make_current()


# ---------- Werte ----------
func sk(id: String) -> int:
	return skills[id]["lvl"]

func skill_cap() -> int:
	return level * 5

func skill_need(lvl: int) -> float:
	return 4.0 + lvl * 1.3

func xp_needed() -> float:
	return floor(100.0 * pow(level, 1.75))

func move_speed() -> float:
	return 175.0 + agility * 2.0

func attack_power() -> float:
	return 6.0 + strength * 1.2 + sk("schwert") * 0.8

func crit_chance() -> float:
	return 0.05 + sk("schwert") * 0.004

func block_reduction() -> float:
	return minf(0.9, 0.55 + sk("block") * 0.012)

func defense_mult() -> float:
	return 1.0 - minf(0.5, vitality * 0.006 + sk("verteidigung") * 0.01)

func perfect_window() -> float:
	return minf(0.35, 0.2 + sk("parade") * 0.006)

func dodge_cost() -> float:
	return maxf(12.0, 24.0 - sk("ausweichen") * 0.4)

func iframe_time() -> float:
	return minf(0.32, 0.22 + sk("ausweichen") * 0.005)

func hit_radius() -> float:
	return RADIUS

func is_dead() -> bool:
	return downed


# ---------- Eingabe (Tastatur/Maus/Gamepad, oder Test-Bot) ----------
func _move_input() -> Vector2:
	if main.autotest:
		return bot.get("move", Vector2.ZERO)
	return Input.get_vector("move_left", "move_right", "move_up", "move_down")

func _just(a: String) -> bool:
	if main.autotest:
		var v: bool = bot.get(a, false)
		bot[a] = false
		return v
	return Input.is_action_just_pressed(a)

func _held(a: String) -> bool:
	if main.autotest:
		return bot.get(a + "_held", false)
	return Input.is_action_pressed(a)


# ---------- Ablauf ----------
func _physics_process(delta: float) -> void:
	hurt_flash = maxf(0.0, hurt_flash - delta)
	perfect_flash = maxf(0.0, perfect_flash - delta)
	if downed:
		downed_t -= delta
		velocity = Vector2.ZERO
		if downed_t <= 0.0:
			_finish_rescue()
		queue_redraw()
		return
	since_hurt += delta
	riposte_t = maxf(0.0, riposte_t - delta)
	exhausted_t = maxf(0.0, exhausted_t - delta)
	var mv := _move_input()
	var lock = main.nearest_enemy(position, 230.0)

	if stagger_t > 0.0:
		stagger_t -= delta
		blocking = false
		velocity = velocity.move_toward(Vector2.ZERO, 900.0 * delta)
	elif dodge_t >= 0.0:
		dodge_t += delta
		velocity = dodge_dir * (120.0 + 520.0 * (1.0 - dodge_t / DODGE_TIME))
		if dodge_t >= DODGE_TIME:
			dodge_t = -1.0
			collision_mask = 1 | 4
	else:
		var want_block := _held("block") and atk_t < 0.0
		if want_block and not blocking:
			block_since = 0.0
		blocking = want_block and st > 0.0
		if blocking:
			block_since += delta
		if _just("dodge") and st >= dodge_cost():
			st -= dodge_cost()
			st_delay = 0.6
			dodge_dir = mv.normalized() if mv.length() > 0.1 else -facing
			dodge_t = 0.0
			blocking = false
			atk_t = -1.0
			collision_mask = 1  # durch Monster hindurchrollen
			main.style["dodges"] += 1
			gain_skill("ausweichen", 0.15)
		elif _just("attack") and atk_t < 0.0 and st >= 5.0:
			atk_t = 0.0
			atk_hit_done = false
			st -= 6.0
			st_delay = 0.5
			blocking = false
			if lock != null:
				facing = (lock.position - position).normalized()
			elif mv.length() > 0.1:
				facing = mv.normalized()
		if atk_t >= 0.0:
			atk_t += delta
			if not atk_hit_done and atk_t >= 0.12:
				atk_hit_done = true
				_do_hit()
			velocity = facing * 50.0 if atk_t < 0.15 else Vector2.ZERO
			if atk_t >= ATTACK_TIME:
				atk_t = -1.0
		else:
			var spd := move_speed() * (0.45 if blocking else 1.0)
			velocity = mv * spd
			if blocking and lock != null:
				facing = (lock.position - position).normalized()
			elif mv.length() > 0.1:
				facing = mv.normalized()
	move_and_slide()
	_regen(delta)
	queue_redraw()


func _regen(delta: float) -> void:
	if st_delay > 0.0:
		st_delay -= delta
	else:
		st = minf(max_st, st + (10.0 if blocking else 32.0) * delta)
	var near_fire: bool = position.distance_to(main.world.camp_pos) < 170.0
	if near_fire:
		hp = minf(max_hp, hp + max_hp * 0.12 * delta)
	elif since_hurt > 6.0:
		hp = minf(max_hp, hp + max_hp * 0.03 * delta)


func _do_hit() -> void:
	for e in get_tree().get_nodes_in_group("enemies"):
		if e.hp <= 0.0:
			continue
		var to: Vector2 = e.position - position
		var reach: float = 46.0 + e.radius
		if to.length() > reach:
			continue
		if to.length() > e.radius + 6.0 and facing.dot(to.normalized()) < 0.35:
			continue
		var dmg := attack_power() * randf_range(0.88, 1.12)
		var crit := randf() < crit_chance()
		if crit:
			dmg *= 1.6
		if riposte_t > 0.0:
			dmg *= 2.0
			riposte_t = 0.0
			main.float_text(e.position + Vector2(0, -e.radius - 30), "KONTER!", Color(1, 0.85, 0.4), 18)
		if exhausted_t > 0.0:
			dmg *= 0.8
		var g: float = clamp(1.0 + (e.level - level) * 0.15, 0.3, 2.0)
		gain_skill("schwert", g)
		e.take_damage(dmg, self, crit)


# Wird von Monstern aufgerufen. Ergebnis: "dodge", "perfect", "block", "guardbreak", "hit"
func take_hit(attacker, dmg: float, unblockable: bool) -> String:
	if downed:
		return "none"
	if dodge_t >= 0.0 and dodge_t <= iframe_time():
		gain_skill("ausweichen", 1.5)
		main.style["dodged"] += 1
		main.float_text(position + Vector2(0, -30), "Ausgewichen", Color(0.5, 0.9, 1.0))
		return "dodge"
	var to_att: Vector2 = (attacker.position - position).normalized()
	if blocking and unblockable:
		main.float_text(position + Vector2(0, -44), "Nicht blockbar!", Color(1, 0.35, 0.3))
	if blocking and not unblockable and facing.dot(to_att) > -0.1:
		main.style["blocks"] += 1
		if block_since <= perfect_window():
			main.style["perfect"] += 1
			gain_skill("parade", 2.0)
			gain_skill("block", 0.5)
			riposte_t = 1.6
			st = minf(max_st, st + 12.0)
			perfect_flash = 0.4
			main.float_text(position + Vector2(0, -34), "PERFEKT!", Color(1, 0.85, 0.35), 20)
			return "perfect"
		var cost := dmg * 0.9 * (1.0 - minf(0.5, sk("block") * 0.01))
		if st >= cost:
			st -= cost
			st_delay = 0.7
			gain_skill("block", 1.0)
			main.float_text(position + Vector2(0, -30), "Geblockt", Color(0.8, 0.85, 0.95))
			_apply_damage(dmg * (1.0 - block_reduction()) * defense_mult())
			return "block"
		st = 0.0
		stagger_t = 0.8
		blocking = false
		gain_skill("block", 0.5)
		main.float_text(position + Vector2(0, -34), "Deckung gebrochen!", Color(1, 0.5, 0.3), 16)
		_apply_damage(dmg * 0.6 * defense_mult())
		return "guardbreak"
	main.style["hits"] += 1
	gain_skill("verteidigung", clamp(dmg / max_hp * 10.0, 0.5, 2.0))
	_apply_damage(dmg * defense_mult())
	return "hit"


func _apply_damage(d: float) -> void:
	if d <= 0.0:
		return
	hp -= d
	since_hurt = 0.0
	if main.view3d != null:
		main.view3d.add_shake(clampf(d / max_hp * 3.0, 0.08, 0.6))
	hurt_flash = 0.2
	main.damage_text(position + Vector2(0, -RADIUS), d, false, true)
	if hp <= 0.0:
		_start_rescue()


func _start_rescue() -> void:
	hp = 0.0
	downed = true
	downed_t = 2.5
	deaths += 1
	blocking = false
	atk_t = -1.0
	dodge_t = -1.0
	collision_mask = 1 | 4
	main.release_all_tokens(self)
	main.log_msg("Du wurdest besiegt. Die passive Fertigkeit »Rettung« greift …", Color(1, 0.5, 0.4))


func _finish_rescue() -> void:
	downed = false
	position = main.world.camp_pos + Vector2(0, 40)
	hp = max_hp
	st = max_st
	var lost := floorf(xp * 0.25)
	xp -= lost
	exhausted_t = 60.0
	main.log_msg("Du erwachst am Lagerfeuer von Morgenrot. −%d EP, Erschöpft (−20 %% Schaden, 60 s)." % lost, Color(1, 0.75, 0.5))


func gain_xp(amount: float) -> void:
	xp += amount
	while xp >= xp_needed():
		xp -= xp_needed()
		level += 1
		max_hp += 14.0
		max_st += 5.0
		strength += 2
		vitality += 2
		agility += 1
		hp = max_hp
		st = max_st
		cap_warned.clear()
		main.big_notice("STUFE %d" % level, "Leben, Ausdauer und Attribute steigen. Fertigkeits-Grenze jetzt %d." % skill_cap())
		main.log_msg("Du erreichst Stufe %d." % level, Color(1, 0.85, 0.4))


func gain_skill(id: String, amount: float) -> void:
	var s: Dictionary = skills[id]
	if s["lvl"] >= skill_cap():
		if not cap_warned.get(id, false):
			cap_warned[id] = true
			main.log_msg("%s ist an der Grenze (Stufe × 5). Steig eine Stufe auf!" % Data.SKILLS[id]["name"], Color(0.7, 0.7, 0.7))
		return
	s["xp"] += amount
	while s["xp"] >= skill_need(s["lvl"]) and s["lvl"] < skill_cap():
		s["xp"] -= skill_need(s["lvl"])
		s["lvl"] += 1
		main.log_msg("Fertigkeit %s steigt auf %d." % [Data.SKILLS[id]["name"], s["lvl"]], Color(0.95, 0.82, 0.5))
		main.float_text(position + Vector2(0, -52), "%s +1" % Data.SKILLS[id]["name"], Color(0.95, 0.82, 0.5), 13)
	if s["lvl"] >= skill_cap():
		s["xp"] = 0.0


# ---------- Zeichnen (Platzhalter-Grafik) ----------
func _draw() -> void:
	var body := Color(0.2, 0.24, 0.38)
	var trim := Color(0.78, 0.66, 0.42)
	if downed:
		body = Color(0.3, 0.3, 0.3)
	if hurt_flash > 0.0:
		body = body.lerp(Color(1, 0.2, 0.2), 0.6)
	var alpha := 0.55 if (dodge_t >= 0.0 and dodge_t <= iframe_time()) else 1.0
	draw_circle(Vector2.ZERO, 70.0, Color(1, 0.9, 0.7, 0.05))
	draw_set_transform(Vector2(0, 10), 0, Vector2(1, 0.45))
	draw_circle(Vector2.ZERO, RADIUS, Color(0, 0, 0, 0.35))
	draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)
	if dodge_t >= 0.0:
		draw_circle(-dodge_dir * 14.0, RADIUS * 0.9, Color(body, 0.25))
	# Umhang + Körper
	draw_circle(-facing * 4.0, RADIUS + 1.0, Color(0.35, 0.12, 0.14, alpha))
	draw_circle(Vector2.ZERO, RADIUS, Color(body, alpha))
	draw_arc(Vector2.ZERO, RADIUS, 0, TAU, 24, Color(trim, alpha), 1.5)
	draw_circle(facing * 5.0, 6.0, Color(0.85, 0.72, 0.6, alpha))
	# Schwert
	var base_a := facing.angle()
	var sword_a := base_a + 0.9
	if atk_t >= 0.0:
		var p: float = clamp(atk_t / 0.2, 0.0, 1.0)
		sword_a = base_a - 1.3 + 2.6 * p
		draw_arc(Vector2.ZERO, 40, base_a - 1.3, sword_a, 16, Color(1, 1, 1, 0.35 * (1.0 - p * 0.5)), 10)
	var hand := Vector2.RIGHT.rotated(sword_a) * (RADIUS - 2)
	draw_line(hand, hand + Vector2.RIGHT.rotated(sword_a) * 30, Color(0.85, 0.87, 0.92, alpha), 3)
	draw_line(hand + Vector2.RIGHT.rotated(sword_a + PI / 2) * 5, hand + Vector2.RIGHT.rotated(sword_a - PI / 2) * 5, trim, 2)
	# Schild beim Blocken
	if blocking:
		var c := Color(0.75, 0.78, 0.85)
		if block_since <= perfect_window():
			c = Color(1, 0.85, 0.35)
		draw_arc(Vector2.ZERO, RADIUS + 7, base_a - 0.95, base_a + 0.95, 14, c, 5)
	if perfect_flash > 0.0:
		var k := 1.0 - perfect_flash / 0.4
		draw_arc(Vector2.ZERO, RADIUS + 10 + k * 40, 0, TAU, 32, Color(1, 0.85, 0.35, 1.0 - k), 3)
	if stagger_t > 0.0:
		for i in 3:
			var a := float(i) * TAU / 3.0 + Time.get_ticks_msec() * 0.008
			draw_circle(Vector2(0, -24) + Vector2(cos(a) * 10, sin(a) * 3), 2.5, Color(1, 1, 0.6))
