# Bildschirm-Anzeige: Lebensleiste, Meldungen, Dorf, Zonen-Banner, Hilfe und das Status-Fenster.
extends Control

const Data = preload("res://scripts/data.gd")
const Settings = preload("res://scripts/settings.gd")
const GOLD := Color(0.82, 0.7, 0.45)
const BG := Color(0.05, 0.055, 0.08, 0.88)
const TXT := Color(0.93, 0.91, 0.86)
const DIM := Color(0.62, 0.6, 0.56)

var main
var font: Font
var zone_t := 0.0
var zone_title := ""
var zone_sub := ""
var notice_t := 0.0
var notice_title := ""
var notice_sub := ""
var status_open := false
var help_open := true
var help_auto := 16.0
var map_open := false
var map_sel := 0
var map_msg := ""
var map_msg_t := 0.0


func _ready() -> void:
	font = ThemeDB.fallback_font
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(delta: float) -> void:
	zone_t = maxf(0.0, zone_t - delta)
	notice_t = maxf(0.0, notice_t - delta)
	map_msg_t = maxf(0.0, map_msg_t - delta)
	if help_auto > 0.0 and not status_open:
		help_auto -= delta
		if help_auto <= 0.0:
			help_open = false
	queue_redraw()


func _unhandled_input(ev: InputEvent) -> void:
	if map_open:
		_map_input(ev)
		get_viewport().set_input_as_handled()
		return
	if ev.is_action_pressed("map") and not status_open:
		_open_map()
		get_viewport().set_input_as_handled()
		return
	if ev.is_action_pressed("interact") and not status_open and main.near_waystone() != null:
		_open_map()
		get_viewport().set_input_as_handled()
		return
	if ev.is_action_pressed("interact") and not status_open:
		var it: Array = main.interact_target()
		if it.size() > 0:
			if it[0] == "station":
				main.crafting.open_station(it[1])
			elif it[0] == "poi":
				main.use_poi(it[1])
			else:
				main.gather(int(it[1]))
			get_viewport().set_input_as_handled()
			return
	if ev.is_action_pressed("toggle_view"):
		main.set_hd(not main.hd)
		main.log_msg("Ansicht: %s" % ("HD-2D" if main.hd else "alte Draufsicht"), DIM)
		get_viewport().set_input_as_handled()
		return
	if ev.is_action_pressed("new_game"):
		main.request_new_game()
		get_viewport().set_input_as_handled()
		return
	if ev is InputEventJoypadButton and ev.button_index == JOY_BUTTON_LEFT_SHOULDER and not status_open:
		# Controller: LB kurz tippen = Status, LB halten + Steuerkreuz = Fähigkeiten 5–8
		if ev.pressed:
			main.player.lb_combo = false
		elif not main.player.lb_combo:
			status_open = true
			help_open = false
			help_auto = 0.0
			get_tree().paused = true
		get_viewport().set_input_as_handled()
		return
	if ev.is_action_pressed("status") or (status_open and ev.is_action_pressed("cancel")):
		status_open = not status_open
		help_open = false
		help_auto = 0.0
		get_tree().paused = status_open
		get_viewport().set_input_as_handled()
	elif ev.is_action_pressed("help") or (help_open and ev.is_action_pressed("cancel")):
		help_open = not help_open
		help_auto = 0.0
		get_viewport().set_input_as_handled()
	elif ev.is_action_pressed("toggle_hint"):
		main.hint_enabled = not main.hint_enabled
		Settings.values["hint"] = main.hint_enabled
		Settings.save_file()
		main.log_msg("Perfekt-Block-Hinweis: %s" % ("an" if main.hint_enabled else "aus"), DIM)
		get_viewport().set_input_as_handled()


# ---------- Namen, Lebensbalken und Zahlen über den Köpfen (HD-2D) ----------
func _lbl(pos: Vector2, s: String, sz: int, col: Color) -> void:
	draw_string_outline(font, pos + Vector2(-150, 0), s, HORIZONTAL_ALIGNMENT_CENTER, 300, sz, 4, Color(0, 0, 0, col.a * 0.8))
	draw_string(font, pos + Vector2(-150, 0), s, HORIZONTAL_ALIGNMENT_CENTER, 300, sz, col)


func _on_screen(sp: Vector2, vs: Vector2) -> bool:
	return sp.x > -100 and sp.y > -60 and sp.x < vs.x + 100 and sp.y < vs.y + 60


