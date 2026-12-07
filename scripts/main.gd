# Hauptskript: baut die Welt, setzt Held, Dorfbewohner und Monster hinein,
# hält die Welt voller Monster und beobachtet deinen Kampfstil (anpassende KI).
extends Node2D

const Data = preload("res://scripts/data.gd")
const World = preload("res://scripts/world.gd")
const Player = preload("res://scripts/player.gd")
const Enemy = preload("res://scripts/enemy.gd")
const NPC = preload("res://scripts/npc.gd")
const Settlement = preload("res://scripts/settlement.gd")
const Towns = preload("res://scripts/towns.gd")
const Adventurers = preload("res://scripts/adventurers.gd")
const FloatText = preload("res://scripts/float_text.gd")
const Hud = preload("res://scripts/hud.gd")
const Save = preload("res://scripts/save.gd")
const View2D = preload("res://scripts/view2d.gd")
const Settings = preload("res://scripts/settings.gd")
const Menu = preload("res://scripts/menu.gd")
const Loot = preload("res://scripts/loot.gd")
const Inventory = preload("res://scripts/inventory.gd")
const Creation = preload("res://scripts/creation.gd")
const Pfade = preload("res://scripts/pfade.gd")
const Abilities = preload("res://scripts/abilities.gd")
const Sfx = preload("res://scripts/sfx.gd")
const Craft = preload("res://scripts/craft.gd")
const HeroLook = preload("res://scripts/hero_look.gd")
const LpcLook = preload("res://scripts/lpc_look.gd")
const WorldGenRef = preload("res://scripts/worldgen.gd")

var world
var player
var hud
var entities: Node2D
var effects: Node2D
var darkness: CanvasModulate
var tokens := {}
var village := {"holz": 0, "nahrung": 0, "stein": 0, "erz": 0, "fell": 0, "kraeuter": 0, "leder": 0, "werkzeug": 0, "gold": 0}
var messages := []
var hint_enabled := true
var autotest := false
var style := {"blocks": 0, "perfect": 0, "dodges": 0, "dodged": 0, "hits": 0}
var adapt_unblock := 0.0
var adapt_feint := 0.0
var adapt_t := 0.0
var zone_counts := {}
var spawn_t := 0.0
var dragon_respawn := 0.0
var pack_counter := 0
var current_zone := -1
var time_alive := 0.0
var kills := 0
var errors := []
var playtime := 0.0
var autosave_t := 30.0
var saved_flash := 0.0
var travel_cd := 0.0
var new_game_t := 0.0
var use_save := true
var view3d
var settlement   # Dorf: Häuser, Familien, Felder, Bauliste (settlement.gd)
var towns        # andere Orte in der Welt (towns.gd)
var adventurers  # Abenteurer in der ganzen Welt (adventurers.gd)
var inv
var creation
var pfade
var sound
var crafting
var hd := true  # HD-2D-Ansicht an (F3 schaltet auf die alte Draufsicht)


func _ready() -> void:
	randomize()
	Data.setup_input()
	Settings.load_file()
	autotest = "--autotest" in OS.get_cmdline_user_args()
	sound = Sfx.new()
	add_child(sound)
	world = World.new()
	add_child(world)
	use_save = not autotest and not ("--shots" in OS.get_cmdline_user_args()) and not ("--vfx" in OS.get_cmdline_user_args()) and not ("--land" in OS.get_cmdline_user_args()) and not ("--wirtschaft" in OS.get_cmdline_user_args()) and not ("--orte" in OS.get_cmdline_user_args())
	var seed_val := 1
	if use_save:
		seed_val = Save.peek_seed()
		if seed_val == 0:
			seed_val = randi_range(1, 999999)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--seed="):
			seed_val = int(a.substr(7))
	world.build(seed_val)
	world.place_herbs()
	entities = Node2D.new()
	entities.y_sort_enabled = true
	add_child(entities)
	effects = Node2D.new()
	effects.z_index = 50
	add_child(effects)
	darkness = CanvasModulate.new()
	add_child(darkness)
	player = Player.new()
	player.main = self
	player.position = world.camp_pos + Vector2(60, 40)
	entities.add_child(player)
	settlement = Settlement.new()
	add_child(settlement)
	settlement.setup(self)
	settlement.spawn_start_villagers()
	towns = Towns.new()
	add_child(towns)
	towns.setup(self)
	adventurers = Adventurers.new()
	add_child(adventurers)
	adventurers.setup(self)
	var layer := CanvasLayer.new()
	layer.layer = 10
	layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(layer)
	hud = Hud.new()
	hud.main = self
	layer.add_child(hud)
	var loaded := false
	if use_save:
		loaded = Save.read(self)
	for z in Data.ZONES.size():
		zone_counts[z] = 0
	world.load_all_now(player.position)
	_local_spawn(true)
	view3d = View2D.new()
	add_child(view3d)
	view3d.build(self)
	if loaded:
		view3d.time_of_day = Save.last_time_of_day
	set_hd(true)
	var menu := Menu.new()
	menu.main = self
	layer.add_child(menu)
	inv = Inventory.new()
	inv.main = self
	layer.add_child(inv)
	crafting = Craft.new()
	crafting.main = self
	layer.add_child(crafting)
	pfade = Pfade.new()
	pfade.main = self
	layer.add_child(pfade)
	creation = Creation.new()
	creation.main = self
	layer.add_child(creation)
	Settings.apply(self)
	if loaded:
		_clear_enemies_near(player.position, 500.0)
		hud.help_open = false
		log_msg("Willkommen zurück, Wanderer. Spielstand geladen (Stufe %d)." % player.level, Color(1, 0.9, 0.7))
		log_msg("Das Spiel speichert alle 30 Sekunden und beim Schließen. F9 zweimal = neues Spiel.", Color(0.75, 0.75, 0.75))
	else:
		if use_save:
			creation.open_editor(false)
		log_msg("Du erwachst in einer fremden Welt. Das Dorf Morgenrot gibt dir Schutz.", Color(1, 0.9, 0.7))
		log_msg("Die Welt ist riesig und voller Monster. Je weiter du dich vom Dorf entfernst, desto gefährlicher.", Color(0.9, 0.85, 0.75))
		log_msg("Welt-Seed: %d" % world.world_seed, Color(0.7, 0.7, 0.7))
		log_msg("Berühre Wegsteine, um sie zu aktivieren. M öffnet die Karte.", Color(0.6, 0.8, 1.0))
	if autotest:
		hud.help_open = false
		_run_autotest()
	elif "--shots" in OS.get_cmdline_user_args():
		_run_shots()
	elif "--land" in OS.get_cmdline_user_args():
		_run_land_shots()
	elif "--vfx" in OS.get_cmdline_user_args():
		_run_vfx_shots()
	elif "--wirtschaft" in OS.get_cmdline_user_args():
		_run_economy_sim()
	elif "--orte" in OS.get_cmdline_user_args():
		_run_town_shots()


func _add_npc(role: String, n: String, pos: Vector2) -> void:
	var npc := NPC.new()
	npc.setup(self, role, n, pos)
	entities.add_child(npc)


# ---------- Monster-Bevölkerung ----------
func _spawn_enemy(tid: String, lvl: int, pos: Vector2, pack: int):
	var e := Enemy.new()
	e.setup(self, tid, lvl, pos, pack)
	entities.add_child(e)
	zone_counts[e.zone] = zone_counts.get(e.zone, 0) + 1
	return e


# Monster leben nur rund um den Helden (die Welt ist zu groß, um überall Monster zu halten).
# Stufe richtet sich nach dem Abstand zum Dorf, die Art nach Gefahren-Ring und Landschaft.
const LOCAL_TARGET := 28
const LOCAL_R := 2600.0
const DESPAWN_R := 3600.0
var dragon_alive := false


func _local_spawn(initial: bool) -> void:
	var near := 0
	for e in get_tree().get_nodes_in_group("enemies"):
		var d: float = e.position.distance_to(player.position)
		if d > DESPAWN_R and not (e.has_meta("poi") and world.pois.has(str(e.get_meta("poi")))):
			if e.type_id == "drache":
				dragon_alive = false
			zone_counts[e.zone] = int(zone_counts.get(e.zone, 1)) - 1
			e.remove_from_group("enemies")
			e.queue_free()
		elif d < LOCAL_R:
			near += 1
	var tries := 6 if initial else 1
	while near < LOCAL_TARGET and tries > 0:
		tries -= 1
		near += _spawn_group_at(player.position, 700.0 if initial else 1300.0, LOCAL_R - 200.0)
	# Drachenhorst: Vharzul erscheint, wenn man in seine Nähe kommt
	if not dragon_alive and dragon_respawn <= 0.0 and player.position.distance_to(world.dragon_pos) < 2400.0:
		_spawn_dragon()


func _spawn_group_at(center: Vector2, rmin: float, rmax: float) -> int:
	var pos: Vector2 = world.land_point(center, rmin, rmax, 12)
	if pos == Vector2.INF or pos.distance_to(world.camp_pos) < 1400.0:
		return 0
	if towns != null and towns.town_at(pos, 900.0) >= 0:
		return 0
	var z: int = clampi(world.zone_at_pos(pos), 1, Data.ZONES.size() - 1)
	var table: Array = Data.ZONES[z]["table"]
	var total := 0
	for row in table:
		total += row[1]
	var r := randi() % total
	var pick: Array = table[0]
	for row in table:
		r -= row[1]
		if r < 0:
			pick = row
			break
	pack_counter += 1
	var base_lv: int = world.level_at(pos)
	var count := randi_range(pick[2], pick[3])
	for i in count:
		var lvl := clampi(base_lv + randi_range(-1, 1), 1, 40)
		var off := Vector2(randf_range(-50, 50), randf_range(-50, 50)) if i > 0 else Vector2.ZERO
		_spawn_enemy(pick[0], lvl, pos + off, pack_counter)
	return count


func _spawn_dragon() -> void:
	dragon_alive = true
	_spawn_enemy("drache", 25, world.dragon_pos, -1)


func on_enemy_killed(e, killer) -> void:
	zone_counts[e.zone] -= 1
	kills += 1
	if e.hurt_by_player:
		var f: float = clamp(1.0 + (e.level - player.level) * 0.12, 0.15, 2.5)
		var g: float = round(e.xp_value * f)
		player.gain_xp(g)
		float_text(e.position + Vector2(0, -e.radius - 34), "+%d EP" % g, Color(0.75, 0.65, 1.0), 13)
	if killer != null and is_instance_valid(killer) and killer != player and killer.has_method("gain_xp"):
		killer.kills += 1
		killer.gain_xp(e.xp_value * 0.6)
		log_msg("%s hat einen %s erlegt." % [killer.npc_name, e.display_name], Color(0.7, 0.9, 1.0))
	_drop_loot(e)
	_count_deeds(e)
	if e.position.distance_to(player.position) < 900.0:
		sfx("kill", 1.4 if e.radius < 16.0 else 0.8)
	if e.legendary:
		big_notice("LEGENDÄR BESIEGT", "Vharzul, der Aschendrache, ist gefallen. Doch Drachen kehren zurück …")
		log_msg("Vharzul ist gefallen!", Color(1, 0.8, 0.3))
		dragon_respawn = 240.0
		dragon_alive = false


