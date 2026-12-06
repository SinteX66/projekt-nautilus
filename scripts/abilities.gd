# Aktive Fähigkeiten des Helden (Tasten 1–4 / Steuerkreuz).
# Platz 1+2: Fähigkeiten der angelegten Waffe (Stufe 1 und 10 der Waffen-Fertigkeit)
# Platz 3: Rassen-Fähigkeit · Platz 4: Beruf (kommt später)
extends RefCounted

const Data = preload("res://scripts/data.gd")
const Projectile = preload("res://scripts/projectile.gd")

var p            # der Held
var cd := {}     # Fähigkeit -> verbleibende Abklingzeit
var stone_t := 0.0     # Steinhaut
var hidden_t := 0.0    # Mondschritt: unsichtbar
var poison_t := 0.0    # Giftklinge aktiv
var next_crit_t := 0.0 # Schattenschritt: nächster Treffer kritisch
var spin_t := 0.0      # Wirbelwind läuft
var spin_tick := 0.0
var flash := {}        # Fähigkeit -> kurzer Lichtblitz in der Leiste


func _init(player) -> void:
	p = player


# Die 4 Plätze: Fähigkeits-ID oder "" (leer)
func slots() -> Array:
	var w: Array = Data.WEAPON_ABILITIES.get(p.weapon_skill(), ["", ""])
	return [w[0], w[1], Data.RACE_ABILITY.get(p.race, ""), ""]


func unlocked(id: String) -> bool:
	if id == "":
		return false
	var a: Dictionary = Data.ABILITIES[id]
	if int(a["req"]) <= 0:
		return true
	return p.sk(p.weapon_skill()) >= int(a["req"])


func cooldown(id: String) -> float:
	return float(cd.get(id, 0.0))


func tick(delta: float) -> void:
	for k in cd.keys():
		cd[k] = maxf(0.0, float(cd[k]) - delta)
	for k in flash.keys():
		flash[k] = maxf(0.0, float(flash[k]) - delta)
	stone_t = maxf(0.0, stone_t - delta)
	hidden_t = maxf(0.0, hidden_t - delta)
	poison_t = maxf(0.0, poison_t - delta)
	next_crit_t = maxf(0.0, next_crit_t - delta)
	if spin_t > 0.0:
		spin_t -= delta
		spin_tick -= delta
		if spin_tick <= 0.0:
			spin_tick = 0.4
			_hit_circle(p.position, p.weapon_stat("reach") + 14.0, Data.ABILITIES["wirbelwind"]["mult"], 0.0)


# Gibt eine Meldung zurück, warum es nicht geht ("" = benutzt)
func use(slot: int) -> String:
	var id: String = slots()[slot]
	if id == "":
		return "Platz %d ist noch leer." % (slot + 1) if slot == 3 else "Keine Fähigkeit."
	var a: Dictionary = Data.ABILITIES[id]
	if not unlocked(id):
		return "%s: braucht %s Stufe %d." % [a["name"], Data.SKILLS[p.weapon_skill()]["name"], a["req"]]
	if cooldown(id) > 0.0:
		return "%s lädt noch (%d s)." % [a["name"], ceili(cooldown(id))]
	if p.st < float(a["cost"]):
		return "Zu wenig Ausdauer."
	if p.downed or p.stagger_t > 0.0:
		return "Gerade nicht möglich."
	var ok := call("_do_" + id) as bool
	if not ok:
		return ""
	p.st -= float(a["cost"])
	p.st_delay = 0.6
	cd[id] = float(a["cd"])
	flash[id] = 0.3
	if int(a["req"]) > 0:
		p.gain_skill(p.weapon_skill(), 0.6)
	p.main.float_text(p.position + Vector2(0, -58), a["name"], Color(1, 0.88, 0.55), 15)
	if p.main.has_method("sfx"):
		p.main.sfx("ability")
	return ""


# ---------- Hilfen ----------
func _dmg(mult: float) -> float:
	return p.attack_power() * mult * randf_range(0.9, 1.1)


func _crit() -> bool:
	if next_crit_t > 0.0:
		next_crit_t = 0.0
		return true
	return randf() < p.crit_chance()


func _hit(e, mult: float) -> void:
	if e.hp <= 0.0:
		return
	var c := _crit()
	var d := _dmg(mult) * (1.6 if c else 1.0)
	e.take_damage(d, p, c)
	if poison_t > 0.0 and is_instance_valid(e) and e.hp > 0.0:
		e.add_dot(p.attack_power() * 0.25, 5.0, p)


func _hit_circle(center: Vector2, r: float, mult: float, stun: float) -> int:
	var n := 0
	for e in p.main.enemies_near(center, r + 60.0):
		if e.hp > 0.0 and e.position.distance_to(center) <= r + e.radius:
			_hit(e, mult)
			if stun > 0.0 and is_instance_valid(e) and e.hp > 0.0 and not e.legendary:
				e.stun(stun)
			n += 1
	return n


func _hit_line(a: Vector2, b: Vector2, width: float, mult: float, push: float) -> int:
	var n := 0
	var seg := b - a
	for e in p.main.enemies_near((a + b) * 0.5, seg.length() * 0.5 + 60.0):
		if e.hp <= 0.0:
			continue
		var t := clampf((e.position - a).dot(seg) / maxf(1.0, seg.length_squared()), 0.0, 1.0)
		if e.position.distance_to(a + seg * t) <= width + e.radius:
			_hit(e, mult)
			if push > 0.0 and is_instance_valid(e) and not e.legendary:
				e.kb = seg.normalized() * push
			n += 1
	return n