func _draw_world_labels(vs: Vector2, p) -> void:
	var v = main.view3d
	for e in get_tree().get_nodes_in_group("enemies"):
		if e.position.distance_to(p.position) > 1100.0:
			continue
		var top: Vector2 = v.to_screen(e.position, v.head_height(e) + 0.15)
		if not _on_screen(top, vs):
			continue
		var diff: int = e.level - p.level
		var nc := Color(1, 0.95, 0.6)
		if diff <= -5:
			nc = Color(0.6, 0.6, 0.6)
		elif diff <= -2:
			nc = Color(0.5, 0.9, 0.4)
		elif diff >= 5:
			nc = Color(1, 0.3, 0.25)
		elif diff >= 3:
			nc = Color(1, 0.6, 0.25)
		var lvl_txt := ("Lv ??" if diff >= 10 else "Lv %d" % e.level)
		var y := top.y
		if e.hp < e.max_hp or e.legendary:
			var w := 120.0 if e.legendary else 46.0
			draw_rect(Rect2(top.x - w / 2, y - 6, w, 5), Color(0, 0, 0, 0.7))
			draw_rect(Rect2(top.x - w / 2, y - 6, w * maxf(0.0, e.hp / e.max_hp), 5), Color(0.8, 0.15, 0.12))
			y -= 10.0
		_lbl(Vector2(top.x, y), "%s  %s" % [e.display_name, lvl_txt], 15 if e.legendary else 11, nc)
		y -= 16.0
		if e.legendary:
			_lbl(Vector2(top.x, y), "★ LEGENDÄR ★", 11, Color(1, 0.75, 0.3))
			y -= 14.0
		if e.state == e.S.STUNNED:
			_lbl(Vector2(top.x, y), "betäubt", 11, Color(0.7, 0.8, 1.0))
			y -= 14.0
		if e.state == e.S.WINDUP and e.target == p:
			var remaining: float = e.cur_windup - e.state_t
			if e.unblockable and remaining < 0.6:
				_lbl(Vector2(top.x, y - 2), "AUSWEICHEN!", 16, Color(1, 0.3, 0.25))
			elif main.hint_enabled and not e.unblockable and e.attack_kind != "shot" and remaining <= 0.6:
				var in_window: bool = remaining <= p.perfect_window()
				_lbl(Vector2(top.x, y - 2), "BLOCK!" if in_window else "!", 18, Color(1, 0.85, 0.3) if in_window else Color.WHITE)
	var shown := 0
	var folk_list: Array = get_tree().get_nodes_in_group("npcs")
	folk_list.append_array(get_tree().get_nodes_in_group("townsfolk"))
	folk_list.append_array(get_tree().get_nodes_in_group("adventurers"))
	for n in folk_list:
		if shown >= 12:
			break
		if not n.visible or n.downed or n.position.distance_to(p.position) > 700.0:
			continue
		if "sleeping" in n and n.sleeping:
			if n.is_in_group("npcs") and main.settlement.house_at(p.position) == n.home and n.home >= 0:
				var zp: Vector2 = v.to_screen(n.position, 0.9)
				_lbl(zp + Vector2(0, -6 - fmod(main.time_alive * 8.0, 10.0)), "Zzz", 12, Color(0.8, 0.85, 1.0, 0.8))
			continue
		shown += 1
		var top: Vector2 = v.to_screen(n.position, v.head_height(n) + 0.15)
		if not _on_screen(top, vs):
			continue
		var y := top.y
		if n.hp < n.max_hp:
			draw_rect(Rect2(top.x - 18, y - 5, 36, 4), Color(0, 0, 0, 0.7))
			draw_rect(Rect2(top.x - 18, y - 5, 36 * n.hp / n.max_hp, 4), Color(0.3, 0.8, 0.35))
			y -= 9.0
		var tag := "%s · %s · Lv %d" % [n.npc_name, n.role_name(), n.level]
		if n.is_child():
			tag = "%s · %s · %d Jahre" % [n.npc_name, n.role_name(), int(n.age)]
		if n.partner != "":
			tag += "  ♥"
		_lbl(Vector2(top.x, y), tag, 11, Color(1.0, 0.85, 0.5) if n.is_in_group("adventurers") else Color(0.8, 0.9, 1.0))
		var foot: Vector2 = v.to_screen(n.position, 0.0)
		_lbl(foot + Vector2(0, 16), n.action, 10, Color(0.85, 0.85, 0.8, 0.9))
		if n.carrying > 0:
			_lbl(Vector2(top.x, y - 14), str(Data.GOODS.get(n.carry_res, ["?"])[0]), 10, Color(0.95, 0.8, 0.5))
	# Beute am Boden: Namen in Seltenheitsfarbe
	# (Namen schieben sich übereinander, statt sich zu überdecken)
	var placed := []
	for l in get_tree().get_nodes_in_group("loot"):
		var ld: float = l.position.distance_to(p.position)
		if ld > 520.0 or (ld > 220.0 and l.rarity() == 0):
			continue
		var lp: Vector2 = v.to_screen(l.position, 0.75)
		if not _on_screen(lp, vs):
			continue
		var sz: int = 12 if l.rarity() < 3 else 14
		var txt: String = l.label()
		var w: float = font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x + 8.0
		var rr := Rect2(lp.x - w / 2.0, lp.y - sz, w, sz + 3)
		var tries := 0
		var moved := true
		while moved and tries < 12:
			moved = false
			for q in placed:
				if (q as Rect2).intersects(rr):
					rr.position.y = (q as Rect2).position.y - rr.size.y - 1.0
					moved = true
			tries += 1
		placed.append(rr)
		_lbl(Vector2(lp.x, rr.end.y - 3), txt, sz, l.color())
	if p.stagger_t > 0.0:
		var pt: Vector2 = v.to_screen(p.position, v.head_height(p) + 0.2)
		_lbl(pt, "benommen", 12, Color(1, 1, 0.6))
	# Schwebende Zahlen und Meldungen
	for ft in main.effects.get_children():
		if not ("text" in ft):
			continue
		var age: float = ft.max_life - ft.life
		var base := Vector2(ft.position.x, ft.position.y + age * 32.0)
		var sp: Vector2 = v.to_screen(base, 1.8)
		if not _on_screen(sp, vs):
			continue
		var a: float = clampf(ft.life / ft.max_life * 1.6, 0.0, 1.0)
		_lbl(sp + Vector2(0, -age * 46.0), ft.text, int(ft.size * 1.15), Color(ft.color, a))


# ---------- Weltkarte ----------
func _open_map() -> void:
	map_open = true
	help_open = false
	help_auto = 0.0
	map_sel = 0
	get_tree().paused = true


func _close_map() -> void:
	map_open = false
	get_tree().paused = false


# Wegsteine, zu denen man reisen kann (alle aktiven außer dem, an dem man steht)
func _travel_targets() -> Array:
	var here = main.near_waystone()
	var out := []
	for w in main.world.waystones:
		if w.active and w != here:
			out.append(w)
	return out


func _try_travel(w) -> void:
	var why: String = main.travel_block_reason()
	if why != "":
		map_msg = why
		map_msg_t = 2.5
		return
	_close_map()
	main.travel_to(w.id)


func _map_input(ev: InputEvent) -> void:
	var targets := _travel_targets()
	if ev.is_action_pressed("map") or ev.is_action_pressed("status") or ev.is_action_pressed("cancel"):
		_close_map()
	elif ev.is_action_pressed("ui_up_alt") and targets.size() > 0:
		map_sel = (map_sel - 1 + targets.size()) % targets.size()
	elif ev.is_action_pressed("ui_down_alt") and targets.size() > 0:
		map_sel = (map_sel + 1) % targets.size()
	elif ev.is_action_pressed("confirm") and targets.size() > 0:
		_try_travel(targets[clampi(map_sel, 0, targets.size() - 1)])
	elif ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
		var mr := _map_rect(get_viewport_rect().size)
		for i in targets.size():
			if _map_pos(mr, targets[i].position).distance_to(ev.position) < 18.0:
				map_sel = i
				_try_travel(targets[i])
				return


func _map_rect(vs: Vector2) -> Rect2:
	var w := minf(vs.x - 120.0, (vs.y - 190.0) * 4.0 / 3.0)
	return Rect2(vs.x / 2 - w / 2, 92, w, w * 0.75)