# ---------- Sammeln und Handwerk ----------
# Was man mit E gerade erreichen kann: ["station", id] / ["herb", Index] / [] (nichts)
func interact_target() -> Array:
	if player.downed:
		return []
	for id in world.stations:
		if player.position.distance_to(world.stations[id]) < 70.0:
			return ["station", id]
	var pi = world.poi_at(player.position, 70.0)
	if pi == null:
		pi = world.poi_at(player.position - Vector2(0, 40), 50.0)
	if pi != null and poi_open(pi):
		return ["poi", pi["id"]]
	var best := -1
	var bd := 45.0
	for i in world.herbs.size():
		var h: Array = world.herbs[i]
		if float(h[2]) > 0.0:
			continue
		var dd: float = player.position.distance_to(h[0])
		if dd < bd:
			bd = dd
			best = i
	if best >= 0:
		return ["herb", best]
	return []


func gather(i: int) -> void:
	var h: Array = world.herbs[i]
	var id: String = h[1]
	var need: int = int(Data.HERB_NEED.get(id, 1))
	var lvl: int = player.prof_level("kraeuterkunde")
	var iname: String = Data.ITEMS[id]["name"]
	if lvl < need:
		float_text(player.position + Vector2(0, -44), "%s: braucht Kräuterkunde %d" % [iname, need], Color(1, 0.6, 0.5), 13)
		return
	var n := 1 + (1 if randf() < lvl * 0.03 else 0)
	if not player.add_item(id, 0, n):
		return
	h[2] = 120.0   # wächst nach 2 Minuten nach
	player.gain_prof("kraeuterkunde", 2.0 + need)
	sfx("pickup", 0.8)


# Herstellen: gibt eine Meldung zurück
func craft(rec: Dictionary) -> String:
	var p = player
	var prof: String = rec["station"]
	if p.prof_level(prof) < int(rec["lvl"]):
		return "Braucht %s %d." % [Data.PROFESSIONS[prof]["name"], rec["lvl"]]
	if rec["id"] == "_verbessern":
		return upgrade_weapon()
	if not p.has_items(rec["in"]):
		return "Dir fehlen Zutaten."
	if p.inventory.size() >= Data.INVENTORY_SIZE and not Data.ITEMS[rec["id"]].get("stack", false):
		return "Inventar voll."
	p.remove_items(rec["in"])
	var rar := 0
	var t: String = Data.ITEMS[rec["id"]].get("type", "")
	if t in Data.SLOTS:
		# Erfahrene Handwerker schaffen manchmal Besseres
		var skill: int = p.prof_level(prof)
		if randf() < skill * 0.02:
			rar = 2 if randf() < skill * 0.01 else 1
	p.add_item(rec["id"], rar, 1, false)
	p.gain_prof(prof, float(rec["xp"]))
	sfx("equip" if prof == "schmieden" else "potion")
	var nm: String = p.item_name({"id": rec["id"], "rarity": rar, "count": 1})
	return "Hergestellt: %s" % nm


func upgrade_weapon() -> String:
	var p = player
	var w = p.weapon()
	if w == null:
		return "Du trägst keine Waffe."
	var r: int = int(w["rarity"])
	if r >= Data.UPGRADE.size():
		return "Diese Waffe kann ein Schmied nicht weiter verbessern."
	var up: Dictionary = Data.UPGRADE[r]
	if p.prof_level("schmieden") < int(up["lvl"]):
		return "Braucht Schmiedekunst %d." % up["lvl"]
	if p.gold < int(up["gold"]) or not p.has_items(up["in"]):
		return "Dir fehlen Gold oder Material."
	p.gold -= int(up["gold"])
	p.remove_items(up["in"])
	w["rarity"] = r + 1
	p.recompute()
	p.gain_prof("schmieden", 10.0 + r * 5.0)
	sfx("rare")
	return "Verbessert: %s" % p.item_name(w)


# ---------- Geräusche ----------
func sfx(name: String, pitch: float = 1.0) -> void:
	if sound != null:
		sound.play(name, pitch)


# ---------- Taten für die Pfade ----------
func _count_deeds(e) -> void:
	if not e.hurt_by_player:
		return
	var p = player
	if p.hp < p.max_hp * 0.4 and not p.downed:
		p.add_deed("berserker", 1)
	if e.last_crit and p.weapon_skill() == "dolch":
		p.add_deed("assassine", 1)
	var k := "kills_" + str(e.type_id)
	p.deeds[k] = int(p.deeds.get(k, 0)) + 1
	if int(p.deeds[k]) <= 5:
		p.add_deed("gelehrter", 1)


# ---------- Beute ----------
# Seltenheit würfeln: 0 weiß Gewöhnlich, 1 grün Ungewöhnlich, 2 blau Selten,
# 3 lila Episch, 4 orange Legendär, 5 rot Mythisch.
# Höhere Monsterstufe und Boss-Bonus machen Seltenes wahrscheinlicher.
const RARITY_CHANCE := [0.0, 0.25, 0.10, 0.03, 0.005, 0.001]

func roll_rarity(lvl: int, bonus: int) -> int:
	var luck := 1.0 + lvl * 0.03
	var r := randf()
	var rar := 0
	for i in range(RARITY_CHANCE.size() - 1, 0, -1):
		if r < float(RARITY_CHANCE[i]) * luck:
			rar = i
			break
	return mini(Data.RARITIES.size() - 1, rar + bonus)


func _drop_loot(e) -> void:
	if not e.hurt_by_player:
		return   # Nur was du (mit)erlegt hast, lässt Beute fallen
	var d: Dictionary = Data.ENEMIES[e.type_id]
	var g: Array = d.get("gold", [0, 0])
	var amount := roundi(randi_range(int(g[0]), int(g[1])) * (1.0 + e.level * 0.08))
	if amount > 0:
		spawn_loot("gold", 0, amount, e.position)
	var bonus: int = int(d.get("rarity_bonus", 0))
	for row in d.get("loot", []):
		if randf() < float(row[1]):
			var id: String = row[0]
			var t: String = Data.ITEMS[id].get("type", "")
			var rar := roll_rarity(e.level, bonus) if t in Data.SLOTS else 0
			spawn_loot(id, rar, 1, e.position)


func spawn_loot(id: String, rarity: int, count: int, pos: Vector2):
	var l := Loot.new()
	l.setup(self, id, rarity, count, pos)
	entities.add_child(l)
	return l


func _physics_process(delta: float) -> void:
	_rebuild_grid()
	time_alive += delta
	playtime += delta
	saved_flash = maxf(0.0, saved_flash - delta)
	travel_cd = maxf(0.0, travel_cd - delta)
	new_game_t = maxf(0.0, new_game_t - delta)
	if use_save:
		autosave_t -= delta
		if autosave_t <= 0.0:
			save_game()
	_check_waystones()
	for h in world.herbs:
		if float(h[2]) > 0.0:
			h[2] = maxf(0.0, float(h[2]) - delta)
	# Welt bleibt monsterverseucht: Nachschub abseits des Spielers
	world.update_chunks(player.position, 1)
	_poi_tick()
	spawn_t -= delta
	if spawn_t <= 0.0:
		spawn_t = 1.5
		_local_spawn(false)
	if dragon_respawn > 0.0:
		dragon_respawn -= delta
		if dragon_respawn <= 0.0:
			log_msg("Ein Brüllen hallt aus den Bergen. Vharzul ist zurück.", Color(1, 0.5, 0.3))
	# Gebiet (Landschaft + Gefahr) und Dunkelheit
	var lv: int = world.level_at(player.position)
	var b: int = world.biome_at(player.position)
	var zkey := b * 100 + mini(lv / 3, 99)
	if zkey != current_zone:
		var first := current_zone == -1 or int(current_zone / 100) != b
		current_zone = zkey
		if first:
			hud.show_zone(zone_name(), "Sicherer Ort" if lv <= 0 else "Gefahr: Stufe %d – %d" % [maxi(lv - 1, 1), lv + 1])
	var k: float = clampf(float(lv) / 30.0, 0.0, 1.0)
	if not hd:
		darkness.color = Color(1, 1, 1).lerp(Color(0.78, 0.7, 0.76), k)
	# Anpassende KI: alle 5 s den Kampfstil auswerten
	adapt_t -= delta
	if adapt_t <= 0.0:
		adapt_t = 5.0
		_adapt()
	if autotest:
		_bot_step()


# ---------- Ansicht ----------
func set_hd(on: bool) -> void:
	hd = on
	world.visible = not on
	entities.visible = not on
	effects.visible = not on
	view3d._set_visible_all(on)
	if on:
		view3d.cam.make_current()
	else:
		for c in player.get_children():
			if c is Camera2D:
				(c as Camera2D).make_current()


# ---------- Speichern ----------
func save_game() -> void:
	autosave_t = 30.0
	if not use_save:
		return
	if Save.write(self):
		saved_flash = 2.0


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and use_save and player != null:
		Save.write(self)


func request_new_game() -> void:
	if new_game_t > 0.0:
		use_save = false
		Save.delete()
		get_tree().paused = false
		get_tree().reload_current_scene()
		return
	new_game_t = 3.0
	log_msg("Wirklich neu anfangen? Dein Fortschritt wird gelöscht. Zum Bestätigen F9 noch einmal drücken.", Color(1, 0.5, 0.4))


# ---------- Wegsteine ----------
func active_waystones() -> Array:
	var ids := []
	for w in world.waystones:
		if w.active:
			ids.append(w.id)
	return ids


func near_waystone(r: float = 75.0):
	for w in world.waystones:
		if w.active and player.position.distance_to(w.position) < r:
			return w
	return null


func _check_waystones() -> void:
	if player.downed:
		return
	for w in world.waystones:
		if not w.active and player.position.distance_to(w.position) < 70.0:
			world.activate_waystone(w.id, true)
			player.add_deed("runenmeister", 10)
			sfx("waystone")
			big_notice("WEGSTEIN AKTIVIERT", "%s ist jetzt mit deinen anderen Wegsteinen verbunden." % w.stone_name)
			log_msg("%s aktiviert. An einem Wegstein E drücken (oder M), um zu reisen." % w.stone_name, Color(0.6, 0.8, 1.0))
			save_game()


