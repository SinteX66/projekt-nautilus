# Der Held: Bewegung, aktiver Kampf, nutzungsbasierte Fertigkeiten, Stufen.
extends CharacterBody2D

const Data = preload("res://scripts/data.gd")
const HeroLook = preload("res://scripts/hero_look.gd")
const LpcLook = preload("res://scripts/lpc_look.gd")
const Abilities = preload("res://scripts/abilities.gd")
const RADIUS := 14.0
const ATTACK_TIME := 0.34
const DODGE_TIME := 0.32

var main
var display_name: String = Data.PLAYER["name"]
var facing := Vector2.RIGHT
var level := 1
var xp := 0.0
var base_hp: float = Data.PLAYER["hp"]   # Leben ohne Ausrüstung
var max_hp: float = base_hp
var hp: float = max_hp
var max_st: float = Data.PLAYER["stamina"]
var st: float = max_st
var strength: int = Data.PLAYER["strength"]
var vitality: int = Data.PLAYER["vitality"]
var agility: int = Data.PLAYER["agility"]
var skills := {}
var race := "mensch"
var look := HeroLook.default_look()   # Geschlecht, Frisur, Farben
var gold := 0
var inventory := []          # Liste von Gegenständen: {"id", "rarity", "count"}
var equipment := {"weapon": null, "head": null, "body": null, "trinket": null}
var bonus := {"strength": 0, "vitality": 0, "agility": 0, "hp": 0.0, "def": 0.0, "speed": 0.0}
var potion_cd := 0.0
var ab              # aktive Fähigkeiten (abilities.gd)
var dash_mult := 1.0   # weitere Rolle bei Sprung-Fähigkeiten
var paths := {}            # Pfad -> {"pts": Punkte, "rank": Rang}
var deeds := {}            # gezählte Taten (z. B. Siege je Monsterart)
var path_slots := ["", "", "", ""]   # Plätze 5–8 der Leiste
var profs := {}             # Beruf -> {"lvl", "xp"}
var prof_slot := ""        # Berufs-Fähigkeit auf Platz 4 ("" = automatisch)
var lb_combo := false      # Controller: LB gehalten + Steuerkreuz benutzt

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
	ab = Abilities.new(self)
	equipment["weapon"] = {"id": "schwert_rostig", "rarity": 0, "count": 1}
	add_item("heiltrank", 0, 2, false)
	recompute()
	var cam := Camera2D.new()
	cam.zoom = Vector2(1.35, 1.35)
	cam.position_smoothing_enabled = true
	cam.position_smoothing_speed = 7.0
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

func str_total() -> int:
	return strength + int(bonus["strength"])

func vit_total() -> int:
	return vitality + int(bonus["vitality"])

func agi_total() -> int:
	return agility + int(bonus["agility"])

func move_speed() -> float:
	return 175.0 + agi_total() * 2.0 + float(bonus["speed"]) + float(Data.RACES[race]["speed"])

func attack_power() -> float:
	return (weapon_stat("dmg") + str_total() * 1.2 + sk(weapon_skill()) * 0.8) * (ab.power_mult() if ab != null else 1.0)

func crit_chance() -> float:
	return 0.05 + weapon_stat("crit") + sk(weapon_skill()) * 0.004 + (ab.crit_bonus() if ab != null else 0.0)

func block_reduction() -> float:
	return minf(0.9, 0.55 + sk("block") * 0.012)

func defense_mult() -> float:
	return 1.0 - minf(0.75, vit_total() * 0.006 + sk("verteidigung") * 0.01 + float(bonus["def"]))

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