func _map_pos(mr: Rect2, world_pos: Vector2) -> Vector2:
	var b: Rect2 = main.world.bounds
	return mr.position + (world_pos - b.position) / b.size * mr.size


var map_tex: ImageTexture
var map_tex_seed := -1


func _draw_map(vs: Vector2) -> void:
	draw_rect(Rect2(Vector2.ZERO, vs), Color(0, 0, 0, 0.6))
	var mr := _map_rect(vs)
	_panel(mr.grow(30).grow_side(SIDE_TOP, 34).grow_side(SIDE_BOTTOM, 58))
	_t(Vector2(0, mr.position.y - 28), "W E L T K A R T E", 22, GOLD, HORIZONTAL_ALIGNMENT_CENTER, vs.x)
	# Bild der ganzen erzeugten Welt
	if map_tex == null or map_tex_seed != main.world.world_seed:
		map_tex = ImageTexture.create_from_image(main.world.overview)
		map_tex_seed = main.world.world_seed
	draw_texture_rect(map_tex, mr, false)
	draw_rect(mr, Color(0.1, 0.08, 0.05), false, 2.0)
	_to(Vector2(mr.position.x + 8, mr.end.y - 20), "Welt-Seed %d  ·  32 × 24 km" % main.world.world_seed, 12, Color(TXT, 0.85))
	# entdeckte Orte
	var pcol := {"ruine": Color(0.8, 0.78, 0.7), "lager": Color(1, 0.4, 0.3), "schrein": Color(1, 0.85, 0.4), "truhe": Color(0.95, 0.75, 0.35)}
	for id in main.world.poi_seen:
		var sv: Array = main.world.poi_seen[id]
		var pp2 := _map_pos(mr, sv[0])
		var cc: Color = pcol.get(sv[1], TXT)
		if main.world.poi_done.has(id) and sv[1] != "schrein":
			cc = Color(cc, 0.35)
		draw_rect(Rect2(pp2 - Vector2(4, 4), Vector2(8, 8)), cc)
		draw_rect(Rect2(pp2 - Vector2(4, 4), Vector2(8, 8)), Color(0, 0, 0, 0.7), false, 1.0)
	# andere Orte (Name erst, wenn entdeckt)
	if main.towns != null:
		var rcol := {"mensch": Color(0.95, 0.8, 0.55), "elf": Color(0.6, 0.95, 0.6), "zwerg": Color(0.8, 0.8, 0.95), "ork": Color(0.95, 0.55, 0.45)}
		for t in main.towns.list:
			var tp := _map_pos(mr, t["pos"])
			var rad: float = 4.0 + int(t["tier"]) * 1.5
			var tc: Color = rcol.get(t["race"], TXT)
			if not t["seen"]:
				tc = Color(tc, 0.45)
			draw_circle(tp, rad + 1.5, Color(0, 0, 0, 0.7))
			draw_circle(tp, rad, tc)
			if t["seen"]:
				_to(tp + Vector2(-80, rad + 14), str(t["name"]), 11, tc, HORIZONTAL_ALIGNMENT_CENTER, 160)
	# Dorf, Drache
	var vp := _map_pos(mr, main.world.camp_pos)
	draw_circle(vp, 10, Color(0.85, 0.55, 0.25))
	draw_circle(vp, 4, Color(1, 0.9, 0.5))
	var dp := _map_pos(mr, main.world.dragon_pos)
	draw_circle(dp, 16, Color(0.6, 0.1, 0.05, 0.6))
	draw_arc(dp, 16, 0, TAU, 24, Color(1, 0.4, 0.2), 2)
	_to(dp + Vector2(-80, 32), "Vharzul (Lv 25)", 12, Color(1, 0.55, 0.4), HORIZONTAL_ALIGNMENT_CENTER, 160)
	# Wegsteine
	var targets := _travel_targets()
	var here = main.near_waystone()
	for w in main.world.waystones:
		var wp := _map_pos(mr, w.position)
		if w.active:
			var sel: bool = targets.size() > 0 and targets[clampi(map_sel, 0, targets.size() - 1)] == w
			if sel:
				draw_arc(wp, 15 + 2 * sin(Time.get_ticks_msec() * 0.008), 0, TAU, 24, Color(1, 0.85, 0.4), 3)
			draw_circle(wp, 8, Color(0.4, 0.7, 1.0))
			draw_arc(wp, 8, 0, TAU, 16, Color(0.9, 0.95, 1.0), 1.5)
			_to(wp + Vector2(-80, 26), w.stone_name.replace("Wegstein ", ""), 12, Color(0.75, 0.88, 1.0), HORIZONTAL_ALIGNMENT_CENTER, 160)
		else:
			draw_circle(wp, 2.5, Color(0.15, 0.15, 0.18, 0.7))
	# Held (Pfeil in Blickrichtung)
	var p = main.player
	var pp := _map_pos(mr, p.position)
	var f: Vector2 = p.facing
	var tri := PackedVector2Array([pp + f * 11, pp + f.rotated(2.5) * 8, pp + f.rotated(-2.5) * 8])
	draw_circle(pp, 12 + 3 * sin(Time.get_ticks_msec() * 0.006), Color(1, 1, 1, 0.15))
	draw_colored_polygon(tri, Color(1, 0.95, 0.8))
	draw_polyline(PackedVector2Array([tri[0], tri[1], tri[2], tri[0]]), Color(0.1, 0.1, 0.1), 1.5)
	# Untere Zeile: Reise-Infos
	var y := mr.end.y + 28.0
	var line := ""
	var col := DIM
	if here == null:
		line = "Du bist nicht an einem Wegstein. Reisen geht nur von einem aktiven Wegstein aus."
	elif targets.is_empty():
		line = "Noch keine weiteren Wegsteine aktiviert. Berühre Wegsteine in der Welt, um sie zu verbinden."
	else:
		var tsel = targets[clampi(map_sel, 0, targets.size() - 1)]
		line = "Reisen nach:  %s     ·     W/S wählen, E/Enter reisen, oder Stein anklicken" % tsel.stone_name.replace("Wegstein ", "")
		col = TXT
		var why: String = main.travel_block_reason()
		if why != "":
			line = why
			col = Color(1, 0.6, 0.45)
	if map_msg_t > 0.0:
		line = map_msg
		col = Color(1, 0.6, 0.45)
	_t(Vector2(0, y), line, 14, col, HORIZONTAL_ALIGNMENT_CENTER, vs.x)
	_t(Vector2(0, y + 22), "Aktive Wegsteine: %d / %d     ·     M / Esc  –  schließen" % [main.active_waystones().size(), main.world.waystones.size()], 12, DIM, HORIZONTAL_ALIGNMENT_CENTER, vs.x)