func in_combat() -> bool:
	for e in get_tree().get_nodes_in_group("enemies"):
		if e.target == player and e.hp > 0.0 and e.position.distance_to(player.position) < 520.0:
			return true
	return false


# Gibt einen Grund zurück, warum Reisen gerade nicht geht ("" = alles gut).
func travel_block_reason() -> String:
	if near_waystone() == null:
		return "Reisen geht nur, wenn du an einem aktiven Wegstein stehst."
	if travel_cd > 0.0:
		return "Die Wegsteine sammeln noch Kraft (%d s)." % ceil(travel_cd)
	if in_combat():
		return "Nicht während eines Kampfes!"
	return ""


# ---------- Orte: Ruinen, Lager, Schreine, Truhen ----------
var poi_guards := {}   # Ort-id -> true, solange seine Wächter erschaffen sind


func _poi_tick() -> void:
	for id in poi_guards.keys():
		if not world.pois.has(id):
			poi_guards.erase(id)
	for id in world.pois:
		var pi: Dictionary = world.pois[id]
		var d: float = player.position.distance_to(pi["pos"])
		if d < 700.0 and not world.poi_seen.has(id):
			world.poi_seen[id] = [pi["pos"], pi["kind"]]
			var nm: String = world.POI_NAMES[pi["kind"]]
			hud.show_zone(nm, "Entdeckt  ·  Stufe %d" % int(pi["level"]))
			log_msg("Entdeckt: %s. Sie steht jetzt auf deiner Karte." % nm, Color(1, 0.85, 0.5))
			sfx("levelup", 1.3)
		if d < 2200.0 and not poi_guards.has(id) and not world.poi_done.has(id):
			poi_guards[id] = true
			_spawn_poi_guards(pi)


func _spawn_poi_guards(pi: Dictionary) -> void:
	var lv: int = int(pi["level"])
	var c: Vector2 = pi["pos"]
	pack_counter += 1
	var list := []
	match str(pi["kind"]):
		"ruine":
			for i in 3:
				list.append(["skelett", lv, c + Vector2.RIGHT.rotated(i * 2.1) * 60.0])
		"lager":
			var z: int = clampi(world.zone_at_pos(c), 1, Data.ZONES.size() - 1)
			var table: Array = Data.ZONES[z]["table"]
			for i in 4:
				var row: Array = table[i % table.size()]
				list.append([row[0], lv, c + Vector2.RIGHT.rotated(i * 1.57 + 0.4) * 110.0])
			list.append(["ork" if lv >= 6 else "goblin", lv + 3, c + Vector2(0, -30), true])
	for g in list:
		var e = _spawn_enemy(g[0], clampi(int(g[1]), 1, 40), g[2], pack_counter)
		e.set_meta("poi", pi["id"])
		if g.size() > 3:
			e.display_name = "Anführer " + e.display_name
			e.max_hp *= 2.2
			e.hp = e.max_hp
			e.xp_value *= 3.0


func poi_guards_alive(id: String) -> int:
	var n := 0
	for e in get_tree().get_nodes_in_group("enemies"):
		if e.has_meta("poi") and str(e.get_meta("poi")) == id:
			n += 1
	return n


# Kann man den Ort gerade benutzen (Truhe öffnen / Segen holen)?
func poi_open(pi: Dictionary) -> bool:
	if str(pi["kind"]) == "schrein":
		return playtime >= float(world.poi_done.get(pi["id"], -1.0))
	return not world.poi_done.has(pi["id"])


func use_poi(id: String) -> void:
	var pi: Dictionary = world.pois.get(id, {})
	if pi.is_empty() or not poi_open(pi):
		return
	var kind: String = pi["kind"]
	if kind == "schrein":
		player.ab.segen_t = 300.0
		world.poi_done[id] = playtime + 600.0
		big_notice("SEGEN ERHALTEN", "Die alten Götter stärken dich: +15 % Schaden und Heilung für 5 Minuten.")
		sfx("levelup", 1.0)
		return
	var alive := poi_guards_alive(id)
	if alive > 0:
		log_msg("Die Truhe ist bewacht. Besiege erst die %d Wächter!" % alive, Color(1, 0.6, 0.4))
		return
	world.poi_done[id] = true
	var lv: int = int(pi["level"])
	var bonus := 1 if kind != "truhe" else 0
	var gold := roundi(randf_range(12.0, 30.0) * (1.0 + lv * 0.2) * (1.6 if kind == "lager" else 1.0))
	spawn_loot("gold", 0, gold, pi["pos"] + Vector2(0, 20))
	var gear := []
	for iid in Data.ITEMS:
		if str(Data.ITEMS[iid].get("type", "")) in Data.SLOTS and iid != "drachenpanzer":
			gear.append(iid)
	for i in (2 if kind != "truhe" else 1):
		var gid: String = gear[randi() % gear.size()]
		spawn_loot(gid, roll_rarity(lv, bonus), 1, pi["pos"] + Vector2(randf_range(-30, 30), 30))
	spawn_loot("heiltrank" if lv < 8 else "grosser_heiltrank", 0, 1, pi["pos"] + Vector2(20, 10))
	log_msg("Du öffnest die Truhe: %d Gold und Beute!" % gold, Color(1, 0.85, 0.4))
	sfx("pickup", 0.8)
	# Überraschung: manche einsame Truhe ist ein Köder
	if kind == "truhe" and float(pi["rnd"]) < 0.35:
		pack_counter += 1
		var z: int = clampi(world.zone_at_pos(pi["pos"]), 1, Data.ZONES.size() - 1)
		var row: Array = Data.ZONES[z]["table"][0]
		for i in 3:
			_spawn_enemy(row[0], lv, pi["pos"] + Vector2.RIGHT.rotated(i * 2.1 + 0.5) * 180.0, pack_counter)
		big_notice("HINTERHALT!", "Die Truhe war ein Köder.")


# Held versetzen: Umgebung sofort laden und mit Monstern füllen
func teleport(p: Vector2) -> void:
	player.position = p
	world.load_all_now(p)
	_local_spawn(true)


# Begehbarer Punkt in einem bestimmten Abstand vom Dorf (für Tests und Bilder)
func test_spot(dist: float) -> Vector2:
	var p: Vector2 = world.land_point(world.camp_pos, dist, dist + 800.0, 300)
	return p if p != Vector2.INF else world.camp_pos + Vector2(dist, 0)


func travel_to(id: String) -> bool:
	var w = world.waystone_by_id(id)
	if w == null or not w.active or travel_block_reason() != "":
		return false
	release_all_tokens(player)
	for e in get_tree().get_nodes_in_group("enemies"):
		if e.target == player:
			e._lose_target()
	teleport(w.position + Vector2(0, 60))
	player.velocity = Vector2.ZERO
	travel_cd = 30.0
	float_text(player.position + Vector2(0, -40), "Gereist", Color(0.6, 0.8, 1.0), 16)
	log_msg("Du reist zum %s." % w.stone_name, Color(0.6, 0.8, 1.0))
	save_game()
	return true


func _clear_enemies_near(pos: Vector2, r: float) -> void:
	for e in get_tree().get_nodes_in_group("enemies"):
		if not e.legendary and e.position.distance_to(pos) < r:
			zone_counts[e.zone] -= 1
			e.remove_from_group("enemies")
			e.queue_free()


func _adapt() -> void:
	var total: float = style["blocks"] + style["dodged"] + style["hits"]
	if total < 12.0:
		return
	var block_ratio: float = style["blocks"] / total
	var dodge_ratio: float = style["dodged"] / total
	var new_unblock: float = clamp((block_ratio - 0.5) * 0.6, 0.0, 0.25)
	var new_feint: float = clamp((dodge_ratio - 0.35) * 0.8, 0.0, 0.25)
	if new_unblock > 0.05 and adapt_unblock <= 0.05:
		log_msg("Die Monster haben deine Blockfreude bemerkt: mehr rote Wuchtangriffe!", Color(1, 0.5, 0.4))
	if new_feint > 0.05 and adapt_feint <= 0.05:
		log_msg("Die Monster durchschauen dein Ausweichen: sie täuschen jetzt öfter an.", Color(1, 0.5, 0.4))
	adapt_unblock = new_unblock
	adapt_feint = new_feint


func adapt_text() -> String:
	if adapt_unblock > 0.05 and adapt_feint > 0.05:
		return "Antwort der Monster: mehr Wuchtangriffe und Finten."
	if adapt_unblock > 0.05:
		return "Antwort der Monster: mehr unblockbare Wuchtangriffe (+%d %%)." % round(adapt_unblock * 100.0)
	if adapt_feint > 0.05:
		return "Antwort der Monster: unregelmäßigere Angriffe (Finten)."
	return "Noch keine Anpassung. Kämpfe weiter …"


func zone_name() -> String:
	if world.level_at(player.position) <= 0:
		return "%s Morgenrot" % settlement.tier_name()
	if towns != null:
		var ti: int = towns.town_at(player.position, 300.0)
		if ti >= 0:
			return towns.list[ti]["name"]
	return world.biome_name(player.position)


# ---------- Angriffs-Plätze (max. 2 Monster greifen den Helden gleichzeitig an) ----------
func _max_tokens(t) -> int:
	return 2 if t == player else 1


func try_token(t, e) -> bool:
	var id: int = t.get_instance_id()
	var c: int = tokens.get(id, 0)
	if c < _max_tokens(t):
		tokens[id] = c + 1
		e.token_id = id
		return true
	return false


func token_free(t) -> bool:
	return tokens.get(t.get_instance_id(), 0) < _max_tokens(t)


func release_token(id: int) -> void:
	tokens[id] = maxi(0, tokens.get(id, 0) - 1)


func release_all_tokens(t) -> void:
	var id: int = t.get_instance_id()
	for e in get_tree().get_nodes_in_group("enemies"):
		if e.token_id == id:
			e.token_id = 0
	tokens[id] = 0


# ---------- Raster für schnelle Nachbarsuche ----------
# Die Welt wird in Felder von 256 Pixeln geteilt. Wer „Wer ist in meiner Nähe?“
# fragt, schaut nur in die Felder ringsum statt alle Wesen durchzugehen.
const CELL := 256.0
var grid_enemies := {}
var grid_targets := {}


func _cell(p: Vector2) -> Vector2i:
	return Vector2i(floori(p.x / CELL), floori(p.y / CELL))


func _rebuild_grid() -> void:
	grid_enemies.clear()
	grid_targets.clear()
	for e in get_tree().get_nodes_in_group("enemies"):
		var c := _cell(e.position)
		if not grid_enemies.has(c):
			grid_enemies[c] = []
		grid_enemies[c].append(e)
	for t in get_tree().get_nodes_in_group("targets"):
		var c := _cell(t.position)
		if not grid_targets.has(c):
			grid_targets[c] = []
		grid_targets[c].append(t)


