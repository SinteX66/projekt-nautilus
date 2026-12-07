# Ein Abenteurer als echte Figur (nur in Heldennähe). Die Daten stehen in adventurers.gd;
# diese Figur läuft zu deren Ziel, kämpft gegen Monster in der Nähe und meldet zurück.
extends CharacterBody2D

const Data = preload("res://scripts/data.gd")
const RADIUS := 12.0

var main
var mgr
var rec: Dictionary
var npc_name := ""
var gender := "m"
var race := "mensch"
var role := "abenteurer"
var look := {}
var level := 1
var max_hp := 100.0
var hp := 100.0
var kills := 0
var foe = null
var atk_cd := 0.0
var scan_t := 0.0
var state := "gehen"
var action := ""
var face := Vector2.DOWN
var swing := 0.0
var flash := 0.0
var sleeping := false
var downed := false
var partner := ""
var carrying := 0
var carry_res := ""
var age := 25.0
var wander_t := 0.0
var wander_goal := Vector2.ZERO


func setup(m, mg, a: Dictionary) -> void:
	main = m
	mgr = mg
	rec = a
	npc_name = mg.display_name(a)
	gender = str(a["gender"])
	race = str(a["race"])
	look = a["look"]
	look["gender"] = gender
	position = a["pos"]
	_sync_level()
	hp = max_hp * clampf(float(a["hp"]), 0.1, 1.0)


func _sync_level() -> void:
	level = int(rec["level"])
	max_hp = 120.0 + 16.0 * (level - 1)


func _ready() -> void:
	add_to_group("adventurers")
	add_to_group("targets")
	collision_layer = 8
	collision_mask = 1
	var cs := CollisionShape2D.new()
	var c := CircleShape2D.new()
	c.radius = RADIUS
	cs.shape = c
	add_child(cs)


func is_child() -> bool:
	return false


func role_name() -> String:
	return "Abenteurerin" if gender == "w" else "Abenteurer"


func look_key() -> String:
	return str(race) + str(look)


func is_dead() -> bool:
	return downed


func hit_radius() -> float:
	return RADIUS


func weapon_metal() -> String:
	return ["iron", "steel", "gold"][clampi(int(rec["weapon"]), 0, 2)]


func on_level() -> void:
	_sync_level()
	hp = max_hp
	main.float_text(position + Vector2(0, -40), "Stufe %d!" % level, Color(0.7, 0.9, 1.0), 13)


func gain_xp(x: float) -> void:
	mgr.gain_xp(rec, x)


func on_kill(e) -> void:
	rec["kills"] = int(rec["kills"]) + 1
	rec["gold"] = int(rec["gold"]) + randi_range(2, 6) * maxi(1, int(e.level))


func take_hit(attacker, dmg: float, _unblockable: bool) -> String:
	if downed:
		return "none"
	hp -= dmg
	flash = 0.15
	main.damage_text(position + Vector2(0, -RADIUS), dmg, false, true)
	if foe == null and attacker is CharacterBody2D and is_instance_valid(attacker) and attacker.is_in_group("enemies"):
		foe = attacker
	rec["hp"] = clampf(hp / max_hp, 0.0, 1.0)
	if hp <= 0.0:
		downed = true
		visible = false
		collision_layer = 0
		if randf() < 0.3:
			mgr._die(rec, "fiel vor deinen Augen im Kampf")
		else:
			main.log_msg("%s wurde schwer verletzt und schleppt sich zum nächsten Ort." % npc_name, Color(1, 0.7, 0.55))
			rec["hp"] = 0.15
			mgr._go_town(rec)
			mgr._hide(rec)
	return "hit"


func _physics_process(delta: float) -> void:
	if downed:
		return
	atk_cd -= delta
	swing = maxf(0.0, swing - delta)
	flash = maxf(0.0, flash - delta)
	if int(rec["level"]) != level:
		_sync_level()
	var v := Vector2.ZERO
	if foe != null and (not is_instance_valid(foe) or foe.hp <= 0.0):
		foe = null
	scan_t -= delta
	if scan_t <= 0.0 and foe == null and hp > max_hp * 0.3:
		scan_t = 0.5
		var e = main.nearest_enemy(position, 420.0)
		if e != null:
			foe = e
	if foe != null:
		state = "fight"
		action = "kämpft gegen %s" % foe.display_name
		var to: Vector2 = foe.position - position
		face = to.normalized()
		if to.length() > 34.0 + foe.radius:
			v = to.normalized() * 125.0
		elif atk_cd <= 0.0:
			atk_cd = 0.9
			swing = 0.3
			var dmg: float = (10.0 + level * 4.5) * (1.0 + int(rec["weapon"]) * 0.3) * randf_range(0.85, 1.15)
			if foe.hp - dmg <= 0.0:
				on_kill(foe)
			foe.take_damage(dmg, self, false)
	else:
		state = "gehen"
		var goal: Vector2 = rec["goal"]
		match str(rec["mode"]):
			"reise_jagd":
				action = "zieht auf die Jagd"
			"jagd":
				action = "sucht Monster"
				# durchs Jagdgebiet streifen
				wander_t -= delta
				if wander_t <= 0.0:
					wander_t = randf_range(4.0, 9.0)
					wander_goal = (rec["goal"] as Vector2) + Vector2.RIGHT.rotated(randf() * TAU) * randf_range(80.0, 300.0)
				goal = wander_goal
			"reise_stadt":
				action = "geht ins Gasthaus" if mgr.attraction(int(rec["town"])) > 1.0 else "reist weiter"
			"stadt":
				action = "rastet im Ort"
				# im Ort ein bisschen herumschlendern
				wander_t -= delta
				if wander_t <= 0.0:
					wander_t = randf_range(3.0, 7.0)
					wander_goal = mgr.town_pos(int(rec["town"])) + Vector2.RIGHT.rotated(randf() * TAU) * randf_range(40.0, 180.0)
				goal = wander_goal
		if position.distance_to(goal) > 14.0:
			v = (goal - position).normalized() * (70.0 if str(rec["mode"]) == "stadt" else 110.0)
		# langsam heilen, wenn nicht gekämpft wird
		hp = minf(max_hp, hp + max_hp * 0.01 * delta)
		rec["hp"] = clampf(hp / max_hp, 0.0, 1.0)
	if v.length() > 1.0:
		face = v.normalized()
	velocity = v
	move_and_slide()