# Mondschritt: Monster sehen den Helden nicht
func is_hidden() -> bool:
	return ab != null and ab.hidden_t > 0.0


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
	potion_cd = maxf(0.0, potion_cd - delta)
	if _just("potion"):
		use_potion()
	ab.tick(delta)
	if dodge_t < 0.0 and stagger_t <= 0.0:
		var lb: bool = not main.autotest and Input.is_joy_button_pressed(0, JOY_BUTTON_LEFT_SHOULDER)
		for i in 8:
			if _just("ability_%d" % (i + 1)):
				var slot := i
				if lb and i < 4:
					slot = i + 4   # LB + Steuerkreuz = Plätze 5–8
					lb_combo = true
				var why: String = ab.use(slot)
				if why != "":
					main.float_text(position + Vector2(0, -44), why, Color(0.85, 0.85, 0.85), 12)
	exhausted_t = maxf(0.0, exhausted_t - delta)
	var mv := _move_input()
	var lock = main.nearest_enemy(position, 230.0)

	if stagger_t > 0.0:
		stagger_t -= delta
		blocking = false
		velocity = velocity.move_toward(Vector2.ZERO, 900.0 * delta)
	elif dodge_t >= 0.0:
		dodge_t += delta
		velocity = dodge_dir * (120.0 + 520.0 * (1.0 - dodge_t / DODGE_TIME)) * dash_mult
		if dodge_t >= DODGE_TIME:
			dodge_t = -1.0
			dash_mult = 1.0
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
			main.sfx("swing", 1.0 / weapon_speed())
			st -= 6.0
			st_delay = 0.5
			blocking = false
			if lock != null:
				facing = (lock.position - position).normalized()
			elif mv.length() > 0.1:
				facing = mv.normalized()
		if atk_t >= 0.0:
			atk_t += delta
			if not atk_hit_done and atk_t >= 0.12 / weapon_speed():
				atk_hit_done = true
				_do_hit()
			velocity = facing * 50.0 if atk_t < 0.15 else Vector2.ZERO
			if atk_t >= ATTACK_TIME / weapon_speed():
				atk_t = -1.0
		else:
			var spd := move_speed() * (0.45 if blocking else 1.0) * (0.6 if ab.spin_t > 0.0 else 1.0)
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
		var reach: float = weapon_stat("reach") + e.radius
		if to.length() > reach:
			continue
		if to.length() > e.radius + 6.0 and facing.dot(to.normalized()) < cos(weapon_stat("arc")):
			continue
		var dmg := attack_power() * randf_range(0.88, 1.12)
		var crit: bool = ab.next_crit_t > 0.0 or randf() < crit_chance()
		ab.next_crit_t = 0.0
		if crit:
			dmg *= 1.6
		if riposte_t > 0.0:
			dmg *= 2.0
			riposte_t = 0.0
			main.float_text(e.position + Vector2(0, -e.radius - 30), "KONTER!", Color(1, 0.85, 0.4), 18)
		if exhausted_t > 0.0:
			dmg *= 0.8
		var g: float = clamp(1.0 + (e.level - level) * 0.15, 0.3, 2.0)
		gain_skill(weapon_skill(), g)
		e.take_damage(dmg, self, crit)
		main.sfx("crit" if crit else "hit")
		if ab.poison_t > 0.0 and is_instance_valid(e) and e.hp > 0.0:
			e.add_dot(attack_power() * 0.25, 5.0, self)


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
			add_deed("paladin", 1)
			gain_skill("parade", 2.0)
			gain_skill("block", 0.5)
			riposte_t = 1.6
			st = minf(max_st, st + 12.0)
			perfect_flash = 0.4
			main.float_text(position + Vector2(0, -34), "PERFEKT!", Color(1, 0.85, 0.35), 20)
			main.sfx("perfect")
			return "perfect"
		var cost := dmg * 0.9 * (1.0 - minf(0.5, sk("block") * 0.01))
		if st >= cost:
			st -= cost
			st_delay = 0.7
			gain_skill("block", 1.0)
			main.float_text(position + Vector2(0, -30), "Geblockt", Color(0.8, 0.85, 0.95))
			main.sfx("block")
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
	d = ab.absorb(d * ab.damage_mult())
	if d <= 0.0:
		return
	hp -= d
	since_hurt = 0.0
	if main.view3d != null:
		main.view3d.add_shake(clampf(d / max_hp * 3.0, 0.08, 0.6))
	hurt_flash = 0.2
	main.sfx("hurt")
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
	amount *= ab.learn_mult()
	xp += amount
	while xp >= xp_needed():
		xp -= xp_needed()
		level += 1
		base_hp += 14.0
		max_st += 5.0
		strength += 2
		vitality += 2
		agility += 1
		recompute()
		hp = max_hp
		st = max_st
		cap_warned.clear()
		main.sfx("levelup")
		main.big_notice("STUFE %d" % level, "Leben, Ausdauer und Attribute steigen. Fertigkeits-Grenze jetzt %d." % skill_cap())
		main.log_msg("Du erreichst Stufe %d." % level, Color(1, 0.85, 0.4))