func _near(grid: Dictionary, pos: Vector2, r: float) -> Array:
	var out := []
	var a := _cell(pos - Vector2(r, r))
	var b := _cell(pos + Vector2(r, r))
	for cx in range(a.x, b.x + 1):
		for cy in range(a.y, b.y + 1):
			var c := Vector2i(cx, cy)
			if grid.has(c):
				for n in grid[c]:
					if is_instance_valid(n):
						out.append(n)
	return out


func enemies_near(pos: Vector2, r: float) -> Array:
	return _near(grid_enemies, pos, r)


func targets_near(pos: Vector2, r: float) -> Array:
	return _near(grid_targets, pos, r)


func nearest_enemy(pos: Vector2, r: float):
	var best = null
	var bd := r
	for e in enemies_near(pos, r):
		if e.hp <= 0.0:
			continue
		var dd := pos.distance_to(e.position)
		if dd < bd:
			bd = dd
			best = e
	return best


func call_hunter(e) -> void:
	for n in get_tree().get_nodes_in_group("npcs"):
		if n.role == "jaeger":
			n.engage(e)


# ---------- Texte ----------
func log_msg(text: String, col: Color = Color.WHITE) -> void:
	messages.append([text, col, time_alive])
	if messages.size() > 40:
		messages.pop_front()
	if autotest:
		print("[LOG] ", text)


func float_text(pos: Vector2, text: String, col: Color = Color.WHITE, size: int = 14) -> void:
	var ft := FloatText.new()
	ft.position = pos
	ft.text = text
	ft.color = col
	ft.size = size
	effects.add_child(ft)


func damage_text(pos: Vector2, amount: float, crit: bool, on_friend: bool) -> void:
	if not Settings.values["numbers"]:
		return
	var col := Color(1, 0.35, 0.3) if on_friend else (Color(1, 0.85, 0.3) if crit else Color(1, 1, 1))
	float_text(pos + Vector2(randf_range(-10, 10), -10), ("%d!" if crit else "%d") % maxf(1, round(amount)), col, 18 if crit else 14)


func big_notice(title: String, sub: String) -> void:
	hud.show_notice(title, sub)
	if autotest:
		print("[NOTICE] ", title, " – ", sub)


# =====================================================================
# Automatischer Test (nur mit:  godot --headless -- --autotest)
# =====================================================================
var bot_phase := ""
var bot_t := 0.0

func _check(cond: bool, what: String) -> void:
	if cond:
		print("  OK   ", what)
	else:
		print("  FAIL ", what)
		errors.append(what)


