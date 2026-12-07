# Aktive Fähigkeiten des Helden (Tasten 1–4 / Steuerkreuz).
# Platz 1+2: Fähigkeiten der angelegten Waffe (Stufe 1 und 10 der Waffen-Fertigkeit)
# Platz 3: Rassen-Fähigkeit · Platz 4: Beruf (kommt später)
# Platz 5–8: frei belegbar mit Fähigkeiten aus erlernten Pfaden (Fenster „Pfade“, Taste P)
extends RefCounted

const Data = preload("res://scripts/data.gd")
const Projectile = preload("res://scripts/projectile.gd")
const Vfx = preload("res://scripts/vfx.gd")

var p            # der Held
var cd := {}     # Fähigkeit -> verbleibende Abklingzeit
var stone_t := 0.0     # Steinhaut
var hidden_t := 0.0    # Mondschritt: unsichtbar
var poison_t := 0.0    # Giftklinge aktiv
var next_crit_t := 0.0 # Schattenschritt: nächster Treffer kritisch
var spin_t := 0.0      # Wirbelwind läuft
var spin_tick := 0.0
var cur_id := ""     # Fähigkeit, die gerade ausgelöst wird (für die Effekt-Farbe)
var flash := {}        # Fähigkeit -> kurzer Lichtblitz in der Leiste
var rage_t := 0.0      # Blutrausch
var leech_t := 0.0     # Unbändig
var shield := 0.0      # Heiliger Schild (Lebenspunkte, die abgefangen werden)
var shield_t := 0.0
var consecrate_t := 0.0   # Weihe
var consecrate_pos := Vector2.ZERO
var consecrate_tick := 0.0
var study_t := 0.0
var marks := []        # Todesmarken: [Gegner, Restzeit, gesammelter Schaden]
var runes := []        # Runenfallen: [Position, Restzeit]
var storm := []        # Runensturm: [Position, Verzögerung]
var kraft_t := 0.0     # Krafttrank
var segen_t := 0.0     # Segen eines Schreins
var sharp_t := 0.0     # Schärfen
var regen_t := 0.0     # Kräuter kauen
var regen_rate := 0.0
var clouds := []       # Giftwolken: [Position, Restzeit, Takt]


func _init(player) -> void:
	p = player


static func info(id: String) -> Dictionary:
	if Data.ABILITIES.has(id):
		return Data.ABILITIES[id]
	if Data.PROF_ABILITIES.has(id):
		return Data.PROF_ABILITIES[id]
	return Data.PATH_ABILITIES.get(id, {})


# Die 8 Plätze: Fähigkeits-ID oder "" (leer)
func slots() -> Array:
	var w: Array = Data.WEAPON_ABILITIES.get(p.weapon_skill(), ["", ""])
	var out := [w[0], w[1], Data.RACE_ABILITY.get(p.race, ""), p.prof_ability()]
	out.append_array(p.path_slots)
	return out


func unlocked(id: String) -> bool:
	if id == "":
		return false
	var a := info(id)
	if a.has("path"):
		return p.path_rank(a["path"]) >= int(a["rank"])
	if a.has("prof"):
		return p.prof_level(a["prof"]) >= int(a["lvl"])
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
	_tick_paths(delta)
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
		if slot == 3:
			return "Platz 4: Berufs-Fähigkeit ab Berufsstufe 5 (Kräuterkunde, Alchemie, Schmiedekunst)."
		if slot >= 4:
			return "Platz %d ist frei. Belege ihn im Pfade-Fenster (P)." % (slot + 1)
		return "Keine Fähigkeit."
	var a := info(id)
	if not unlocked(id):
		if a.has("path"):
			return "%s: braucht %s Rang %d." % [a["name"], Data.PATHS[a["path"]]["name"], a["rank"]]
		return "%s: braucht %s Stufe %d." % [a["name"], Data.SKILLS[p.weapon_skill()]["name"], a["req"]]
	if cooldown(id) > 0.0:
		return "%s lädt noch (%d s)." % [a["name"], ceili(cooldown(id))]
	if p.st < float(a["cost"]):
		return "Zu wenig Ausdauer."
	if p.downed or p.stagger_t > 0.0:
		return "Gerade nicht möglich."
	cur_id = id
	var ok := call("_do_" + id) as bool
	if not ok:
		return ""
	if p.main.view3d != null:
		p.main.view3d.vfx.cast(id, p)
	p.st -= float(a["cost"])
	p.st_delay = 0.6
	cd[id] = float(a["cd"])
	flash[id] = 0.3
	if int(a["req"]) > 0:
		p.gain_skill(p.weapon_skill(), 0.6)
	if a.has("path"):
		p.add_deed(a["path"], 1)   # Pfade wachsen auch durch Benutzen
	p.main.float_text(p.position + Vector2(0, -58), a["name"], Color(1, 0.88, 0.55), 15)
	if p.main.has_method("sfx"):
		p.main.sfx("ability")
	return ""