func show_zone(title: String, sub: String) -> void:
	zone_title = title
	zone_sub = sub
	zone_t = 3.5


func show_notice(title: String, sub: String) -> void:
	notice_title = title
	notice_sub = sub
	notice_t = 3.5


# ---------- Zeichen-Helfer ----------
func _t(pos: Vector2, s: String, sz: int = 14, col: Color = TXT, align: int = HORIZONTAL_ALIGNMENT_LEFT, w: float = -1.0) -> void:
	draw_string(font, pos, s, align, w, sz, col)


func _to(pos: Vector2, s: String, sz: int, col: Color, align: int = HORIZONTAL_ALIGNMENT_LEFT, w: float = -1.0) -> void:
	draw_string_outline(font, pos, s, align, w, sz, 4, Color(0, 0, 0, col.a * 0.8))
	draw_string(font, pos, s, align, w, sz, col)


func _panel(r: Rect2) -> void:
	# dunkler Grund mit sanftem Verlauf nach unten
	draw_rect(r, BG)
	draw_rect(Rect2(r.position, Vector2(r.size.x, r.size.y * 0.35)), Color(1, 1, 1, 0.035))
	draw_rect(Rect2(r.position + Vector2(0, r.size.y - 10), Vector2(r.size.x, 10)), Color(0, 0, 0, 0.25))
	_frame(r)


# Goldrahmen: äußere Linie, innere feine Linie und kleine Rauten in den Ecken
func _frame(r: Rect2) -> void:
	draw_rect(r, GOLD, false, 1.5)
	draw_rect(r.grow(-4), Color(GOLD, 0.3), false, 1.0)
	for c in [r.position, Vector2(r.end.x, r.position.y), Vector2(r.position.x, r.end.y), r.end]:
		var sx: float = 1.0 if c.x == r.position.x else -1.0
		var sy: float = 1.0 if c.y == r.position.y else -1.0
		var d: Vector2 = c + Vector2(-3.0 * sx, -3.0 * sy)
		draw_colored_polygon(PackedVector2Array([d + Vector2(0, -4), d + Vector2(4, 0), d + Vector2(0, 4), d + Vector2(-4, 0)]), GOLD)


# Kreisrunde Anzeige mit Ring, Porträt-Medaillon
func _medallion(c: Vector2, rad: float, tex: Texture2D) -> void:
	draw_circle(c, rad + 3.0, Color(0.05, 0.04, 0.03, 0.95))
	if tex != null:
		# erstes Bild der Figur, oben ausgeschnitten (Kopf und Schultern)
		var frames: float = float(Data.PLAYER["sprite"][1])
		var fw: float = tex.get_width() / frames
		var fh: float = tex.get_height()
		var side: float = minf(fw, fh)
		var src := Rect2(0, 0, side, side)
		draw_texture_rect_region(tex, Rect2(c - Vector2(rad, rad), Vector2(rad * 2, rad * 2)), src)
	draw_arc(c, rad + 2.0, 0, TAU, 48, GOLD, 3.0)
	draw_arc(c, rad + 6.0, 0, TAU, 48, Color(GOLD, 0.35), 1.0)


# Balken mit Glanz oben, wie auf den Referenzbildern
func _gbar(r: Rect2, frac: float, col: Color, label: String) -> void:
	draw_rect(r, Color(0.02, 0.02, 0.03, 0.92))
	var w: float = r.size.x * clampf(frac, 0.0, 1.0)
	if w > 0.0:
		draw_rect(Rect2(r.position, Vector2(w, r.size.y)), col)
		draw_rect(Rect2(r.position, Vector2(w, r.size.y * 0.45)), Color(1, 1, 1, 0.16))
	draw_rect(r, Color(GOLD, 0.55), false, 1.0)
	_to(r.position + Vector2(0, r.size.y - 3), label, int(r.size.y) - 2, TXT, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)


# Rundes Radar oben rechts: Held in der Mitte, Dorfbewohner blau, Monster rot
func _draw_minimap(vs: Vector2, p) -> void:
	var c := Vector2(vs.x - 96.0, 96.0)
	var rad := 70.0
	var range_px := 900.0
	draw_circle(c, rad + 4.0, Color(0.03, 0.03, 0.04, 0.95))
	draw_circle(c, rad, Color(0.1, 0.16, 0.1, 0.95))
	# Ringe
	draw_arc(c, rad * 0.5, 0, TAU, 32, Color(GOLD, 0.15), 1.0)
	draw_arc(c, rad * 0.98, 0, TAU, 48, Color(GOLD, 0.7), 2.0)
	draw_string(font, c + Vector2(-5, -rad + 12), "N", HORIZONTAL_ALIGNMENT_CENTER, -1, 12, Color(1, 0.88, 0.55))
	var k := rad / range_px
	for e in main.get_tree().get_nodes_in_group("enemies"):
		var d: Vector2 = (e.position - p.position) * k
		if d.length() < rad - 4.0 and e.hp > 0.0:
			draw_circle(c + d, 2.2, Color(0.95, 0.25, 0.2))
	var mm_folk: Array = main.get_tree().get_nodes_in_group("npcs")
	mm_folk.append_array(main.get_tree().get_nodes_in_group("townsfolk"))
	mm_folk.append_array(main.get_tree().get_nodes_in_group("adventurers"))
	for n in mm_folk:
		if not n.visible:
			continue
		var d2: Vector2 = (n.position - p.position) * k
		if d2.length() < rad - 4.0:
			draw_circle(c + d2, 2.2, Color(0.5, 0.75, 1.0))
	for w in main.world.waystones:
		var d3: Vector2 = (w.position - p.position) * k
		if d3.length() < rad - 4.0:
			draw_rect(Rect2(c + d3 - Vector2(2, 2), Vector2(4, 4)), Color(0.7, 0.9, 1.0))
	draw_circle(c, 3.5, Color(1, 1, 1))
	draw_circle(c, 2.0, Color(0.85, 0.2, 0.2))
	# Blickrichtung
	draw_line(c, c + p.facing * 12.0, Color(1, 1, 1, 0.9), 1.5)