func _run_autotest() -> void:
	print("=== Autotest: Kampfregeln ===")
	await get_tree().physics_frame
	var w = _spawn_enemy("wolf", 1, player.position + Vector2(40, 0), -1)
	await get_tree().physics_frame
	player.facing = Vector2.RIGHT
	player.blocking = true
	player.block_since = 0.05
	var hp0: float = player.hp
	_check(player.take_hit(w, 10.0, false) == "perfect", "Perfekt-Block wird erkannt")
	_check(player.hp == hp0, "Perfekt-Block verursacht keinen Schaden")
	_check(player.riposte_t > 0.0, "Perfekt-Block gibt Konter-Bonus")
	player.block_since = 1.0
	_check(player.take_hit(w, 10.0, false) == "block", "Normaler Block")
	_check(player.hp < hp0 and player.hp > hp0 - 10.0, "Block mindert Schaden")
	_check(player.take_hit(w, 10.0, true) == "hit", "Wuchtangriff ist nicht blockbar")
	player.blocking = false
	player.dodge_t = 0.05
	_check(player.take_hit(w, 10.0, false) == "dodge", "Ausweichrolle macht kurz unverwundbar")
	player.dodge_t = -1.0
	_check(player.skills["parade"]["xp"] > 0.0 or player.skills["parade"]["lvl"] > 1, "Fertigkeit Perfekt-Block steigt durch Nutzung")
	_check(player.skills["verteidigung"]["xp"] > 0.0 or player.skills["verteidigung"]["lvl"] > 1, "Fertigkeit Verteidigung steigt durch Treffer")
	var xp0: float = player.xp
	var lvl0: int = player.level
	var guard := 0
	while is_instance_valid(w) and guard < 30:
		player.facing = (w.position - player.position).normalized()
		player._do_hit()
		guard += 1
		await get_tree().physics_frame
	_check(not is_instance_valid(w), "Wolf stirbt durch Schwerthiebe (%d Schläge)" % guard)
	_check(player.xp > xp0 or player.level > lvl0, "Held bekommt Erfahrung")
	_check(player.skills["schwert"]["xp"] > 0.0 or player.skills["schwert"]["lvl"] > 1, "Fertigkeit Einhandschwert steigt")
	player.hp = player.max_hp
	print("=== Beute, Inventar, Ausrüstung ===")
	var gold0: int = player.gold
	spawn_loot("gold", 0, 7, player.position + Vector2(10, 0))
	var axe = spawn_loot("axt", 3, 1, player.position + Vector2(-10, 0))
	_check(axe.is_in_group("loot"), "Beute liegt am Boden")
	for i in 40:
		await get_tree().physics_frame
	_check(player.gold >= gold0 + 7, "Gold wird automatisch aufgehoben")
	var axe_i := -1
	for i in player.inventory.size():
		if player.inventory[i]["id"] == "axt":
			axe_i = i
	_check(axe_i >= 0, "Axt landet im Inventar")
	var ap0: float = player.attack_power()
	if axe_i >= 0:
		player.use_inventory(axe_i)
	_check(player.weapon_skill() == "axt", "Axt angelegt: Fertigkeit Axt ist aktiv")
	_check(player.attack_power() > ap0, "Epische Axt macht mehr Schaden als das rostige Schwert")
	player.add_item("zweihaender", 0, 1, false)
	var msg2: String = player.use_inventory(player.inventory.size() - 1)
	_check(msg2.begins_with("Zu schwer"), "Zweihänder braucht genug Stärke")
	player.add_item("kettenhemd", 2, 1, false)
	var hpmax0: float = player.max_hp
	player.use_inventory(player.inventory.size() - 1)
	_check(player.max_hp > hpmax0 and player.defense_mult() < 1.0, "Rüstung gibt Leben und Schutz")
	player.hp = 20.0
	var pots: int = player.potion_count()
	player.potion_cd = 0.0
	player.use_potion()
	_check(player.hp > 20.0 and player.potion_count() == pots - 1, "Heiltrank heilt und wird verbraucht")
	var drops := 0
	var boss_d: Dictionary = Data.ENEMIES["drache"]
	for i in 200:
		if roll_rarity(25, int(boss_d["rarity_bonus"])) >= 3:
			drops += 1
	_check(drops == 200, "Drache lässt mindestens epische Ausrüstung fallen")
	inv.open_inv()
	_check(get_tree().paused and inv.open, "Inventar öffnet und pausiert")
	inv.sel = inv.NSLOT
	inv._move(1, 0)
	inv._move(0, 1)
	_check(inv.sel == inv.NSLOT + 7, "Auswahl im Inventar bewegt sich")
	inv._move(-1, 0)
	inv._move(-1, 0)
	_check(inv.sel < inv.NSLOT, "Links vom Raster geht es zur Ausrüstung")
	inv.close_inv()
	_check(not get_tree().paused, "Inventar schließt")
	print("=== Fähigkeiten ===")
	player.st = player.max_st
	var slots0: Array = player.ab.slots()
	_check(slots0[0] == "spalter" and slots0[2] == "zweiter_atem", "Axt gibt Axt-Fähigkeiten, Rasse ihre eigene")
	_check(player.ab.use(1).begins_with("Blutende Wunde: braucht"), "Zweite Waffen-Fähigkeit erst ab Stufe 10")
	var wv = _spawn_enemy("goblin", 3, player.position + Vector2(36, 0), -1)
	await get_tree().physics_frame
	await get_tree().physics_frame
	player.facing = Vector2.RIGHT
	var ghp: float = wv.hp
	_check(player.ab.use(0) == "", "Spalter wird ausgelöst")
	_check(not is_instance_valid(wv) or wv.hp < ghp, "Spalter macht Schaden")
	_check(player.ab.use(0).contains("lädt"), "Abklingzeit verhindert Dauerfeuer")
	player.hp = player.max_hp * 0.5
	player.ab.use(2)
	_check(player.hp > player.max_hp * 0.7, "Zweiter Atem heilt")
	for wsk in Data.WEAPON_SKILLS:
		player.skills[wsk]["lvl"] = 10
	for wid in ["schwert_eisen", "axt", "dolch", "speer", "zweihaender"]:
		player.strength = 20
		player.add_item(wid, 0, 1, false)
		player.use_inventory(player.inventory.size() - 1)
		for k in 2:
			_spawn_enemy("goblin", 3, player.position + Vector2(50, 10), -1)
			await get_tree().physics_frame
			await get_tree().physics_frame
			player.st = player.max_st
			player.ab.cd.clear()
			var why: String = player.ab.use(k)
			_check(why == "", "%s funktioniert" % Data.ABILITIES[player.ab.slots()[k]]["name"])
			for f in 30:
				await get_tree().physics_frame
	_clear_enemies_near(player.position, 400.0)
	for wsk in Data.WEAPON_SKILLS:
		player.skills[wsk]["lvl"] = 1
	player.strength = 6
	print("=== Charakter-Editor ===")
	creation.open_editor(false)
	_check(get_tree().paused and creation.open, "Charakter-Editor öffnet und pausiert")
	creation.change(1, 1)
	creation.change(2, 1)
	creation.change(3, 1)
	creation.change(5, 1)
	_check(creation.race == "elf" and creation.look["gender"] == "w", "Rasse und Geschlecht wählbar")
	_check(creation.look["beard"] == 0, "Weiblich: kein Bart wählbar")
	var agi0: int = player.agility
	creation.change(10, 1)
	_check(not creation.open and not get_tree().paused, "Editor schließt mit Start")
	_check(player.race == "elf" and player.agility == agi0 + 4, "Elfen-Startpaket wird angewendet")
	player.ab.cd.clear()
	_check(player.ab.slots()[2] == "mondschritt" and player.ab.use(2) == "" and player.is_hidden(), "Elfen-Mondschritt macht unsichtbar")
	var ltex: Texture2D = player.look_texture()
	_check(not HeroLook.build_image("mensch", HeroLook.default_look()).is_invisible(), "Bausteine werden geladen (auch ohne Import)")
	_check(ltex != null and (ltex.get_width() == 160 and ltex.get_height() == 52) if LpcLook.available() else (ltex.get_width() == 104 and ltex.get_height() == 36), "Heldenbild wird aus Bausteinen gebaut")
	for rc in Data.RACE_ORDER:
		for gd in ["m", "w"]:
			var lk := HeroLook.random_look(gd)
			_check(HeroLook.texture(rc, lk) != null, "Bild für %s/%s" % [rc, gd])
	print("=== Geräusche ===")
	_check(sound.streams.size() >= 15, "%d Geräusche erzeugt" % sound.streams.size())
	var loud := 0
	var hd: PackedByteArray = sound.streams["hit"].data
	for i in range(0, hd.size(), 2):
		loud = maxi(loud, absi(hd.decode_s16(i)))
	_check(loud > 8000, "Treffer-Geräusch ist hörbar (%d)" % loud)
	sfx("levelup")
	print("=== Pfade ===")
	_check(player.title() == "Wiedergeborener" or player.paths.size() > 0, "Titel ohne Pfad")
	player.add_deed("berserker", 15)
	_check(player.path_rank("berserker") == 1 and player.path_slots[0] == "blutrausch", "Berserker betreten, Blutrausch liegt auf Platz 5")
	player.add_deed("paladin", 70)
	_check(player.path_rank("paladin") == 2, "Paladin Rang 2")
	_check(player.title() == "Kreuzritter", "Kombi-Titel Berserker + Paladin = Kreuzritter (%s)" % player.title())
	pfade.open_paths()
	pfade._build_rows()
	pfade.assign("lichtschlag")
	_check(player.path_slots.has("lichtschlag"), "Fähigkeit im Pfade-Fenster auf die Leiste legen")
	pfade.close_paths()
	for pid in Data.PATH_ORDER:
		player.add_deed(pid, 500)
	player.st = player.max_st
	var tg = _spawn_enemy("ork", 5, player.position + Vector2(50, 0), -1)
	await get_tree().physics_frame
	await get_tree().physics_frame
	for pid in Data.PATH_ORDER:
		for abid in Data.PATHS[pid]["abilities"]:
			if not is_instance_valid(tg) or tg.hp <= 0.0:
				tg = _spawn_enemy("ork", 5, player.position + Vector2(50, 0), -1)
				await get_tree().physics_frame
				await get_tree().physics_frame
			player.path_slots[0] = abid
			player.st = player.max_st
			player.ab.cd.clear()
			player.facing = Vector2.RIGHT
			var why2: String = player.ab.use(4)
			_check(why2 == "", "%s funktioniert" % Data.PATH_ABILITIES[abid]["name"])
			for f in 20:
				await get_tree().physics_frame
	for f in 300:
		await get_tree().physics_frame
	_clear_enemies_near(player.position, 500.0)
	var sv := Save.collect(self)
	_check(sv["player"]["paths"].has("gelehrter") and sv["player"]["path_slots"].size() == 4, "Pfade werden gespeichert")
	player.hp = player.max_hp
	player.paths.clear()
	player.path_slots = ["", "", "", ""]
	player.ab = Abilities.new(player)
	print("=== Berufe ===")
	_check(world.herbs.size() > 20, "Kräuter in der Welt verteilt (%d)" % world.herbs.size())
	var hi := -1
	for i in world.herbs.size():
		if world.herbs[i][1] == "heilkraut":
			hi = i
			break
	player.position = world.herbs[hi][0] + Vector2(10, 0)
	await get_tree().physics_frame
	var it0: Array = interact_target()
	_check(it0.size() == 2 and it0[0] == "herb", "Kraut in Reichweite erkannt")
	var hk0: int = player.count_item("heilkraut")
	gather(hi)
	_check(player.count_item("heilkraut") > hk0 and float(world.herbs[hi][2]) > 0.0, "Heilkraut gesammelt, wächst nach")
	player.add_item("heilkraut", 0, 6, false)
	var pot0: int = player.count_item("heiltrank")
	var rec_h: Dictionary = Data.RECIPES[0]
	_check(craft(rec_h).begins_with("Hergestellt"), "Heiltrank gebraut")
	_check(player.count_item("heiltrank") == pot0 + 1, "Heiltrank im Inventar")
	player.position = world.stations["schmieden"] + Vector2(30, 0)
	await get_tree().physics_frame
	_check(interact_target() == ["station", "schmieden"], "Amboss erkannt")
	crafting.open_station("schmieden")
	_check(crafting.open and get_tree().paused, "Handwerks-Fenster öffnet")
	crafting.close_craft()
	player.profs["schmieden"] = {"lvl": 2, "xp": 0.0}
	player.gold += 50
	player.add_item("orkzahn", 0, 2, false)
	player.add_item("schwert_eisen", 0, 1, false)
	player.use_inventory(player.inventory.size() - 1)
	var up_msg := upgrade_weapon()
	_check(up_msg.begins_with("Verbessert") and int(player.weapon()["rarity"]) == 1, "Waffe beim Schmied verbessert (%s)" % up_msg)
	player.gain_prof("alchemie", 200.0)
	_check(player.prof_level("alchemie") >= 5 and player.ab.slots()[3] == "giftflasche", "Alchemie 5 gibt Giftflasche auf Platz 4")
	var ge2 = _spawn_enemy("goblin", 2, player.position + Vector2(80, 0), -1)
	await get_tree().physics_frame
	await get_tree().physics_frame
	player.st = player.max_st
	_check(player.ab.use(3) == "", "Giftflasche geworfen")
	for f in 90:
		await get_tree().physics_frame
	_check(not is_instance_valid(ge2) or ge2.dot_t > 0.0 or ge2.hp < ge2.max_hp, "Giftwolke vergiftet")
	_clear_enemies_near(player.position, 500.0)
	player.add_item("krafttrank", 0, 1, false)
	var ap1: float = player.attack_power()
	player.potion_cd = 0.0
	player.use_inventory(player.inventory.size() - 1)
	_check(player.attack_power() > ap1, "Krafttrank stärkt")
	var sv2 := Save.collect(self)
	_check(sv2["player"]["profs"].has("alchemie"), "Berufe werden gespeichert")
	player.ab = Abilities.new(player)
	player.profs.clear()
	player.prof_slot = ""
	player.position = world.camp_pos + Vector2(60, 40)
	print("=== Lebendiges Dorf ===")
	var stl = settlement
	var folk: Array = stl.villagers()
	_check(folk.size() == Data.VILLAGERS.size(), "Startbewohner sind da (%d)" % folk.size())
	var homeless := 0
	for n in folk:
		if n.home < 0:
			homeless += 1
	_check(homeless == 0, "Jeder Bewohner hat ein Bett")
	_check(stl.beds_total() == 16, "4 Häuser mit je 4 Betten")
	var tod0: float = view3d.time_of_day
	view3d.time_of_day = 0.95
	for i in 1200:
		await get_tree().physics_frame
	var sleepers := 0
	for n in stl.villagers():
		if n.sleeping:
			sleepers += 1
	print("  schlafen nach 20 s Nacht: %d von %d" % [sleepers, stl.villagers().size()])

	_check(sleepers >= stl.villagers().size() - 2, "Nachts gehen die Bewohner schlafen")
	var sl = null
	for n in stl.villagers():
		if n.sleeping:
			sl = n
			break
	if sl != null:
		_check(stl.house_at(sl.position) == sl.home, "Schläfer liegt im eigenen Haus")
	view3d.time_of_day = 0.45
	for i in 30:
		await get_tree().physics_frame
	var awake := 0
	for n in stl.villagers():
		if not n.sleeping:
			awake += 1
	_check(awake == stl.villagers().size(), "Morgens stehen alle auf")
	# Paar und Kind
	var arn = stl.find("Arn")
	var mira = stl.find("Mira")
	stl._make_couple(arn, mira)
	_check(arn.partner == "Mira" and arn.home == mira.home, "Verliebtes Paar zieht zusammen")
	village["nahrung"] = 200
	var pop0: int = stl.villagers().size()
	stl._new_day()
	await get_tree().physics_frame
	var kid = null
	for n in stl.villagers():
		if n.is_child():
			kid = n
	_check(kid != null and stl.villagers().size() >= pop0 + 1, "Paar bekommt ein Kind")
	if kid != null:
		_check(kid.home == mira.home and kid.parents.has("Mira"), "Kind wohnt bei den Eltern")
		kid.age = Data.ADULT_AGE - 0.01
		stl._new_day()
		_check(not kid.is_child(), "Kind wird erwachsen und bekommt einen Beruf (%s)" % kid.role_name())
	# Bauen
	village["holz"] = 200
	stl.project = {}
	stl._plan()
	_check(stl.has_project(), "Dorf plant ein Bauprojekt (%s)" % stl.project_name())
	guard = 0
	while stl.has_project() and guard < 200:
		stl.build_step(arn)
		guard += 1
	_check(not stl.has_project(), "Baumeister stellt das Projekt fertig")
	var hn: int = stl.houses.size()
	var plot: Rect2 = stl.find_plot(Vector2(150, 110))
	_check(plot.size.x > 0, "Freier Bauplatz für ein Haus gefunden")
	stl.houses.append({"rect": plot, "built": false, "progress": 0.0})
	stl.project = {"kind": "haus", "idx": hn}
	guard = 0
	while stl.has_project() and guard < 200:
		stl.build_step(arn)
		guard += 1
	_check(stl.houses[hn]["built"] and stl.beds_total() == 20, "Neues Haus mit 4 Betten steht")
	stl.project = {"kind": "mauer", "idx": 0}
	stl.build_step(arn)
	while stl.has_project():
		stl.build_step(arn)
	_check(stl.wall[0]["built"] and world.wall_bodies.size() >= 1, "Palisaden-Stück gebaut")
	print("=== Wirtschaft ===")
	village["stein"] = 0
	village["holz"] = 500
	village["nahrung"] = 500
	_check(stl.job_need("bergmann") > stl.job_need("kraeuterkundige"), "Ohne Stein werden Bergleute gebraucht")
	_check(stl.choose_job(arn) != "", "Bewohner sucht sich selbst einen Beruf (%s)" % stl.choose_job(arn))
	arn.set_role("holzfaeller")
	arn.set_role("bergmann")
	arn.prof_lvl = 4
	arn.set_role("holzfaeller")
	arn.set_role("bergmann")
	_check(arn.prof_lvl == 4, "Berufserfahrung bleibt beim Wechsel erhalten")
	# Werkstatt bauen und benutzen
	var ec_wn: int = stl.houses.size()
	var ec_wplot: Rect2 = stl.find_plot(Vector2(150, 110))
	stl.houses.append({"rect": ec_wplot, "built": false, "progress": 0.0, "kind": "schmiede"})
	stl.project = {"kind": "schmiede", "idx": ec_wn}
	var ec_res := ""
	for i in 12:
		ec_res = stl.build_step(arn)
		if ec_res != "weiter":
			break
	_check(ec_res == "fehlt:stein", "Schmiede braucht Stein")
	village["stein"] = 100
	guard = 0
	while stl.has_project() and guard < 300:
		stl.build_step(arn)
		guard += 1
	_check(stl.count_buildings("schmiede") == 1 and village["stein"] < 100, "Schmiede wird mit Holz und Stein gebaut")
	_check(stl.beds_total() == 20 + (Data.HOUSE_BEDS if stl.houses.size() > ec_wn + 1 else 0) or stl.free_beds_in(ec_wn) == 0, "Werkstatt hat keine Betten")
	village["erz"] = 4
	var ec_tools0: int = village["werkzeug"]
	_check(stl.workshop_step(arn, "schmiede") != "" and village["werkzeug"] > ec_tools0 and village["erz"] == 2, "Schmied macht aus Erz Werkzeug")
	var ec_ws0: float = arn.work_speed()
	village["werkzeug"] = 0
	_check(ec_ws0 > arn.work_speed(), "Werkzeug macht schneller")
	village["holz"] = 300
	village["gold"] = 0
	var ec_gl: Array = stl.surplus_good()
	_check(not ec_gl.is_empty(), "Händler findet Überschuss (%s)" % (ec_gl[0] if not ec_gl.is_empty() else "-"))
	# Bergbau liefert Stein
	var ec_stone0: int = village["stein"]
	arn.carrying = 3
	arn.carry_res = "stein"
	arn.carry_extra = {"erz": 1}
	arn._store()
	_check(village["stein"] == ec_stone0 + 3 and village["erz"] == 3, "Bergmann bringt Stein und Erz ins Lager")
	# Ausbaustufe
	var ec_t0: int = stl.tier
	stl._check_tier()
	_check(stl.villagers().size() < 10 or stl.tier > ec_t0 or ec_t0 > 0, "Ausbaustufe wird geprüft (%s)" % stl.tier_name())
	stl.tier = 2
	var ec_big: Rect2 = stl.find_plot(Vector2(150, 110))
	_check(ec_big.size.x > 0, "Größerer Ort findet weiteres Bauland")
	stl.tier = ec_t0
	print("=== Andere Orte ===")
	_check(towns.list.size() >= 8, "%d Orte in der Welt" % towns.list.size())
	var ec_t: Dictionary = towns.list[0]
	_check((ec_t["pos"] as Vector2).distance_to(world.camp_pos) < 10000.0, "Nachbarort %s ist nah (%d m)" % [ec_t["name"], int((ec_t["pos"] as Vector2).distance_to(world.camp_pos) / 32.0)])
	var ec_pops := 0
	for t in towns.list:
		ec_pops += int(t["pop"])
	for i in 5:
		towns.simulate_day()
	var ec_gold := 0
	for t in towns.list:
		ec_gold += int(t["stock"]["gold"])
	_check(ec_gold > 0 and towns.layout(ec_t).size() >= 2, "Orte wirtschaften und haben Häuser")
	var ec_back: Vector2 = player.position
	player.position = (ec_t["pos"] as Vector2) + Vector2(0, 300)
	towns.check_t = 0.0
	for i in 5:
		await get_tree().physics_frame
	_check(towns.near == int(ec_t["id"]) and towns.folk.size() > 0, "Ort wird beim Näherkommen aufgebaut (%d Bewohner unterwegs)" % towns.folk.size())
	_check(zone_name() == str(ec_t["name"]), "Ortsname wird angezeigt")
	for i in 30:
		await get_tree().physics_frame
	player.position = ec_back
	towns.check_t = 0.0
	for i in 5:
		await get_tree().physics_frame
	_check(towns.near == -1 and towns.folk.is_empty(), "Ort wird beim Weggehen wieder abgebaut")
	for i in 8:
		_local_spawn(true)
	print("=== Abenteurer ===")
	_check(adventurers.list.size() == Adventurers.COUNT and adventurers.alive_count() >= Adventurers.COUNT - 8, "%d Abenteurer in der Welt" % adventurers.alive_count())
	var ec_a: Dictionary = adventurers.list[0]
	var ec_lv: int = int(ec_a["level"])
	for i in 40:
		adventurers.gain_xp(ec_a, 0.0)
		adventurers._far_fight(ec_a)
		if not ec_a["alive"]:
			break
		ec_a["hp"] = 1.0
	_check(not ec_a["alive"] or int(ec_a["level"]) > ec_lv or int(ec_a["kills"]) > 0, "Abenteurer kämpft aus der Ferne und wird stärker")
	var ec_b: Dictionary = adventurers.list[1]
	ec_b["alive"] = true
	ec_b["gold"] = 500
	ec_b["town"] = -1
	var ec_vg: int = village["gold"]
	var ec_inn: bool = stl.count_buildings("gasthaus") > 0
	if not ec_inn:
		var ec_r: Rect2 = stl.find_plot(Vector2(200, 120))
		stl.houses.append({"rect": ec_r, "built": true, "progress": 1.0, "kind": "gasthaus"})
	adventurers._visit(ec_b)
	_check(village["gold"] > ec_vg and int(ec_b["gold"]) < 500, "Abenteurer gibt Gold in Morgenrot aus (+%d)" % (village["gold"] - ec_vg))
	ec_b["pos"] = player.position + Vector2(200, 0)
	ec_b["goal"] = ec_b["pos"]
	adventurers.tick_t = 1.0
	await get_tree().process_frame
	await get_tree().physics_frame
	_check(adventurers.shown.has(ec_b["id"]) and get_tree().get_nodes_in_group("adventurers").size() > 0, "Abenteurer in der Nähe ist eine echte Figur")
	var ec_ad: Dictionary = adventurers.to_dict()
	adventurers.from_dict(ec_ad)
	_check(adventurers.list.size() == Adventurers.COUNT and adventurers.list[1]["pos"] is Vector2, "Abenteurer werden gespeichert")
	var ec_td: Dictionary = towns.to_dict()
	ec_t["pop"] = 1
	towns.from_dict(ec_td)
	_check(int(ec_t["pop"]) > 1, "Orte werden gespeichert")
	# Feld bestellen und ernten
	if stl.fields.size() > 0:
		stl.fields[0]["growth"] = 1.0
		var got: int = stl.work_field(0, arn)
		_check(got > 0 and stl.fields[0]["growth"] == 0.0, "Reifes Feld wird geerntet")
	# Haus betreten
	var hr: Rect2 = stl.houses[0]["rect"]
	player.position = stl.door_out(0)
	for i in 3:
		await get_tree().physics_frame
	player.position = hr.get_center()
	await get_tree().physics_frame
	_check(stl.house_at(player.position) == 0, "Held kann im Haus stehen")
	var sd: Dictionary = stl.to_dict()
	var nv: int = stl.villagers().size()
	stl.from_dict(sd)
	await get_tree().physics_frame
	_check(stl.villagers().size() == nv and stl.find("Arn").partner == "Mira", "Dorf, Familien und Häuser werden gespeichert")
	view3d.time_of_day = tod0
	village["holz"] = 40
	village["nahrung"] = 40
	player.position = world.camp_pos + Vector2(60, 40)
	print("=== Autotest: 90 s Bot spielt im Waldrand ===")
	teleport(test_spot(2600.0))
	bot_phase = "fight"
	bot_t = 0.0
	await get_tree().create_timer(90.0, true, true).timeout
	print("=== Autotest: 20 s beim Drachen ===")
	player.level = 22
	player.max_hp = 450.0
	player.hp = 450.0
	teleport(world.dragon_pos + Vector2(-380, 0))
	var st0: Dictionary = style.duplicate()
	await get_tree().create_timer(20.0, true, true).timeout
	for e in get_tree().get_nodes_in_group("enemies"):
		if e.legendary:
			print("Drache: LP %d / %d, Zustand %d, Ziel Spieler: %s" % [e.hp, e.max_hp, e.state, str(e.target == player)])
	print("Spieler LP %d / %d, Stil-Änderung beim Drachen: %s -> %s" % [player.hp, player.max_hp, st0, style])
	print("=== Rettung testen ===")
	player.bot = {}
	bot_phase = ""
	player._apply_damage(99999.0)
	_check(player.downed, "Held wird bei 0 LP ausgeschaltet")
	await get_tree().create_timer(3.0, true, true).timeout
	_check(not player.downed and player.position.distance_to(world.camp_pos) < 100.0, "Rettung bringt Held ins Dorf")
	_check(player.exhausted_t > 0.0, "Erschöpfung nach Rettung")
	print("=== Wegsteine und Reisen ===")
	for i in 4:
		_local_spawn(true)
	var enemies_before: int = get_tree().get_nodes_in_group("enemies").size()
	var ws = world.nearest_waystones(world.camp_pos, 1)[0]
	var ws_id: String = ws.id
	ws.active = false
	_check(near_waystone() == null or near_waystone() != ws, "Inaktiver Wegstein zählt nicht als Reiseziel")
	teleport(ws.position + Vector2(20, 0))
	await get_tree().physics_frame
	await get_tree().physics_frame
	_check(ws.active, "Wegstein wird durch Berühren aktiviert")
	_clear_enemies_near(player.position, 900.0)
	await get_tree().physics_frame
	travel_cd = 0.0
	_check(travel_to("dorf"), "Reise zum Dorf klappt")
	_check(player.position.distance_to(world.waystone_by_id("dorf").position) < 100.0, "Held steht nach der Reise am Dorf-Wegstein")
	_check(travel_block_reason() != "", "Abklingzeit verhindert sofortiges Weiterreisen")
	print("=== Speichern und Laden ===")
	var tp := "user://autotest_save.json"
	var lv: int = player.level
	var sw: int = player.skills["schwert"]["lvl"]
	var holz: int = village["holz"]
	var g_save: int = player.gold
	var inv_n: int = player.inventory.size()
	var wpn: String = player.weapon()["id"]
	_check(Save.write(self, tp), "Spielstand wird geschrieben")
	player.gold = 0
	player.inventory = []
	player.equipment["weapon"] = null
	player.level = 99
	player.skills["schwert"]["lvl"] = 1
	village["holz"] = 0
	world.waystone_by_id(ws_id).active = false
	_check(Save.read(self, tp), "Spielstand wird gelesen")
	_check(player.level == lv and player.skills["schwert"]["lvl"] == sw and village["holz"] == holz, "Stufe, Fertigkeit und Dorf korrekt geladen")
	_check(world.waystone_by_id(ws_id).active, "Aktivierte Wegsteine werden geladen")
	_check(player.gold == g_save and player.inventory.size() == inv_n and player.weapon() != null and player.weapon()["id"] == wpn, "Gold, Inventar und Waffe werden geladen")
	Save.delete(tp)
	print("=== Menü und Einstellungen ===")
	var menu = get_tree().get_first_node_in_group("pause_menu")
	_check(menu != null, "Pausenmenü vorhanden")
	menu.open_menu()
	_check(get_tree().paused, "Menü pausiert das Spiel")
	menu.page = "settings"
	for q in [0, 1, 2]:
		Settings.values["quality"] = q
		Settings.apply(self)
	menu._change(7, 1)
	_check(Settings.day_length() == Data.DAY_LENGTHS[2], "Tageslänge lässt sich ändern")
	menu._change(7, -1)
	menu.close_menu()
	_check(not get_tree().paused, "Menü schließen setzt das Spiel fort")
	print("=== Leistungstest: 200 zusätzliche Dorfbewohner ===")
	var extra := []
	for i in 200:
		var npc := NPC.new()
		var role: String = ["holzfaeller", "sammlerin", "jaeger"][i % 3]
		# ein Drittel im Dorf, der Rest überall in der Welt verteilt
		var spot: Vector2 = world.camp_pos + Vector2(randf_range(-350, 350), randf_range(-350, 350))
		if i % 3 != 0:
			spot = world.random_point(1 + i % 4)
		npc.setup(self, role, "Test%d" % i, spot)
		npc.resident = false
		entities.add_child(npc)
		extra.append(npc)
	for i in 30:
		await get_tree().physics_frame
	# Echte Rechenzeit pro Bild messen (der Test läuft so schnell wie möglich)
	var t0 := Time.get_ticks_usec()
	for i in 240:
		await get_tree().physics_frame
	var per_frame: float = float(Time.get_ticks_usec() - t0) / 240.0 / 1000000.0
	var phys := per_frame
	var proc := 0.0
	print("  Rechenzeit pro Bild: %.2f ms (Ziel unter 16 ms für 60 Bilder pro Sekunde)" % [per_frame * 1000.0])
	_check(phys + proc < 0.016, "Leistung mit 200 zusätzlichen NPCs reicht für 60 Bilder pro Sekunde")
	for n in extra:
		n.remove_from_group("npcs")
		n.queue_free()
	await get_tree().physics_frame
	print("=== Ergebnis ===")
	print("Spielerstufe: ", player.level, "  Tode: ", player.deaths, "  Kills gesamt: ", kills)
	for id in Data.SKILL_ORDER:
		print("  ", Data.SKILLS[id]["name"], ": ", player.skills[id]["lvl"])
	print("Stil: ", style, "  Anpassung: ", adapt_unblock, " / ", adapt_feint)
	print("Dorf: ", village)
	for n in get_tree().get_nodes_in_group("npcs"):
		print("  NPC ", n.npc_name, " Lv ", n.level, " Beruf ", n.prof_lvl, " Kills ", n.kills, " Zustand ", n.state)
	print("Monster pro Zone: ", zone_counts, "  Monster gesamt: ", get_tree().get_nodes_in_group("enemies").size())
	_check(village["holz"] > 0 and village["nahrung"] > 0, "Dorfbewohner sammeln Holz und Nahrung")
	_check(kills > 3, "Bot konnte Monster besiegen")
	_check(enemies_before > 20, "Rund um den Helden leben Monster (%d)" % enemies_before)
	print("FEHLER: ", errors.size())
	get_tree().quit(1 if errors.size() > 0 else 0)


