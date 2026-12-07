# Speichern und Laden: schreibt den Spielstand als lesbare JSON-Datei.
# Ort unter Windows: %APPDATA%\Godot\app_userdata\Projekt Nautilus - Prototyp\spielstand.json
extends RefCounted

const Data = preload("res://scripts/data.gd")
const HeroLook = preload("res://scripts/hero_look.gd")

const PATH := "user://spielstand.json"
const VERSION := 3
static var last_time_of_day := 0.3


static func _v2(v: Vector2) -> Array:
	return [v.x, v.y]


static func _to_v2(a, fallback: Vector2) -> Vector2:
	if a is Array and a.size() == 2:
		return Vector2(float(a[0]), float(a[1]))
	return fallback


static func _item(it):
	if not (it is Dictionary) or not Data.ITEMS.has(str(it.get("id", ""))):
		return null
	return {"id": str(it["id"]), "rarity": clampi(int(it.get("rarity", 0)), 0, Data.RARITIES.size() - 1),
		"count": maxi(1, int(it.get("count", 1)))}


static func collect(main) -> Dictionary:
	var p = main.player
	var pos: Vector2 = p.position
	if p.downed:
		pos = main.world.camp_pos + Vector2(0, 40)
	var npcs := {}
	for n in main.get_tree().get_nodes_in_group("npcs"):
		npcs[n.npc_name] = {"level": n.level, "xp": n.xp, "prof_lvl": n.prof_lvl, "prof_xp": n.prof_xp,
			"max_hp": n.max_hp, "kills": n.kills}
	return {
		"version": VERSION,
		"world_seed": main.world.world_seed,
		"saved_at": Time.get_datetime_string_from_system(false, true),
		"playtime": main.playtime,
		"player": {
			"pos": _v2(pos), "level": p.level, "xp": p.xp, "max_hp": p.max_hp, "hp": maxf(p.hp, 1.0),
			"max_st": p.max_st, "strength": p.strength, "vitality": p.vitality, "agility": p.agility,
			"skills": p.skills, "deaths": p.deaths,
			"name": p.display_name, "race": p.race, "look": p.look, "base_hp": p.base_hp, "gold": p.gold,
			"inventory": p.inventory, "equipment": p.equipment,
			"paths": p.paths, "deeds": p.deeds, "path_slots": p.path_slots,
			"profs": p.profs, "prof_slot": p.prof_slot,
		},
		"village": main.village,
		"npcs": npcs,
		"settlement": main.settlement.to_dict() if main.settlement != null else {},
		"towns": main.towns.to_dict() if main.towns != null else {},
		"adventurers": main.adventurers.to_dict() if main.adventurers != null else {},
		"style": main.style,
		"adapt": [main.adapt_unblock, main.adapt_feint],
		"hint": main.hint_enabled,
		"waystones": main.active_waystones(),
		"pois_done": main.world.poi_done,
		"pois_seen": _seen_out(main.world.poi_seen),
		"kills": main.kills,
		"dragon_respawn": main.dragon_respawn,
		"time_of_day": main.view3d.time_of_day if main.view3d != null else 0.3,
	}


static func write(main, path: String = PATH) -> bool:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(collect(main), "\t"))
	f.close()
	return true


static func _seen_out(seen: Dictionary) -> Dictionary:
	var out := {}
	for id in seen:
		var v: Array = seen[id]
		out[id] = [v[0].x, v[0].y, v[1]]
	return out


# Welt-Seed aus dem Spielstand (0 = kein Spielstand oder alte Version ohne Seed)
static func peek_seed(path: String = PATH) -> int:
	if not FileAccess.file_exists(path):
		return 0
	var data = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not (data is Dictionary):
		return 0
	return int(data.get("world_seed", 0))


static func exists(path: String = PATH) -> bool:
	return FileAccess.file_exists(path)


static func delete(path: String = PATH) -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