func _bar(r: Rect2, frac: float, col: Color, label: String = "") -> void:
	draw_rect(r, Color(0, 0, 0, 0.6))
	draw_rect(Rect2(r.position, Vector2(r.size.x * clamp(frac, 0.0, 1.0), r.size.y)), col)
	draw_rect(r, Color(GOLD, 0.45), false, 1.0)
	if label != "":
		_t(r.position + Vector2(0, r.size.y - 3), label, int(r.size.y) - 3, TXT, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)


func _line(y: float, x0: float, x1: float) -> void:
	draw_line(Vector2(x0, y), Vector2(x1, y), Color(GOLD, 0.5), 1.0)


# ---------- Zeichnen ----------
func _draw() -> void:
	if main == null or main.player == null:
		return
	var vs := get_viewport_rect().size
	var p = main.player
	if main.hd and main.view3d != null:
		_draw_world_labels(vs, p)
	# Rote Ränder bei wenig Leben
	if p.hp < p.max_hp * 0.3 and not p.downed:
		var a := 0.25 + 0.15 * sin(Time.get_ticks_msec() * 0.008)
		for i in 6:
			var w := 40.0 - i * 6.0
			var c := Color(0.6, 0, 0, a * 0.25)
			draw_rect(Rect2(0, 0, vs.x, w), c)
			draw_rect(Rect2(0, vs.y - w, vs.x, w), c)
			draw_rect(Rect2(0, 0, w, vs.y), c)
			draw_rect(Rect2(vs.x - w, 0, w, vs.y), c)
	_draw_player_panel(p)
	_draw_minimap(vs, p)
	_draw_ability_bar(vs, p)
	_draw_village(vs)
	_draw_log(vs)
	_to(Vector2(vs.x - 720, vs.y - 14), "Esc: Menü   ·   I: Inventar   ·   M: Karte   ·   Tab: Status   ·   F1: Steuerung", 12, DIM, HORIZONTAL_ALIGNMENT_RIGHT, 705)
	if main.saved_flash > 0.0:
		_to(Vector2(vs.x - 220, vs.y - 34), "Gespeichert", 13, Color(GOLD, clamp(main.saved_flash, 0.0, 1.0)), HORIZONTAL_ALIGNMENT_RIGHT, 205)
	var ws = main.near_waystone()
	var prompt_y := vs.y - (210.0 if not p.paths.is_empty() else 150.0)
	if ws != null and not map_open and not status_open and not p.downed:
		_to(Vector2(0, prompt_y), "E  –  %s: Reisen / Karte" % ws.stone_name, 16, Color(0.75, 0.88, 1.0), HORIZONTAL_ALIGNMENT_CENTER, vs.x)
	elif not map_open and not status_open:
		var it: Array = main.interact_target()
		if it.size() > 0:
			var label := ""
			if it[0] == "station":
				label = "E  –  Alchemietisch: Tränke brauen" if it[1] == "alchemie" else "E  –  Amboss: Schmieden"
			elif it[0] == "poi":
				var pk: String = main.world.pois[it[1]]["kind"]
				if pk == "schrein":
					label = "E  –  Am Schrein beten (Segen)"
				else:
					var al: int = main.poi_guards_alive(it[1])
					label = "E  –  Truhe öffnen" if al == 0 else "Truhe bewacht  –  noch %d Wächter" % al
			else:
				var hid: String = main.world.herbs[int(it[1])][1]
				var need: int = int(Data.HERB_NEED.get(hid, 1))
				label = "E  –  %s sammeln" % Data.ITEMS[hid]["name"]
				if p.prof_level("kraeuterkunde") < need:
					label += "  (braucht Kräuterkunde %d)" % need
			_to(Vector2(0, prompt_y), label, 16, Color(0.7, 1.0, 0.75), HORIZONTAL_ALIGNMENT_CENTER, vs.x)
	if zone_t > 0.0:
		var a: float = clamp(zone_t, 0.0, 1.0)
		_to(Vector2(0, 110), "—  %s  —" % zone_title.to_upper(), 30, Color(GOLD, a), HORIZONTAL_ALIGNMENT_CENTER, vs.x)
		_to(Vector2(0, 136), zone_sub, 15, Color(TXT, a), HORIZONTAL_ALIGNMENT_CENTER, vs.x)
	if notice_t > 0.0:
		var a2: float = clamp(notice_t, 0.0, 1.0)
		_to(Vector2(0, vs.y * 0.3), notice_title, 34, Color(1, 0.85, 0.45, a2), HORIZONTAL_ALIGNMENT_CENTER, vs.x)
		_to(Vector2(0, vs.y * 0.3 + 28), notice_sub, 15, Color(TXT, a2), HORIZONTAL_ALIGNMENT_CENTER, vs.x)
	if p.downed:
		draw_rect(Rect2(Vector2.ZERO, vs), Color(0, 0, 0, 0.6))
		_to(Vector2(0, vs.y * 0.45), "R E T T U N G", 34, GOLD, HORIZONTAL_ALIGNMENT_CENTER, vs.x)
		_to(Vector2(0, vs.y * 0.45 + 30), "Fremde Hände tragen dich zurück ins Dorf …", 16, TXT, HORIZONTAL_ALIGNMENT_CENTER, vs.x)
	if help_open:
		_draw_help(vs)
	if map_open:
		_draw_map(vs)
	if status_open:
		_draw_status(vs, p)