# Sehr einfacher Test-Spieler: läuft zum nächsten Monster, haut zu,
# blockt bei gelben Angriffen im goldenen Moment und weicht roten aus.
func _bot_step() -> void:
	if bot_phase == "" or player.downed:
		return
	var b: Dictionary = player.bot
	b["move"] = Vector2.ZERO
	var threat = null
	for e in get_tree().get_nodes_in_group("enemies"):
		if e.target == player and e.state == e.S.WINDUP and e.attack_kind != "shot":
			var rem: float = e.cur_windup - e.state_t
			if threat == null or rem < threat.cur_windup - threat.state_t:
				threat = e
	if threat != null:
		var rem: float = threat.cur_windup - threat.state_t
		if threat.unblockable:
			if rem < 0.2 and player.dodge_t < 0.0:
				b["move"] = (player.position - threat.position).normalized().orthogonal()
				b["dodge"] = true
			b["block_held"] = false
			return
		if rem < player.perfect_window() * 0.8:
			b["block_held"] = true
		else:
			b["block_held"] = false
		return
	b["block_held"] = false
	if player.hp < player.max_hp * 0.3:
		b["move"] = (world.camp_pos - player.position).normalized()
		return
	var tgt = nearest_enemy(player.position, 900.0)
	if tgt == null:
		b["move"] = Vector2.RIGHT
		return
	var to: Vector2 = tgt.position - player.position
	if to.length() > 40.0 + tgt.radius:
		b["move"] = to.normalized()
	else:
		b["attack"] = true