func _aim() -> Vector2:
	var lock = p.main.nearest_enemy(p.position, 260.0)
	if lock != null:
		p.facing = (lock.position - p.position).normalized()
	return p.facing


func _fx(kind: String, a: Vector2, b: Vector2, r: float) -> void:
	if p.main.view3d != null:
		p.main.view3d.ability_fx(kind, a, b, r)


# ---------- Waffen ----------
func _do_wirbelhieb() -> bool:
	var r: float = p.weapon_stat("reach") + 16.0
	_hit_circle(p.position, r, Data.ABILITIES["wirbelhieb"]["mult"], 0.0)
	_fx("circle", p.position, p.position, r)
	return true


func _do_durchbohren() -> bool:
	var dir := _aim()
	var start: Vector2 = p.position
	var end: Vector2 = start + dir * 170.0
	_hit_line(start, end, 26.0, Data.ABILITIES["durchbohren"]["mult"], 0.0)
	# vorwärts stürmen (wie eine Rolle, kurz unverwundbar)
	p.dodge_dir = dir
	p.dodge_t = 0.0
	p.dash_mult = 1.5
	p.collision_mask = 1
	_fx("line", start, end, 26.0)
	return true


func _do_spalter() -> bool:
	var dir := _aim()
	var center: Vector2 = p.position + dir * (p.weapon_stat("reach") * 0.6)
	var n := 0
	for e in p.main.enemies_near(center, 120.0):
		if e.hp > 0.0 and e.position.distance_to(center) <= p.weapon_stat("reach") * 0.7 + e.radius:
			_hit(e, Data.ABILITIES["spalter"]["mult"])
			if is_instance_valid(e) and e.hp > 0.0 and not e.legendary:
				e.stun(1.2)
			n += 1
			break   # nur ein Ziel
	_fx("circle", center, center, 26.0)
	return true


func _do_blutende_wunde() -> bool:
	var dir := _aim()
	var center: Vector2 = p.position + dir * 30.0
	for e in p.main.enemies_near(center, 140.0):
		if e.hp > 0.0 and e.position.distance_to(center) <= p.weapon_stat("reach") + e.radius:
			_hit(e, Data.ABILITIES["blutende_wunde"]["mult"])
			if is_instance_valid(e) and e.hp > 0.0:
				e.add_dot(p.attack_power() * 0.4, 6.0, p)
	_fx("cone", p.position, p.position + dir, p.weapon_stat("reach") + 10.0)
	return true


func _do_schattenschritt() -> bool:
	var e = p.main.nearest_enemy(p.position, 280.0)
	if e == null:
		p.main.float_text(p.position + Vector2(0, -40), "Kein Ziel in der Nähe", Color(0.8, 0.8, 0.8))
		return false
	var behind: Vector2 = e.position + (e.position - p.position).normalized() * (e.radius + 22.0)
	if p.main.world.blocked(behind):
		behind = e.position - (e.position - p.position).normalized() * (e.radius + 22.0)
	_fx("puff", p.position, p.position, 20.0)
	p.position = behind
	p.facing = (e.position - p.position).normalized()
	next_crit_t = 3.0
	_fx("puff", behind, behind, 20.0)
	return true


func _do_giftklinge() -> bool:
	poison_t = 8.0
	return true


func _do_sturmstoss() -> bool:
	var dir := _aim()
	var end: Vector2 = p.position + dir * p.weapon_stat("reach") * 1.7
	_hit_line(p.position, end, 18.0, Data.ABILITIES["sturmstoss"]["mult"], 420.0)
	_fx("line", p.position, end, 18.0)
	return true


func _do_wurfspeer() -> bool:
	var dir := _aim()
	var pr := Projectile.new()
	pr.setup(p.main, p, p.position + dir * 20.0, dir * 720.0, _dmg(Data.ABILITIES["wurfspeer"]["mult"]))
	pr.friendly = true
	pr.life = 0.9
	p.main.effects.add_child(pr)
	return true


func _do_erdbeben() -> bool:
	var dir := _aim()
	var center: Vector2 = p.position + dir * 40.0
	_hit_circle(center, 110.0, Data.ABILITIES["erdbeben"]["mult"], 1.0)
	_fx("circle", center, center, 110.0)
	if p.main.view3d != null:
		p.main.view3d.add_shake(0.4)
	return true


func _do_wirbelwind() -> bool:
	spin_t = 2.0
	spin_tick = 0.0
	return true


# ---------- Rassen ----------
func _do_zweiter_atem() -> bool:
	var heal: float = p.max_hp * 0.25
	p.hp = minf(p.max_hp, p.hp + heal)
	p.st = p.max_st
	p.main.float_text(p.position + Vector2(0, -40), "+%d LP" % heal, Color(0.4, 1.0, 0.5), 15)
	return true


func _do_mondschritt() -> bool:
	var mv: Vector2 = p._move_input()
	p.dodge_dir = mv.normalized() if mv.length() > 0.1 else p.facing
	p.dodge_t = 0.0
	p.dash_mult = 1.7
	p.collision_mask = 1
	hidden_t = 3.0
	p.main.release_all_tokens(p)
	for e in p.main.get_tree().get_nodes_in_group("enemies"):
		if e.target == p:
			e._lose_target()
	_fx("puff", p.position, p.position, 26.0)
	return true


func _do_steinhaut() -> bool:
	stone_t = 6.0
	return true


# Schaden, den der Held einsteckt, wird hiermit verändert
func damage_mult() -> float:
	return 0.4 if stone_t > 0.0 else 1.0