func _draw_player_panel(p) -> void:
	var r := Rect2(14, 14, 350, 150)
	_panel(r)
	# Porträt links, Name und Stufe rechts davon
	var pc := Vector2(r.position.x + 52, r.position.y + 56)
	var tex: Texture2D = p.look_texture() if p.has_method("look_texture") else null
	_medallion(pc, 38.0, tex)
	# Stufen-Abzeichen
	var badge := pc + Vector2(30, 30)
	draw_circle(badge, 14.0, Color(0.08, 0.07, 0.06))
	draw_arc(badge, 13.0, 0, TAU, 32, GOLD, 2.0)
	_to(badge + Vector2(-12, 5), str(p.level), 13, Color(1, 0.9, 0.6), HORIZONTAL_ALIGNMENT_CENTER, 24)
	_to(Vector2(r.position.x + 104, r.position.y + 30), p.display_name, 17, Color(1, 0.92, 0.7))
	_to(Vector2(r.position.x + 104, r.position.y + 46), main.zone_name(), 11, DIM)
	# Balken
	var bx := r.position.x + 104.0
	var bw := r.size.x - 104.0 - 16.0
	_gbar(Rect2(bx, r.position.y + 56, bw, 18), p.hp / p.max_hp, Color(0.72, 0.16, 0.14), "LP  %d / %d" % [ceil(p.hp), p.max_hp])
	_gbar(Rect2(bx, r.position.y + 78, bw, 16), p.st / p.max_st, Color(0.78, 0.66, 0.2), "Ausdauer  %d / %d" % [ceil(p.st), p.max_st])
	_gbar(Rect2(bx, r.position.y + 98, bw, 12), p.xp / p.xp_needed(), Color(0.45, 0.36, 0.82), "EP  %d / %d" % [p.xp, p.xp_needed()])
	# Statuszeile unten: Effekte, Uhrzeit, Tränke, Gold
	var fx := []
	if p.riposte_t > 0.0:
		fx.append(["Konter bereit!", Color(1, 0.85, 0.4)])
	if p.exhausted_t > 0.0:
		fx.append(["Erschöpft %d s" % ceil(p.exhausted_t), Color(1, 0.55, 0.45)])
	if main.adapt_unblock > 0.01:
		fx.append(["Monster: mehr Wuchtangriffe", Color(1, 0.45, 0.4)])
	if main.adapt_feint > 0.01:
		fx.append(["Monster: täuschen an", Color(1, 0.45, 0.4)])
	var clock := ""
	if main.view3d != null:
		clock = "%s Uhr%s" % [main.view3d.clock_text(), "  (Nacht)" if main.view3d.is_night() else ""]
	var pc_n: int = p.potion_count()
	var line := clock + "   ·   Tränke %d (Q)" % pc_n
	_t(Vector2(r.position.x + 14, r.position.y + 136), line, 12, Color(0.55, 0.95, 0.6) if pc_n > 0 else DIM)
	_t(Vector2(r.position.x + 14, r.position.y + 136), "%d Gold" % p.gold, 12, Color(1, 0.85, 0.3), HORIZONTAL_ALIGNMENT_RIGHT, r.size.x - 28)
	if fx.size() > 0:
		_t(Vector2(r.position.x + 14, r.position.y + 150 + 0), fx[0][0], 11, fx[0][1])


# Fähigkeiten-Leiste unten in der Mitte: untere Reihe 1–4 (Waffe, Rasse, Beruf),
# obere Reihe 5–8 (Pfade), sobald der erste Pfad betreten ist.
func _draw_ability_bar(vs: Vector2, p) -> void:
	var sl: Array = p.ab.slots()
	var w := 92.0
	var x0 := vs.x / 2.0 - (w * 4.0 + 18.0) / 2.0
	var rows := 2 if not p.paths.is_empty() else 1
	for row in rows:
		var y0 := vs.y - 74.0 - row * 56.0
		for c in 4:
			var i: int = row * 4 + c
			var r := Rect2(x0 + c * (w + 6.0), y0, w, 50)
			_ability_slot(r, i, str(sl[i]), p)


func _ability_slot(r: Rect2, i: int, id: String, p) -> void:
	var w := r.size.x
	draw_rect(r, Color(0.05, 0.055, 0.08, 0.85))
	var border := Color(GOLD, 0.5) if i < 4 else Color(0.7, 0.55, 1.0, 0.5)
	if id == "":
		var empty := "—"
		if i == 3:
			empty = "Beruf (bald)"
		elif i >= 4:
			empty = "frei (P)"
		_t(r.position + Vector2(0, 31), empty, 11, Color(DIM, 0.6), HORIZONTAL_ALIGNMENT_CENTER, w)
	else:
		var a: Dictionary = p.ab.info(id)
		var ok: bool = p.ab.unlocked(id)
		var cdv: float = p.ab.cooldown(id)
		var col := TXT if ok else Color(DIM, 0.7)
		if ok and cdv <= 0.0 and p.st >= float(a["cost"]):
			border = GOLD if i < 4 else Color(0.8, 0.65, 1.0)
		if float(p.ab.flash.get(id, 0.0)) > 0.0:
			draw_rect(r, Color(1, 0.9, 0.5, 0.35))
		_t(r.position + Vector2(0, 24), a["name"], 12 if a["name"].length() < 14 else 10, col, HORIZONTAL_ALIGNMENT_CENTER, w)
		if not ok:
			var need := ("Rang %d" % a["rank"]) if a.has("path") else ("ab Stufe %d" % a["req"])
			_t(r.position + Vector2(0, 41), need, 10, Color(1, 0.55, 0.45, 0.8), HORIZONTAL_ALIGNMENT_CENTER, w)
		elif cdv > 0.0:
			var frac: float = cdv / float(a["cd"])
			draw_rect(Rect2(r.position.x, r.position.y, w * frac, 50), Color(0, 0, 0, 0.55))
			_t(r.position + Vector2(0, 42), "%d s" % ceili(cdv), 12, Color(1, 0.85, 0.5), HORIZONTAL_ALIGNMENT_CENTER, w)
		elif float(a["cost"]) > 0.0:
			_t(r.position + Vector2(0, 42), "%d Ausdauer" % int(a["cost"]), 10, DIM, HORIZONTAL_ALIGNMENT_CENTER, w)
		else:
			_t(r.position + Vector2(0, 42), "Rasse" if i == 2 else "bereit", 10, DIM, HORIZONTAL_ALIGNMENT_CENTER, w)
	draw_rect(r, border, false, 1.5)
	_t(r.position + Vector2(5, 13), str(i + 1), 11, GOLD)