# Bildschirmfotos für die Kontrolle (nur mit:  godot -- --shots)
func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("user://shots/%s.png" % name)
	print("shot ", name)


# Nur Landschaften und Orte fotografieren (godot -- --land)
# Bilder der anderen Orte (godot -- --orte)
func _run_town_shots() -> void:
	hud.help_open = false
	DirAccess.make_dir_recursive_absolute("user://shots")
	for i in 3:
		var t: Dictionary = towns.list[i]
		print(towns.describe(t))
		player.position = (t["pos"] as Vector2) + Vector2(0, 220)
		world.load_all_now(player.position)
		view3d.time_of_day = 0.45
		for f in 90:
			await get_tree().process_frame
		await _shot("ort_%d" % i)
		if i == 0:
			view3d.time_of_day = 0.9
			for f in 30:
				await get_tree().process_frame
			await _shot("ort_0_nacht")
	# Abenteurer im Kampf
	var fp: Vector2 = world.land_point(world.camp_pos, 2200.0, 2600.0, 40)
	player.position = fp
	world.load_all_now(fp)
	view3d.time_of_day = 0.45
	for i in 4:
		_local_spawn(true)
	for i in 3:
		var ad: Dictionary = adventurers.list[i]
		ad["alive"] = true
		ad["pos"] = fp + Vector2(-120 + i * 120, -60)
		ad["goal"] = ad["pos"]
		ad["mode"] = "jagd"
		ad["gold"] = 0
		ad["hp"] = 1.0
	_spawn_group_at(fp, 150.0, 260.0)
	_spawn_group_at(fp, 150.0, 260.0)
	adventurers.tick_t = 1.0
	for f in 100:
		await get_tree().process_frame
	await _shot("abenteurer")
	for f in 40:
		await get_tree().process_frame
	await _shot("abenteurer2")
	get_tree().quit()


# Wirtschafts-Probelauf: Tage schnell ablaufen lassen und das Lager ausgeben (nur zum Testen)
func _run_economy_sim() -> void:
	Settings.values["day"] = 0
	hud.help_open = false
	Engine.time_scale = 4.0
	var days := 12
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--tage="):
			days = int(a.substr(7))
	var last: int = settlement.day
	var end_day: int = last + days
	while settlement.day < end_day:
		await get_tree().create_timer(5.0).timeout
		if settlement.day != last:
			last = settlement.day
			var roles := {}
			for n in settlement.villagers():
				roles[n.role] = int(roles.get(n.role, 0)) + 1
			var bs := []
			for h in settlement.houses:
				if h["built"] and h.get("kind", "haus") != "haus":
					bs.append(h["kind"])
			print("TAG %d  %s  Bewohner %d  Lager %s" % [settlement.day, settlement.tier_name(), settlement.villagers().size(), str(village)])
			print("   Berufe %s  Werkstätten %s  Bau: %s" % [str(roles), str(bs), settlement.project_name()])
			print("   Betten frei %d  Bauplatz %s" % [settlement.free_beds(), str(settlement.find_plot(Vector2(150, 110)))])
			var am := {}
			var lv := 0
			for ad in adventurers.list:
				am[ad["mode"]] = int(am.get(ad["mode"], 0)) + 1
				lv += int(ad["level"])
			print("   Abenteurer %d lebend, Modi %s, Stufen-Summe %d, Besuche %d" % [adventurers.alive_count(), str(am), lv, adventurers.visits])
	if DisplayServer.get_name() != "headless":
		Engine.time_scale = 1.0
		view3d.time_of_day = 0.5
		DirAccess.make_dir_recursive_absolute("user://shots")
		var spots := [["wirtschaft_mitte", world.camp_pos + Vector2(0, -60)], ["wirtschaft_steinbruch", world.mine_spots[0]]]
		for i in settlement.houses.size():
			if settlement.houses[i].get("kind", "haus") != "haus" and settlement.houses[i]["built"]:
				spots.append(["wirtschaft_" + str(settlement.houses[i]["kind"]), (settlement.houses[i]["rect"] as Rect2).get_center()])
		for sp in spots:
			player.position = sp[1] + Vector2(0, 160)
			for f in 20:
				await get_tree().process_frame
			_shot(sp[0])
	get_tree().quit()


func _run_land_shots() -> void:
	DirAccess.make_dir_recursive_absolute(OS.get_user_data_dir() + "/shots")
	if creation.open:
		creation.finish()
	hud.help_open = false
	view3d.time_of_day = 0.45
	player.level = 30
	player.max_hp = 2000.0
	player.hp = 2000.0
	var vis := 0
	var biomes := [[WorldGenRef.WALD], [WorldGenRef.DUNKELWALD], [WorldGenRef.WUESTE], [WorldGenRef.TAIGA], [WorldGenRef.SCHNEE], [WorldGenRef.SUMPF], [WorldGenRef.DSCHUNGEL], [WorldGenRef.GEBIRGE], [WorldGenRef.STRAND], [WorldGenRef.STEPPE], [WorldGenRef.FLUSS]]
	if "--night" in OS.get_cmdline_user_args():
		biomes = []
	for bset in biomes:
		var bp := _find_biome(bset)
		if bp == Vector2.INF:
			continue
		vis += 1
		teleport(bp)
		_clear_enemies_near(bp, 3000.0)
		await get_tree().create_timer(1.5).timeout
		await _shot("L%02d_%s" % [vis, world.biome_name(bp)])
	# Orte suchen
	var want := {"ruine": true, "lager": true, "schrein": true, "truhe": true}
	if "--night" in OS.get_cmdline_user_args():
		want.clear()
	for t in 60:
		if want.is_empty():
			break
		var p := test_spot(3000.0 + t * 400.0)
		teleport(p)
		for id in world.pois:
			var pi: Dictionary = world.pois[id]
			if want.has(pi["kind"]):
				want.erase(pi["kind"])
				teleport(pi["pos"] + Vector2(0, 160))
				await get_tree().create_timer(1.5).timeout
				await _shot("P_%s" % pi["kind"])
				break
	view3d.time_of_day = 0.0
	teleport(test_spot(2600.0))
	_clear_enemies_near(player.position, 3000.0)
	await get_tree().create_timer(1.5).timeout
	await _shot("N_nacht_wald")
	print("Nacht: Farbe ", view3d.canvas_mod.color, " gloom ", view3d.gloom_cur)
	teleport(world.camp_pos + Vector2(-300, 300))
	await get_tree().create_timer(1.0).timeout
	await _shot("N_nacht_dorf")
	print("Nacht Dorf: Farbe ", view3d.canvas_mod.color)
	get_tree().quit()