func gain_skill(id: String, amount: float) -> void:
	var s: Dictionary = skills[id]
	if s["lvl"] >= skill_cap():
		if not cap_warned.get(id, false):
			cap_warned[id] = true
			main.log_msg("%s ist an der Grenze (Stufe × 5). Steig eine Stufe auf!" % Data.SKILLS[id]["name"], Color(0.7, 0.7, 0.7))
		return
	s["xp"] += amount * float(Data.RACES[race]["skill_rate"]) * ab.learn_mult()
	while s["xp"] >= skill_need(s["lvl"]) and s["lvl"] < skill_cap():
		s["xp"] -= skill_need(s["lvl"])
		s["lvl"] += 1
		main.log_msg("Fertigkeit %s steigt auf %d." % [Data.SKILLS[id]["name"], s["lvl"]], Color(0.95, 0.82, 0.5))
		main.float_text(position + Vector2(0, -52), "%s +1" % Data.SKILLS[id]["name"], Color(0.95, 0.82, 0.5), 13)
	if s["lvl"] >= skill_cap():
		s["xp"] = 0.0


# ---------- Gegenstände, Inventar, Ausrüstung ----------
static func item_data(it) -> Dictionary:
	return Data.ITEMS.get(it["id"], {})


static func rarity_mult(it) -> float:
	return float(Data.RARITIES[int(it.get("rarity", 0))]["mult"])


# Wert eines Gegenstands inklusive Seltenheit (Tempo und Reichweite wachsen nicht mit)
static func item_stat(it, key: String) -> float:
	var d := item_data(it)
	var v: float = float(d.get(key, 0.0))
	if key in ["dmg", "def", "hp", "crit", "strength", "vitality", "agility"]:
		v *= rarity_mult(it)
	return v


static func item_name(it) -> String:
	var d := item_data(it)
	var n: String = d.get("name", it["id"])
	var r: int = int(it.get("rarity", 0))
	if r > 0 and d.get("type", "") in ["weapon", "head", "body", "trinket"]:
		n = "%s (%s)" % [n, Data.RARITIES[r]["name"]]
	return n


func weapon():
	return equipment["weapon"]


func weapon_skill() -> String:
	var w = weapon()
	if w == null:
		return "schwert"
	return item_data(w).get("skill", "schwert")


func weapon_stat(key: String) -> float:
	var w = weapon()
	if w == null:
		return {"dmg": 2.0, "speed": 1.0, "reach": 40.0, "arc": 1.0, "crit": 0.0}.get(key, 0.0)
	return item_stat(w, key)


func weapon_speed() -> float:
	return maxf(0.3, weapon_stat("speed"))


# Boni aus Ausrüstung neu berechnen
func recompute() -> void:
	var b := {"strength": 0, "vitality": 0, "agility": 0, "hp": 0.0, "def": 0.0, "speed": 0.0}
	for slot in Data.SLOTS:
		var it = equipment[slot]
		if it == null:
			continue
		b["strength"] += roundi(item_stat(it, "strength"))
		b["vitality"] += roundi(item_stat(it, "vitality"))
		b["agility"] += roundi(item_stat(it, "agility"))
		if slot != "weapon":
			b["hp"] += item_stat(it, "hp")
			b["def"] += item_stat(it, "def")
		b["speed"] += float(item_data(it).get("speed", 0.0)) if slot != "weapon" else 0.0
	bonus = b
	var old := max_hp
	max_hp = maxf(20.0, base_hp + float(b["hp"]) + float(Data.RACES[race]["hp"]))
	if old > 0.0:
		hp = clampf(hp * max_hp / old, 1.0, max_hp)


# Legt einen Gegenstand ins Inventar. Gibt false zurück, wenn kein Platz ist.
func add_item(id: String, rarity: int = 0, count: int = 1, announce: bool = true) -> bool:
	if id == "gold":
		gold += count
		if announce:
			main.float_text(position + Vector2(0, -40), "+%d Gold" % count, Color(1, 0.85, 0.3), 13)
		return true
	var d: Dictionary = Data.ITEMS.get(id, {})
	if d.is_empty():
		return false
	if d.get("stack", false):
		for it in inventory:
			if it["id"] == id:
				it["count"] += count
				if announce:
					_announce_item({"id": id, "rarity": rarity, "count": count})
				return true
	if inventory.size() >= Data.INVENTORY_SIZE:
		if announce:
			main.float_text(position + Vector2(0, -40), "Inventar voll!", Color(1, 0.5, 0.4), 13)
		return false
	inventory.append({"id": id, "rarity": rarity, "count": count})
	if announce:
		_announce_item(inventory[-1])
	return true


func _announce_item(it) -> void:
	var col: Color = Data.RARITIES[int(it["rarity"])]["color"]
	var txt := item_name(it) + ("  ×%d" % it["count"] if it["count"] > 1 else "")
	main.float_text(position + Vector2(0, -40), "+ " + txt, col, 13)
	if int(it["rarity"]) >= 3:
		main.log_msg("Beute: %s!" % item_name(it), col)
	if main.has_method("sfx"):
		main.sfx("pickup" if int(it["rarity"]) < 3 else "rare")