# Gibt true zurück, wenn ein Spielstand geladen wurde.
static func read(main, path: String = PATH) -> bool:
	if not FileAccess.file_exists(path):
		return false
	var txt := FileAccess.get_file_as_string(path)
	var data = JSON.parse_string(txt)
	if not (data is Dictionary) or not data.has("player"):
		main.log_msg("Spielstand beschädigt, neues Spiel beginnt.", Color(1, 0.5, 0.4))
		return false
	var p = main.player
	var pd: Dictionary = data["player"]
	p.position = _to_v2(pd.get("pos"), p.position)
	if int(data.get("version", 1)) < 3:
		p.position = main.world.camp_pos + Vector2(60, 40)   # alte Karte gibt es nicht mehr
	p.level = int(pd.get("level", 1))
	p.xp = float(pd.get("xp", 0.0))
	p.display_name = str(pd.get("name", p.display_name))
	p.race = str(pd.get("race", "mensch"))
	if not Data.RACES.has(p.race):
		p.race = "mensch"
	# Alte Spielstände (Version 1) kennen base_hp noch nicht: dann max_hp nehmen.
	p.look = HeroLook.sanitize(pd.get("look"))
	p.base_hp = float(pd.get("base_hp", pd.get("max_hp", p.base_hp)))
	p.gold = int(pd.get("gold", 0))
	if pd.has("inventory"):
		p.inventory = []
		for it in pd["inventory"]:
			var item = _item(it)
			if item != null:
				p.inventory.append(item)
	if pd.has("equipment"):
		var eq: Dictionary = pd["equipment"]
		for slot in Data.SLOTS:
			p.equipment[slot] = _item(eq.get(slot))
	if pd.has("paths"):
		var pp: Dictionary = pd["paths"]
		for id in pp:
			if Data.PATHS.has(id):
				p.paths[id] = {"pts": int(pp[id].get("pts", 0)), "rank": int(pp[id].get("rank", 0))}
	if pd.has("deeds"):
		var dd: Dictionary = pd["deeds"]
		for k in dd:
			p.deeds[str(k)] = int(dd[k])
	else:
		# alter Spielstand: bereits aktivierte Wegsteine zählen für den Runenmeister
		var n := 0
		for id in data.get("waystones", []):
			if str(id) != "dorf":
				n += 1
		if n > 0:
			p.paths["runenmeister"] = {"pts": n * 10, "rank": 0}
	var ps: Array = pd.get("path_slots", [])
	for i in mini(4, ps.size()):
		var sid := str(ps[i])
		p.path_slots[i] = sid if Data.PATH_ABILITIES.has(sid) else ""
	for id in p.paths.keys():
		p.add_deed(id, 0)   # Ränge nachrechnen
	var pf: Dictionary = pd.get("profs", {})
	for id in pf:
		if Data.PROFESSIONS.has(id):
			p.profs[id] = {"lvl": int(pf[id].get("lvl", 1)), "xp": float(pf[id].get("xp", 0.0))}
	p.prof_slot = str(pd.get("prof_slot", ""))
	p.max_hp = 0.0
	p.recompute()
	p.hp = clampf(float(pd.get("hp", p.max_hp)), 1.0, p.max_hp)
	p.max_st = float(pd.get("max_st", p.max_st))
	p.st = p.max_st
	p.strength = int(pd.get("strength", p.strength))
	p.vitality = int(pd.get("vitality", p.vitality))
	p.agility = int(pd.get("agility", p.agility))
	p.deaths = int(pd.get("deaths", 0))
	var sk: Dictionary = pd.get("skills", {})
	for id in p.skills:
		if sk.has(id):
			p.skills[id] = {"lvl": int(sk[id].get("lvl", 1)), "xp": float(sk[id].get("xp", 0.0))}
	if int(data.get("version", 1)) >= 3:
		main.world.poi_done = data.get("pois_done", {})
		var sn: Dictionary = data.get("pois_seen", {})
		main.world.poi_seen = {}
		for id in sn:
			var a: Array = sn[id]
			main.world.poi_seen[id] = [Vector2(float(a[0]), float(a[1])), str(a[2])]
	var vil: Dictionary = data.get("village", {})
	for k in main.village:
		main.village[k] = int(vil.get(k, 0))
	if main.settlement != null and data.has("settlement"):
		main.settlement.from_dict(data["settlement"])
	if main.towns != null and data.has("towns"):
		main.towns.from_dict(data["towns"])
	if main.adventurers != null and data.has("adventurers"):
		main.adventurers.from_dict(data["adventurers"])
	var nd: Dictionary = data.get("npcs", {})
	for n in main.get_tree().get_nodes_in_group("npcs"):
		if nd.has(n.npc_name):
			var s: Dictionary = nd[n.npc_name]
			n.level = int(s.get("level", 1))
			n.xp = float(s.get("xp", 0.0))
			n.prof_lvl = int(s.get("prof_lvl", 1))
			n.prof_xp = float(s.get("prof_xp", 0.0))
			n.max_hp = float(s.get("max_hp", n.max_hp))
			n.hp = n.max_hp
			n.kills = int(s.get("kills", 0))
	var sty: Dictionary = data.get("style", {})
	for k in main.style:
		main.style[k] = int(sty.get(k, 0))
	var ad: Array = data.get("adapt", [0.0, 0.0])
	if ad.size() == 2:
		main.adapt_unblock = float(ad[0])
		main.adapt_feint = float(ad[1])
	main.hint_enabled = bool(data.get("hint", true))
	main.kills = int(data.get("kills", 0))
	main.playtime = float(data.get("playtime", 0.0))
	main.dragon_respawn = float(data.get("dragon_respawn", 0.0))
	last_time_of_day = float(data.get("time_of_day", 0.3))
	for id in data.get("waystones", []):
		main.world.activate_waystone(str(id), false)
	return true