func _draw_village(vs: Vector2) -> void:
	var st = main.settlement
	var all_npcs: Array = st.villagers() if st != null else get_tree().get_nodes_in_group("npcs")
	var npcs = all_npcs.slice(0, 6)
	var h := 138.0 + npcs.size() * 18.0 + (16.0 if all_npcs.size() > npcs.size() else 0.0)
	var r := Rect2(vs.x - 374, 186, 360, h)
	_panel(r)
	var title := "%s Morgenrot" % (st.tier_name() if st != null else "Dorf")
	_t(r.position + Vector2(14, 24), title, 15, GOLD)
	_t(r.position + Vector2(14, 24), "%d Gold" % int(main.village["gold"]), 13, Color(1.0, 0.85, 0.35), HORIZONTAL_ALIGNMENT_RIGHT, 332)
	# Lager: alle Rohstoffe in zwei Zeilen
	var gx := r.position.x + 14.0
	var gy := r.position.y + 64.0
	var k := 0
	for g in Data.GOODS_ORDER:
		if g == "gold":
			continue
		var cell := Vector2(gx + (k % 4) * 83.0, gy + floorf(k / 4.0) * 16.0)
		draw_rect(Rect2(cell + Vector2(0, -8), Vector2(6, 6)), Data.GOODS[g][2])
		_t(cell + Vector2(10, 0), "%s %d" % [Data.GOODS[g][0], int(main.village[g])], 11, TXT)
		k += 1
	if st != null and st.tier < Data.TIERS.size() - 1:
		var miss: String = st.next_tier_missing()
		var nt: String = str(Data.TIERS[st.tier + 1][0])
		if main.adventurers != null:
			_t(Vector2(gx, gy + 50.0), "Abenteurer in der Welt: %d  ·  Besuche hier: %d  ·  ließen %d Gold da" % [main.adventurers.alive_count(), main.adventurers.visits, main.adventurers.earned], 11, Color(1.0, 0.85, 0.5))
		_t(Vector2(gx, gy + 34.0), ("Nächste Stufe %s: noch %s" % [nt, miss]) if miss != "" else ("Bereit für: %s" % nt), 11, Color(0.85, 0.8, 0.6))
	if st != null:
		var kids := 0
		for n in all_npcs:
			if n.is_child():
				kids += 1
		var info := "Bewohner %d (Kinder %d)  ·  Betten %d/%d  ·  Tag %d" % [all_npcs.size(), kids, all_npcs.size(), st.beds_total(), st.day + 1]
		_t(r.position + Vector2(14, 42), info, 11, DIM)
		if st.has_project():
			var pt: Dictionary = st.project_target()
			_t(r.position + Vector2(14, 42), "Bau: %s %d %%" % [st.project_name(), int(float(pt.get("progress", 0.0)) * 100.0)], 11, Color(0.95, 0.85, 0.55), HORIZONTAL_ALIGNMENT_RIGHT, 332)
	var y := r.position.y + 136.0
	for n in npcs:
		var s := "%s, %s Lv %d  ·  %s %d" % [n.npc_name, n.role_name(), n.level, n.prof_name(), n.prof_lvl]
		_t(Vector2(r.position.x + 14, y), s, 12, TXT)
		var act: String = ("verletzt (%d s)" % ceil(n.downed_t)) if n.downed else n.action
		_t(Vector2(r.position.x + 14, y), act, 11, DIM, HORIZONTAL_ALIGNMENT_RIGHT, 332)
		y += 18.0
	if all_npcs.size() > npcs.size():
		_t(Vector2(r.position.x + 14, y - 4), "… und %d weitere" % (all_npcs.size() - npcs.size()), 11, DIM)


func _draw_log(vs: Vector2) -> void:
	var msgs: Array = main.messages
	var y := vs.y - 22.0
	var n: int = mini(msgs.size(), 7)
	for i in n:
		var m = msgs[msgs.size() - 1 - i]
		var age: float = main.time_alive - m[2]
		var a: float = clamp(1.0 - (age - 9.0) / 4.0, 0.0, 1.0)
		if a <= 0.0:
			continue
		_to(Vector2(18, y), m[0], 13, Color(m[1], a))
		y -= 19.0