# ---------- Hilfen ----------
func _dmg(mult: float) -> float:
	return p.attack_power() * mult * randf_range(0.9, 1.1)


# Angriffskraft-Faktor (Blutrausch)
func power_mult() -> float:
	var m := 1.0
	if rage_t > 0.0:
		m *= 1.4
	if kraft_t > 0.0:
		m *= 1.25
	if segen_t > 0.0:
		m *= 1.15
	if sharp_t > 0.0:
		m *= 1.2
	return m


func crit_bonus() -> float:
	return 0.1 if sharp_t > 0.0 else 0.0


# Wird aufgerufen, wenn der Held einem Gegner Schaden zufügt
func on_dealt(e, amount: float) -> void:
	if leech_t > 0.0:
		p.hp = minf(p.max_hp, p.hp + amount * 0.2)
	for m in marks:
		if m[0] == e:
			m[2] = float(m[2]) + amount


# Erfahrungs- und Fertigkeits-Faktor (Studie)
func learn_mult() -> float:
	return 1.5 if study_t > 0.0 else 1.0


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
			if mult > 0.0:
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


func _fx(kind: String, a: Vector2, b: Vector2, r: float, id: String = "") -> void:
	if p.main.view3d != null:
		p.main.view3d.ability_fx(kind, a, b, r, Vfx.col_of(id if id != "" else cur_id))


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
	var m := 1.0
	if stone_t > 0.0:
		m *= 0.4
	if rage_t > 0.0:
		m *= 1.2
	return m


# Heiliger Schild fängt Schaden ab; gibt den Rest zurück
func absorb(d: float) -> float:
	if shield_t <= 0.0 or shield <= 0.0:
		return d
	var taken := minf(shield, d)
	shield -= taken
	if shield <= 0.0:
		shield_t = 0.0
	return d - taken


# ---------- Pfade: laufende Effekte ----------
func _tick_paths(delta: float) -> void:
	kraft_t = maxf(0.0, kraft_t - delta)
	if segen_t > 0.0:
		segen_t = maxf(0.0, segen_t - delta)
		p.hp = minf(p.max_hp, p.hp + p.max_hp * 0.006 * delta)
	sharp_t = maxf(0.0, sharp_t - delta)
	if regen_t > 0.0:
		regen_t -= delta
		p.hp = minf(p.max_hp, p.hp + regen_rate * delta)
	for i in range(clouds.size() - 1, -1, -1):
		var cl: Array = clouds[i]
		cl[1] = float(cl[1]) - delta
		cl[2] = float(cl[2]) - delta
		if float(cl[2]) <= 0.0:
			cl[2] = 1.0
			for e in p.main.enemies_near(cl[0], 120.0):
				if e.hp > 0.0 and e.position.distance_to(cl[0]) < 80.0 + e.radius:
					e.add_dot(p.attack_power() * 0.35, 4.0, p)
					if e.target == null:
						e.aggro(p, false)
		if float(cl[1]) <= 0.0:
			clouds.remove_at(i)
	rage_t = maxf(0.0, rage_t - delta)
	leech_t = maxf(0.0, leech_t - delta)
	shield_t = maxf(0.0, shield_t - delta)
	study_t = maxf(0.0, study_t - delta)
	if consecrate_t > 0.0:
		consecrate_t -= delta
		consecrate_tick -= delta
		if consecrate_tick <= 0.0:
			consecrate_tick = 0.5
			_hit_circle(consecrate_pos, 110.0, Data.PATH_ABILITIES["weihe"]["mult"], 0.0)
			if p.position.distance_to(consecrate_pos) < 110.0:
				p.hp = minf(p.max_hp, p.hp + p.max_hp * 0.02)
	for i in range(marks.size() - 1, -1, -1):
		var m: Array = marks[i]
		m[1] = float(m[1]) - delta
		if float(m[1]) <= 0.0:
			var e = m[0]
			if is_instance_valid(e) and e.hp > 0.0:
				var d := _dmg(Data.PATH_ABILITIES["todesmarke"]["mult"]) + float(m[2]) * 0.6
				e.take_damage(d, p, true)
				_fx("puff", e.position, e.position, 30.0, "todesmarke")
			marks.remove_at(i)
	for i in range(runes.size() - 1, -1, -1):
		var r: Array = runes[i]
		r[1] = float(r[1]) - delta
		var trig := false
		for e in p.main.enemies_near(r[0], 60.0):
			if e.hp > 0.0 and e.position.distance_to(r[0]) < 40.0 + e.radius:
				trig = true
				break
		if trig:
			_hit_circle(r[0], 80.0, Data.PATH_ABILITIES["runenfalle"]["mult"], 0.5)
			_fx("circle", r[0], r[0], 80.0, "runenfalle")
			runes.remove_at(i)
		elif float(r[1]) <= 0.0:
			runes.remove_at(i)
	for i in range(storm.size() - 1, -1, -1):
		var st: Array = storm[i]
		st[1] = float(st[1]) - delta
		if float(st[1]) <= 0.0:
			_hit_circle(st[0], 60.0, Data.PATH_ABILITIES["runensturm"]["mult"], 0.0)
			_fx("circle", st[0], st[0], 60.0, "runensturm")
			storm.remove_at(i)