func can_equip(it) -> String:
	var d := item_data(it)
	var req: int = int(d.get("req", 0))
	if req > str_total():
		return "Zu schwer: braucht Stärke %d (du hast %d)." % [req, str_total()]
	return ""


# Ausrüsten oder benutzen (Index im Inventar). Gibt eine Meldung zurück.
func use_inventory(i: int) -> String:
	if i < 0 or i >= inventory.size():
		return ""
	var it: Dictionary = inventory[i]
	var d := item_data(it)
	var t: String = d.get("type", "")
	if t == "potion":
		return use_potion(i)
	if not t in Data.SLOTS:
		return "%s kann man nicht ausrüsten." % d.get("name", "")
	var why := can_equip(it)
	if why != "":
		return why
	var old = equipment[t]
	equipment[t] = it
	inventory.remove_at(i)
	if old != null:
		inventory.insert(i, old)
	recompute()
	return "%s ausgerüstet." % item_name(it)


func unequip(slot: String) -> String:
	var it = equipment[slot]
	if it == null:
		return ""
	if inventory.size() >= Data.INVENTORY_SIZE:
		return "Inventar voll."
	inventory.append(it)
	equipment[slot] = null
	recompute()
	return "%s abgelegt." % item_name(it)


func use_potion(i: int = -1) -> String:
	if potion_cd > 0.0 or downed:
		return ""
	if i < 0:
		for want in ["heiltrank", "grosser_heiltrank"]:
			for k in inventory.size():
				if inventory[k]["id"] == want:
					i = k
					break
			if i >= 0:
				break
	if i < 0:
		main.float_text(position + Vector2(0, -40), "Kein Heiltrank!", Color(1, 0.5, 0.4), 13)
		return "Kein Heiltrank."
	var it: Dictionary = inventory[i]
	var eff: String = item_data(it).get("effect", "")
	if eff != "":
		potion_cd = 1.0
		it["count"] -= 1
		if it["count"] <= 0:
			inventory.remove_at(i)
		if eff == "kraft":
			ab.kraft_t = 60.0
			main.float_text(position + Vector2(0, -40), "Kraft!", Color(1, 0.7, 0.2), 15)
		elif eff == "gift":
			ab.poison_t = 30.0
			main.float_text(position + Vector2(0, -40), "Klinge vergiftet", Color(0.5, 1.0, 0.4), 15)
		main.sfx("potion")
		return "%s benutzt." % item_data(it).get("name", "")
	var heal: float = max_hp * float(item_data(it).get("heal", 0.3))
	hp = minf(max_hp, hp + heal)
	potion_cd = 1.0
	it["count"] -= 1
	if it["count"] <= 0:
		inventory.remove_at(i)
	main.float_text(position + Vector2(0, -40), "+%d LP" % heal, Color(0.4, 1.0, 0.5), 15)
	if main.has_method("sfx"):
		main.sfx("potion")
	return "Heiltrank getrunken."


func potion_count() -> int:
	return count_item("heiltrank") + count_item("grosser_heiltrank")


func count_item(id: String) -> int:
	var n := 0
	for it in inventory:
		if it["id"] == id:
			n += int(it["count"])
	return n


func has_items(need: Dictionary) -> bool:
	for id in need:
		if count_item(id) < int(need[id]):
			return false
	return true


func remove_items(need: Dictionary) -> void:
	for id in need:
		var left: int = int(need[id])
		for k in range(inventory.size() - 1, -1, -1):
			if left <= 0:
				break
			var it: Dictionary = inventory[k]
			if it["id"] != id:
				continue
			var take: int = mini(left, int(it["count"]))
			it["count"] = int(it["count"]) - take
			left -= take
			if int(it["count"]) <= 0:
				inventory.remove_at(k)


# ---------- Berufe ----------
func prof_level(id: String) -> int:
	return int(profs.get(id, {}).get("lvl", 1))


func prof_need(lvl: int) -> float:
	return 8.0 + lvl * 4.0