func _draw_help(vs: Vector2) -> void:
	var r := Rect2(vs.x / 2 - 360, vs.y / 2 - 275, 720, 550)
	_panel(r)
	_t(r.position + Vector2(0, 36), "S T E U E R U N G", 20, GOLD, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
	_line(r.position.y + 50, r.position.x + 40, r.end.x - 40)
	var x0 := r.position.x + 40.0
	var x1 := r.position.x + 300.0
	var x2 := r.position.x + 520.0
	var y := r.position.y + 76.0
	_t(Vector2(x0, y), "AKTION", 12, DIM)
	_t(Vector2(x1, y), "TASTATUR / MAUS", 12, DIM)
	_t(Vector2(x2, y), "CONTROLLER", 12, DIM)
	y += 24.0
	var rows := [
		["Bewegen", "W A S D / Pfeiltasten", "Linker Stick / Steuerkreuz"],
		["Angreifen", "Linke Maustaste / J", "X / RT"],
		["Blocken (halten)", "Rechte Maustaste / K", "RB / LT"],
		["Ausweichrolle", "Leertaste / Umschalt", "A / B"],
		["Heiltrank trinken", "Q", "Rechten Stick drücken"],
		["Fähigkeiten", "1  2  3  4", "Steuerkreuz"],
		["Pfad-Fähigkeiten / Pfade", "5  6  7  8  /  P", "LB halten + Steuerkreuz"],
		["Inventar", "I", "Y"],
		["Wegstein: Reisen", "E", "Y (am Wegstein)"],
		["Weltkarte", "M", "Ansicht-Taste (Back)"],
		["Status-Fenster", "Tab / C", "LB"],
		["Menü und Einstellungen", "Esc", "Start"],
		["Steuerung (diese Hilfe)", "F1", "über das Menü"],
		["Block-Hinweis an/aus", "H", "über das Menü"],
		["Ansicht HD-2D / Draufsicht", "F3", "über das Menü"],
		["Neues Spiel", "F9 zweimal", "über das Menü"],
	]
	for row in rows:
		_t(Vector2(x0, y), row[0], 14, TXT)
		_t(Vector2(x1, y), row[1], 14, GOLD)
		_t(Vector2(x2, y), row[2], 14, GOLD)
		y += 23.0
	_line(y - 8, r.position.x + 40, r.end.x - 40)
	var tips := [
		"Gelbe Fläche = blockbar.  Rote Fläche = NICHT blockbar → ausweichen!",
		"Schließt sich der Ring um dich und wird golden: jetzt blocken = Perfekt-Block.",
		"Perfekt-Block lässt das Monster taumeln, dein nächster Schlag trifft doppelt.",
		"Je weiter nach Osten, desto tödlicher. Ganz im Osten wartet ein Drache.",
	]
	y += 14.0
	for tip in tips:
		_t(Vector2(x0, y), tip, 13, DIM)
		y += 20.0


func _draw_status(vs: Vector2, p) -> void:
	draw_rect(Rect2(Vector2.ZERO, vs), Color(0, 0, 0, 0.55))
	var r := Rect2(vs.x / 2 - 430, vs.y / 2 - 320, 860, 640)
	_panel(r)
	var x0 := r.position.x
	var y0 := r.position.y
	_t(Vector2(x0, y0 + 38), "S T A T U S", 22, GOLD, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
	_line(y0 + 54, x0 + 40, r.end.x - 40)
	# Linke Spalte
	var lx := x0 + 44.0
	var y := y0 + 86.0
	var info := [
		["Name", p.display_name],
		["Titel", p.title()],
		["Rasse", Data.RACES[p.race]["name"]],
		["Waffe", p.item_name(p.weapon()) if p.weapon() != null else "Fäuste"],
		["Gold", str(p.gold)],
		["Stufe", str(p.level)],
		["Erfahrung", "%d / %d" % [p.xp, p.xp_needed()]],
		["Lebenspunkte", "%d / %d" % [ceil(p.hp), p.max_hp]],
		["Ausdauer", "%d / %d" % [p.st, p.max_st]],
		["Spielzeit", "%d:%02d Std." % [floori(main.playtime / 3600.0), floori(main.playtime / 60.0) % 60]],
		["Wegsteine", "%d / %d aktiv" % [main.active_waystones().size(), main.world.waystones.size()]],
	]
	for row in info:
		_t(Vector2(lx, y), row[0], 14, DIM)
		_t(Vector2(lx + 150, y), row[1], 14, TXT)
		y += 22.0
	y += 10.0
	_t(Vector2(lx, y), "ATTRIBUTE", 13, GOLD)
	_line(y + 6, lx, lx + 340)
	y += 26.0
	for row in [["Stärke", p.strength, p.str_total()], ["Vitalität", p.vitality, p.vit_total()], ["Geschick", p.agility, p.agi_total()]]:
		_t(Vector2(lx, y), row[0], 14, DIM)
		var extra: int = int(row[2]) - int(row[1])
		_t(Vector2(lx + 150, y), str(row[2]) + ("   (+%d Ausrüstung)" % extra if extra > 0 else ""), 14, TXT)
		y += 22.0
	y += 10.0
	_t(Vector2(lx, y), "KAMPFWERTE", 13, GOLD)
	_line(y + 6, lx, lx + 340)
	y += 26.0
	var cv := [
		["Angriffskraft", "%d" % p.attack_power()],
		["Kritische Treffer", "%d %%" % round(p.crit_chance() * 100.0)],
		["Blockschutz", "%d %%" % round(p.block_reduction() * 100.0)],
		["Schadensminderung", "%d %%" % round((1.0 - p.defense_mult()) * 100.0)],
		["Perfekt-Fenster", "%.2f s" % p.perfect_window()],
		["Ausweichen kostet", "%d Ausdauer" % p.dodge_cost()],
	]
	for row in cv:
		_t(Vector2(lx, y), row[0], 14, DIM)
		_t(Vector2(lx + 150, y), row[1], 14, TXT)
		y += 22.0
	# Rechte Spalte: Fertigkeiten
	var rx := x0 + 450.0
	y = y0 + 86.0
	_t(Vector2(rx, y), "FERTIGKEITEN", 13, GOLD)
	_t(Vector2(rx, y), "Grenze: Stufe × 5 = %d" % p.skill_cap(), 12, DIM, HORIZONTAL_ALIGNMENT_RIGHT, 366)
	_line(y + 6, rx, rx + 366)
	y += 28.0
	for id in Data.SKILL_ORDER:
		var s: Dictionary = p.skills[id]
		var active: bool = id == p.weapon_skill()
		_t(Vector2(rx, y), Data.SKILLS[id]["name"] + ("   (aktive Waffe)" if active else ""), 14, GOLD if active else TXT)
		_t(Vector2(rx, y), "%d / %d" % [s["lvl"], p.skill_cap()], 14, GOLD, HORIZONTAL_ALIGNMENT_RIGHT, 366)
		var frac: float = 1.0 if s["lvl"] >= p.skill_cap() else s["xp"] / p.skill_need(s["lvl"])
		_bar(Rect2(rx, y + 6, 366, 4), frac, Color(0.7, 0.58, 0.32))
		y += 30.0
	y += 4.0
	_t(Vector2(rx, y), "PFADE", 13, GOLD)
	_line(y + 6, rx, rx + 366)
	y += 24.0
	var pl := []
	for pid in Data.PATH_ORDER:
		if p.path_rank(pid) > 0:
			pl.append("%s %d" % [Data.PATHS[pid]["name"], p.path_rank(pid)])
	_t(Vector2(rx, y), "  ·  ".join(pl) if pl.size() > 0 else "Noch keiner betreten. Taste P zeigt, wie.", 12, TXT if pl.size() > 0 else DIM)
	y += 20.0
	var bl := []
	for pid in Data.PROF_ORDER:
		bl.append("%s %d" % [Data.PROFESSIONS[pid]["name"], p.prof_level(pid)])
	_t(Vector2(rx, y), "Berufe: " + "  ·  ".join(bl), 12, TXT)
	y += 22.0
	_t(Vector2(rx, y), "PASSIV", 13, GOLD)
	_line(y + 6, rx, rx + 366)
	y += 26.0
	_t(Vector2(rx, y), "Rettung", 14, TXT)
	_t(Vector2(rx, y), "bereit", 12, Color(0.6, 0.9, 0.6), HORIZONTAL_ALIGNMENT_RIGHT, 366)
	_t(Vector2(rx, y + 18), "Bei Niederlage zurück ins Dorf · −25 % EP · 60 s erschöpft", 11, DIM)
	y += 44.0
	_t(Vector2(rx, y), "DIE WELT BEOBACHTET DICH", 13, GOLD)
	_line(y + 6, rx, rx + 366)
	y += 26.0
	var st: Dictionary = main.style
	var total: float = maxf(1.0, st["blocks"] + st["dodged"] + st["hits"])
	_t(Vector2(rx, y), "Geblockt %d %%   ·   Ausgewichen %d %%   ·   Getroffen %d %%" % [
		round(st["blocks"] / total * 100.0), round(st["dodged"] / total * 100.0), round(st["hits"] / total * 100.0)], 12, TXT)
	_t(Vector2(rx, y + 18), main.adapt_text(), 11, DIM)
	_line(r.end.y - 34, x0 + 40, r.end.x - 40)
	_t(Vector2(x0, r.end.y - 14), "Tab / C / Esc  –  schließen", 12, DIM, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