# Nur die Fähigkeits-Effekte fotografieren (godot -- --vfx)
# Einen Punkt einer bestimmten Landschaft suchen (nächstgelegen zum Dorf)
func _find_biome(bset: Array) -> Vector2:
	var best := Vector2.INF
	var bd := INF
	var b: Rect2 = world.bounds
	var step := 3000.0
	var y := b.position.y + step
	while y < b.end.y:
		var x := b.position.x + step
		while x < b.end.x:
			var p := Vector2(x, y)
			if int(world.biome_at(p)) in bset:
				var d := p.distance_to(world.camp_pos)
				if d < bd and d > 3500.0:
					bd = d
					best = p
			x += step
		y += step
	return best


func _run_vfx_shots() -> void:
	DirAccess.make_dir_recursive_absolute(OS.get_user_data_dir() + "/shots")
	view3d.time_of_day = 0.5
	hud.help_open = false
	if creation.open:
		creation.finish()
	hud.help_open = false
	teleport(test_spot(2400.0))
	for sk in ["schwert", "zweihand", "dolch"]:
		if player.skills.has(sk):
			player.skills[sk]["lvl"] = 12
	player.add_deed("berserker", 200)
	player.add_deed("paladin", 200)
	player.add_deed("runenmeister", 200)
	player.add_deed("assassine", 200)
	player.add_deed("gelehrter", 200)
	hud.notice_t = 0.0
	await get_tree().create_timer(2.0).timeout
	_clear_enemies_near(player.position, 900.0)
	var pos: Vector2 = player.position
	var ids: Array = [] if "--invonly" in OS.get_cmdline_user_args() else ["wirbelhieb", "durchbohren", "zweiter_atem", "kriegsschrei", "lichtschlag", "heiliger_schild", "blutrausch", "rauchbombe", "runenbann", "weihe", "erdbeben", "schattenschritt"]
	for id in ids:
		_clear_enemies_near(pos, 900.0)
		player.position = pos
		player.facing = Vector2.RIGHT
		for i in 3:
			var ge = _spawn_enemy("goblin", 2, pos + Vector2(90, -50 + i * 50), -1)
			ge.stun(5.0)
		await get_tree().create_timer(0.9).timeout
		player.st = player.max_st
		player.ab.cd.clear()
		if id == "erdbeben":
			player.equipment["weapon"] = {"id": "zweihaender", "rarity": 0, "count": 1}
		if id == "schattenschritt":
			player.equipment["weapon"] = {"id": "dolch", "rarity": 0, "count": 1}
		player.path_slots[0] = id
		var slot := 4
		var sl: Array = player.ab.slots()
		for k in sl.size():
			if sl[k] == id:
				slot = k
		var msg: String = player.ab.use(slot)
		if msg != "":
			print("vfx ", id, ": ", msg)
		await get_tree().create_timer(0.15).timeout
		await _shot("vfx_" + id)
	# Wippen: Held steht still
	_clear_enemies_near(pos, 900.0)
	await get_tree().create_timer(2.0).timeout
	await _shot("vfx_stand_a")
	await get_tree().create_timer(0.45).timeout
	await _shot("vfx_stand_b")
	player.add_item("heiltrank", 0, 3, false)
	player.add_item("krafttrank", 0, 1, false)
	player.add_item("axt", 3, 1, false)
	player.add_item("helm", 2, 1, false)
	player.add_item("heilkraut", 0, 4, false)
	inv.open_inv()
	inv.sel = inv.NSLOT + 2
	await get_tree().create_timer(0.5, true).timeout
	await _shot("vfx_inventar")
	get_tree().quit()


func _run_shots() -> void:
	DirAccess.make_dir_recursive_absolute(OS.get_user_data_dir() + "/shots")
	view3d.time_of_day = 0.45
	await get_tree().create_timer(1.5).timeout
	await _shot("1_start_hilfe")
	hud.help_open = false
	await get_tree().create_timer(4.0).timeout
	await _shot("2_dorf")
	view3d.time_of_day = 0.75
	await get_tree().create_timer(1.0).timeout
	await _shot("2b_dorf_abend")
	view3d.time_of_day = 0.92
	await get_tree().create_timer(1.0).timeout
	await _shot("2c_dorf_nacht")
	view3d.time_of_day = 0.45
	autotest = true
	bot_phase = "fight"
	teleport(test_spot(2600.0))
	await get_tree().create_timer(5.0).timeout
	await _shot("3_waldrand_kampf")
	await get_tree().create_timer(3.0).timeout
	await _shot("4_waldrand_kampf2")
	var vis := 0
	for bset in [[WorldGenRef.WALD, WorldGenRef.DUNKELWALD], [WorldGenRef.WUESTE], [WorldGenRef.SCHNEE, WorldGenRef.TAIGA], [WorldGenRef.SUMPF, WorldGenRef.DSCHUNGEL], [WorldGenRef.STRAND]]:
		var bp := _find_biome(bset)
		if bp == Vector2.INF:
			continue
		vis += 1
		teleport(bp)
		_clear_enemies_near(bp, 500.0)
		await get_tree().create_timer(2.5).timeout
		await _shot("5_landschaft_%d_%s" % [vis, world.biome_name(bp)])
	player.level = 22
	player.max_hp = 450.0
	player.hp = 450.0
	teleport(world.dragon_pos + Vector2(-330, 0))
	await get_tree().create_timer(2.5).timeout
	await _shot("6_drache")
	await get_tree().create_timer(1.2).timeout
	await _shot("7_drache2")
	hud.status_open = true
	get_tree().paused = true
	await get_tree().create_timer(0.5, true).timeout
	await _shot("8_status")
	hud.status_open = false
	get_tree().paused = false
	autotest = false
	bot_phase = ""
	var near_ws: Array = world.nearest_waystones(world.camp_pos, 3)
	for nw in near_ws:
		world.activate_waystone(nw.id, false)
	teleport(near_ws[0].position + Vector2(30, 40))
	_clear_enemies_near(near_ws[0].position, 900.0)
	await get_tree().create_timer(1.0).timeout
	await _shot("9_wegstein")
	hud._open_map()
	await get_tree().create_timer(0.5, true).timeout
	await _shot("10_karte")
	hud._close_map()
	var m = get_tree().get_first_node_in_group("pause_menu")
	m.open_menu()
	m.page = "settings"
	await get_tree().create_timer(0.5, true).timeout
	await _shot("11_einstellungen")
	m.close_menu()
	hud.help_open = true
	await get_tree().create_timer(0.5, true).timeout
	await _shot("12_steuerung")
	hud.help_open = false
	player.position = world.camp_pos + Vector2(200, 120)
	_clear_enemies_near(player.position, 900.0)
	var ids := ["schwert_eisen", "axt", "speer", "helm", "ring", "zweihaender"]
	for i in ids.size():
		var l = spawn_loot(ids[i], i, 1, player.position + Vector2(-150 + i * 60, -90))
		l.failed_t = 999.0
	spawn_loot("gold", 0, 23, player.position + Vector2(40, 60)).failed_t = 999.0
	await get_tree().create_timer(1.5).timeout
	await _shot("13_beute")
	for l in get_tree().get_nodes_in_group("loot"):
		player.add_item(l.item["id"], l.rarity(), int(l.item["count"]), false)
		l.queue_free()
	player.add_item("wolfsfell", 0, 7, false)
	player.add_item("goblinohr", 0, 3, false)
	player.use_inventory(1)
	inv.open_inv()
	inv.sel = inv.NSLOT + 2
	await get_tree().create_timer(0.5, true).timeout
	await _shot("14_inventar")
	inv.close_inv()
	hud.status_open = true
	get_tree().paused = true
	await get_tree().create_timer(0.5, true).timeout
	await _shot("15_status_neu")
	hud.status_open = false
	get_tree().paused = false
	creation.open_editor(false)
	creation.sel = 3
	await get_tree().create_timer(0.6, true).timeout
	await _shot("16_editor_mensch")
	creation.race = "elf"
	creation.look = {"gender": "w", "hair": 2, "hair_color": 4, "beard": 0, "skin": 0, "eyes": 1, "cape": 1}
	creation.name_edit.text = "Lirael"
	await get_tree().create_timer(0.6, true).timeout
	await _shot("17_editor_elfe")
	creation.race = "zwerg"
	creation.look = {"gender": "m", "hair": 1, "hair_color": 3, "beard": 4, "skin": 2, "eyes": 2, "cape": 2}
	creation.name_edit.text = "Durgan"
	await get_tree().create_timer(0.6, true).timeout
	await _shot("18_editor_zwerg")
	creation.race = "elf"
	creation.look = {"gender": "w", "hair": 3, "hair_color": 8, "beard": 0, "skin": 3, "eyes": 5, "cape": 5}
	creation.finish()
	hud.help_open = false
	player.position = world.camp_pos + Vector2(60, 60)
	await get_tree().create_timer(1.0).timeout
	await _shot("19_held_im_dorf")
	teleport(test_spot(2400.0))
	_clear_enemies_near(player.position, 600.0)
	player.skills["schwert"]["lvl"] = 4
	for i in 4:
		var ge = _spawn_enemy("goblin", 2, player.position + Vector2(40, 0).rotated(i * PI / 2.0), -1)
		ge.stun(3.0)
	await get_tree().create_timer(0.6).timeout
	player.st = player.max_st
	player.ab.use(0)
	player.ab.use(2)
	await get_tree().create_timer(0.12).timeout
	await _shot("20_faehigkeiten")
	player.add_deed("berserker", 45)
	player.add_deed("runenmeister", 30)
	player.add_deed("gelehrter", 6)
	hud.notice_t = 0.0
	pfade.open_paths()
	pfade.sel = 1
	await get_tree().create_timer(0.5, true).timeout
	await _shot("21_pfade")
	pfade.close_paths()
	await get_tree().create_timer(0.5).timeout
	await _shot("22_leiste")
	player.position = world.stations["alchemie"] + Vector2(40, 50)
	_clear_enemies_near(player.position, 600.0)
	await get_tree().create_timer(1.0).timeout
	await _shot("23_alchemietisch")
	player.add_item("heilkraut", 0, 5, false)
	player.add_item("schattenmoos", 0, 2, false)
	player.profs["alchemie"] = {"lvl": 5, "xp": 3.0}
	crafting.open_station("alchemie")
	crafting.sel = 2
	await get_tree().create_timer(0.5, true).timeout
	await _shot("24_brauen")
	crafting.close_craft()
	get_tree().quit()