func gain_prof(id: String, amount: float) -> void:
	if not profs.has(id):
		profs[id] = {"lvl": 1, "xp": 0.0}
	var pr: Dictionary = profs[id]
	pr["xp"] = float(pr["xp"]) + amount * ab.learn_mult()
	while float(pr["xp"]) >= prof_need(int(pr["lvl"])):
		pr["xp"] = float(pr["xp"]) - prof_need(int(pr["lvl"]))
		pr["lvl"] = int(pr["lvl"]) + 1
		var pn: String = Data.PROFESSIONS[id]["name"]
		main.log_msg("Beruf %s steigt auf %d." % [pn, pr["lvl"]], Color(0.6, 0.9, 0.7))
		main.float_text(position + Vector2(0, -60), "%s +1" % pn, Color(0.6, 0.9, 0.7), 13)
		var abid: String = Data.PROFESSIONS[id]["ability"]
		if int(pr["lvl"]) == int(Data.PROF_ABILITIES[abid]["lvl"]):
			main.big_notice("BERUFS-FÄHIGKEIT", "%s: %s liegt jetzt auf Platz 4." % [pn, Data.PROF_ABILITIES[abid]["name"]])
			prof_slot = abid
			main.sfx("levelup")


# Fähigkeit auf Platz 4: gewählte, sonst die erste freigeschaltete
func prof_ability() -> String:
	if prof_slot != "" and Data.PROF_ABILITIES.has(prof_slot):
		var a: Dictionary = Data.PROF_ABILITIES[prof_slot]
		if prof_level(a["prof"]) >= int(a["lvl"]):
			return prof_slot
	for pid in Data.PROF_ORDER:
		var abid: String = Data.PROFESSIONS[pid]["ability"]
		if prof_level(pid) >= int(Data.PROF_ABILITIES[abid]["lvl"]):
			return abid
	return ""


# Rasse beim Erstellen festlegen (Startpaket)
func apply_race(r: String) -> void:
	race = r
	var rd: Dictionary = Data.RACES[r]
	var b: Dictionary = rd["bonus"]
	strength += int(b.get("strength", 0))
	vitality += int(b.get("vitality", 0))
	agility += int(b.get("agility", 0))
	var sk_start: Dictionary = rd["skills"]
	for id in sk_start:
		skills[id]["lvl"] = int(sk_start[id])
	recompute()
	hp = max_hp


# ---------- Pfade ----------
func path_rank(id: String) -> int:
	return int(paths.get(id, {}).get("rank", 0))


func path_points(id: String) -> int:
	return int(paths.get(id, {}).get("pts", 0))


func add_deed(id: String, amount: int) -> void:
	if not Data.PATHS.has(id):
		return
	if not paths.has(id):
		paths[id] = {"pts": 0, "rank": 0}
	var pd: Dictionary = paths[id]
	pd["pts"] = int(pd["pts"]) + amount
	var ranks: Array = Data.PATHS[id]["ranks"]
	while int(pd["rank"]) < ranks.size() and int(pd["pts"]) >= int(ranks[int(pd["rank"])]):
		pd["rank"] = int(pd["rank"]) + 1
		var pname: String = Data.PATHS[id]["name"]
		var ab_id: String = Data.PATHS[id]["abilities"][int(pd["rank"]) - 1]
		var ab_name: String = Data.PATH_ABILITIES[ab_id]["name"]
		if int(pd["rank"]) == 1:
			main.big_notice("PFAD BETRETEN: " + pname.to_upper(), "Neue Fähigkeit: %s. Öffne die Pfade mit P, um sie auf die Leiste zu legen." % ab_name)
			# automatisch auf einen freien Platz legen
			var free := path_slots.find("")
			if free >= 0:
				path_slots[free] = ab_id
		else:
			main.big_notice("%s RANG %d" % [pname.to_upper(), int(pd["rank"])], "Neue Fähigkeit: %s." % ab_name)
		main.log_msg("Pfad %s: Rang %d. Neue Fähigkeit: %s." % [pname, int(pd["rank"]), ab_name], Color(0.8, 0.65, 1.0))
		if main.has_method("sfx"):
			main.sfx("levelup")


# Titel aus der Kombination der zwei stärksten Pfade
func title() -> String:
	var known := []
	for id in Data.PATH_ORDER:
		if path_rank(id) > 0:
			known.append(id)
	if known.is_empty():
		return "Wiedergeborener"
	known.sort_custom(func(a, b): return path_points(a) > path_points(b))
	if known.size() == 1:
		return Data.PATHS[known[0]]["name"]
	var pair := [known[0], known[1]]
	pair.sort()
	return Data.PATH_TITLES.get("%s+%s" % [pair[0], pair[1]], Data.PATHS[known[0]]["name"])


func sprite_name() -> String:
	return Data.RACES[race]["sprite"]


func look_key() -> String:
	return HeroLook.key(race, look)


func look_texture() -> Texture2D:
	if LpcLook.available():
		return LpcLook.still(race, look, LpcLook.equip_opts(equipment))
	return HeroLook.texture(race, look)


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