# ---------- Berufs-Fähigkeiten ----------
func _do_kraeuterkauen() -> bool:
	if p.count_item("heilkraut") < 1:
		p.main.float_text(p.position + Vector2(0, -40), "Kein Heilkraut dabei", Color(0.8, 0.8, 0.8))
		return false
	p.remove_items({"heilkraut": 1})
	regen_t = 6.0
	regen_rate = p.max_hp * 0.3 / 6.0
	return true


func _do_giftflasche() -> bool:
	var e = p.main.nearest_enemy(p.position, 320.0)
	var at: Vector2 = e.position if e != null else p.position + p.facing * 140.0
	clouds.append([at, 5.0, 0.0])
	_fx("circle", at, at, 80.0)
	return true


func _do_schaerfen() -> bool:
	sharp_t = 30.0
	return true


# ---------- Pfad-Fähigkeiten ----------
func _do_blutrausch() -> bool:
	rage_t = 10.0
	return true


func _do_kriegsschrei() -> bool:
	_hit_circle(p.position, 140.0, 0.0, 1.5)
	_fx("puff", p.position, p.position, 140.0)
	if p.main.view3d != null:
		p.main.view3d.add_shake(0.25)
	return true


func _do_unbaendig() -> bool:
	leech_t = 8.0
	return true


func _do_heiliger_schild() -> bool:
	shield = p.max_hp * 0.3
	shield_t = 8.0
	return true


func _do_lichtschlag() -> bool:
	var dir := _aim()
	var center: Vector2 = p.position + dir * 34.0
	_hit_circle(center, p.weapon_stat("reach") * 0.8, Data.PATH_ABILITIES["lichtschlag"]["mult"], 0.0)
	p.hp = minf(p.max_hp, p.hp + p.max_hp * 0.1)
	_fx("circle", center, center, p.weapon_stat("reach") * 0.8)
	return true


func _do_weihe() -> bool:
	consecrate_t = 5.0
	consecrate_pos = p.position
	consecrate_tick = 0.0
	return true


func _do_hinterhalt() -> bool:
	var e = p.main.nearest_enemy(p.position, p.weapon_stat("reach") + 50.0)
	if e == null:
		p.main.float_text(p.position + Vector2(0, -40), "Kein Ziel in Reichweite", Color(0.8, 0.8, 0.8))
		return false
	p.facing = (e.position - p.position).normalized()
	# von hinten = der Gegner schaut von dir weg
	var behind: bool = e.face.dot(p.position - e.position) < 0.0
	_hit(e, Data.PATH_ABILITIES["hinterhalt"]["mult"] * (2.15 if behind else 1.0))
	if behind:
		p.main.float_text(p.position + Vector2(0, -70), "Von hinten!", Color(0.8, 0.6, 1.0), 14)
	return true


func _do_rauchbombe() -> bool:
	for e in p.main.enemies_near(p.position, 200.0):
		if e.position.distance_to(p.position) < 160.0 + e.radius:
			if e.target == p:
				e._lose_target()
			if not e.legendary:
				e.stun(1.0)
	hidden_t = 1.5
	p.main.release_all_tokens(p)
	_fx("circle", p.position, p.position, 160.0)
	return true


func _do_todesmarke() -> bool:
	var e = p.main.nearest_enemy(p.position, 300.0)
	if e == null:
		p.main.float_text(p.position + Vector2(0, -40), "Kein Ziel in der Nähe", Color(0.8, 0.8, 0.8))
		return false
	marks.append([e, 4.0, 0.0])
	return true


func _do_runenfalle() -> bool:
	runes.append([p.position, 20.0])
	if runes.size() > 3:
		runes.pop_front()
	return true


func _do_runenbann() -> bool:
	_hit_circle(p.position, 120.0, 0.0, 2.0)
	_fx("circle", p.position, p.position, 120.0)
	return true


func _do_runensturm() -> bool:
	for i in 5:
		var off := Vector2.RIGHT.rotated(randf() * TAU) * randf_range(40.0, 170.0)
		storm.append([p.position + off, 0.3 * (i + 1)])
	return true


func _do_schwachstelle() -> bool:
	var e = p.main.nearest_enemy(p.position, 320.0)
	if e == null:
		p.main.float_text(p.position + Vector2(0, -40), "Kein Ziel in der Nähe", Color(0.8, 0.8, 0.8))
		return false
	e.vuln_t = 10.0
	p.main.float_text(e.position + Vector2(0, -e.radius - 30), "Schwachstelle!", Color(0.6, 0.85, 1.0), 14)
	return true


func _do_studie() -> bool:
	study_t = 30.0
	return true


func _do_erkenntnis() -> bool:
	for k in cd.keys():
		if k != "erkenntnis":
			cd[k] = 0.0
	return true
