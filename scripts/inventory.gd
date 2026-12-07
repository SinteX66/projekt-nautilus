# Inventar und Ausrüstung (I / Controller Y).
# Links eine Schnellwahl-Leiste, dann der Held mit seiner Ausrüstung rundherum,
# die Reisetasche (30 Plätze) mit Gürtel darunter und rechts die Gegenstands-Karte mit Vergleich.
# Steuerung: Pfeile/WASD/Stick wählen · E/Enter/A anlegen, ablegen, trinken · X/Entf wegwerfen · I/Esc/B schließen
# Maus: Linksklick wählen, Doppelklick oder Rechtsklick benutzen.
extends Control

const Data = preload("res://scripts/data.gd")
const GOLD := Color(0.82, 0.7, 0.45)
const BG := Color(0.05, 0.055, 0.08, 0.94)
const TXT := Color(0.93, 0.91, 0.86)
const DIM := Color(0.62, 0.6, 0.56)
const COLS := 6
const CELL := 54.0
const NSLOT := 4   # Ausrüstungsplätze vor dem Raster

var main
var font: Font
var open := false
var sel := NSLOT        # 0..3 = Ausrüstung, ab 4 = Tasche
var msg := ""
var msg_t := 0.0
var rects := []         # Rect2 pro Auswahl-Index
var icons := {}
var last_click := -1
var last_click_t := 0


func _ready() -> void:
	add_to_group("inventory_ui")
	font = ThemeDB.fallback_font
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST


func icon(id: String) -> Texture2D:
	if not icons.has(id):
		var path := "res://assets/i_%s.png" % id
		icons[id] = load(path) if ResourceLoader.exists(path) else null
	return icons[id]


func _process(delta: float) -> void:
	msg_t = maxf(0.0, msg_t - delta)
	if open:
		queue_redraw()


func open_inv() -> void:
	open = true
	sel = NSLOT
	msg = ""
	main.hud.help_open = false
	get_tree().paused = true


func close_inv() -> void:
	open = false
	get_tree().paused = false
	queue_redraw()


func _say(s: String) -> void:
	if s != "":
		msg = s
		msg_t = 3.0


# Gegenstand hinter einem Auswahl-Index (oder null)
func item_at(i: int):
	var p = main.player
	if i < NSLOT:
		return p.equipment[Data.SLOTS[i]]
	var k := i - NSLOT
	if k < p.inventory.size():
		return p.inventory[k]
	return null


func use(i: int) -> void:
	var p = main.player
	if i < NSLOT:
		_say(p.unequip(Data.SLOTS[i]))
	else:
		_say(p.use_inventory(i - NSLOT))
	if main.has_method("sfx"):
		main.sfx("equip")


func drop(i: int) -> void:
	var p = main.player
	if i < NSLOT:
		_say("Erst ablegen (E), dann wegwerfen.")
		return
	var k := i - NSLOT
	if k >= p.inventory.size():
		return
	var it: Dictionary = p.inventory[k]
	p.inventory.remove_at(k)
	var l = main.spawn_loot(it["id"], int(it["rarity"]), int(it["count"]), p.position + p.facing * 30.0)
	l.failed_t = 6.0   # nicht sofort wieder aufheben
	_say("%s weggeworfen." % p.item_name(it))


# Ausrüstung um die Figur: 0 Waffe (oben links), 1 Kopf (links), 2 Rüstung (links), 3 Schmuck (rechts)
func _move(dx: int, dy: int) -> void:
	if sel < NSLOT:
		if dy != 0:
			sel = clampi(sel + dy, 0, NSLOT - 1)
		elif dx > 0:
			if sel == 3:
				sel = NSLOT + mini(2, Data.INVENTORY_SIZE / COLS - 1) * COLS
			else:
				sel = 3
		elif dx < 0 and sel == 3:
			sel = 2
		return
	var k := sel - NSLOT
	var col := k % COLS
	var row := k / COLS
	if dx < 0 and col == 0:
		sel = 3
		return
	col = clampi(col + dx, 0, COLS - 1)
	row = clampi(row + dy, 0, Data.INVENTORY_SIZE / COLS - 1)
	sel = NSLOT + row * COLS + col


func _unhandled_input(ev: InputEvent) -> void:
	if not open:
		if ev.is_action_pressed("inventory") and not main.hud.status_open and not main.hud.map_open and not main.player.downed:
			# Controller-Y am Wegstein bedeutet Reisen, nicht Inventar
			if ev is InputEventJoypadButton and (main.near_waystone() != null or main.interact_target().size() > 0):
				return
			open_inv()
			get_viewport().set_input_as_handled()
		return
	get_viewport().set_input_as_handled()
	if ev is InputEventMouseMotion:
		hover_tab = -1
		for i in tab_rects.size():
			if (tab_rects[i] as Rect2).has_point(ev.position):
				hover_tab = i
		return
	if ev is InputEventMouseButton and ev.pressed:
		for i in tab_rects.size():
			if (tab_rects[i] as Rect2).has_point(ev.position):
				_tab_click(i)
				return
		for i in rects.size():
			if (rects[i] as Rect2).has_point(ev.position):
				var now := Time.get_ticks_msec()
				if ev.button_index == MOUSE_BUTTON_RIGHT or (last_click == i and now - last_click_t < 400):
					sel = i
					use(i)
					last_click = -1
				else:
					sel = i
					last_click = i
					last_click_t = now
				return
		return
	if ev.is_action_pressed("inventory") or ev.is_action_pressed("cancel") or ev.is_action_pressed("menu"):
		close_inv()
	elif ev.is_action_pressed("ui_left_alt") or ev.is_action_pressed("ui_left"):
		_move(-1, 0)
	elif ev.is_action_pressed("ui_right_alt") or ev.is_action_pressed("ui_right"):
		_move(1, 0)
	elif ev.is_action_pressed("ui_up_alt") or ev.is_action_pressed("ui_up"):
		_move(0, -1)
	elif ev.is_action_pressed("ui_down_alt") or ev.is_action_pressed("ui_down"):
		_move(0, 1)
	elif ev.is_action_pressed("confirm"):
		use(sel)
	elif ev.is_action_pressed("drop"):
		drop(sel)


# ---------- Zeichnen ----------
func _t(pos: Vector2, s: String, sz: int = 14, col: Color = TXT, align: int = HORIZONTAL_ALIGNMENT_LEFT, w: float = -1.0) -> void:
	draw_string(font, pos, s, align, w, sz, col)


func _cell(r: Rect2, it, selected: bool, empty_label: String = "") -> void:
	draw_rect(r, Color(0.1, 0.1, 0.13, 0.95))
	var border := Color(0.3, 0.28, 0.25)
	if it != null:
		var rar: int = int(it.get("rarity", 0))
		if rar > 0:
			border = Data.RARITIES[rar]["color"]
			draw_rect(r.grow(-2), Color(border, 0.12))
		var tx := icon(str(it["id"]))
		if tx != null:
			var s := r.size.x - 18.0
			draw_texture_rect(tx, Rect2(r.position + Vector2(9, 9), Vector2(s, s)), false)
		if int(it.get("count", 1)) > 1:
			_t(r.position + Vector2(0, r.size.y - 5), str(it["count"]), 13, TXT, HORIZONTAL_ALIGNMENT_RIGHT, r.size.x - 5)
	elif empty_label != "":
		_t(r.position + Vector2(0, r.size.y / 2 + 5), empty_label, 11, Color(DIM, 0.6), HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
	draw_rect(r, border, false, 1.5)
	if selected:
		draw_rect(r.grow(2), GOLD, false, 3.0)


# Fenster mit Titelleiste (dunkler Schiefer, feiner Goldrand)
func _window(r: Rect2, title: String, right: String = "") -> void:
	draw_rect(Rect2(r.position + Vector2(4, 6), r.size), Color(0, 0, 0, 0.35))
	draw_rect(r, BG)
	draw_rect(Rect2(r.position, Vector2(r.size.x, 26)), Color(0.12, 0.13, 0.17, 0.98))
	draw_line(r.position + Vector2(0, 26), r.position + Vector2(r.size.x, 26), Color(GOLD, 0.45), 1.0)
	_frame(r)
	# kleine Raute als Zierde vor dem Titel
	var d := r.position + Vector2(14, 13)
	draw_colored_polygon(PackedVector2Array([d + Vector2(0, -5), d + Vector2(5, 0), d + Vector2(0, 5), d + Vector2(-5, 0)]), GOLD)
	_t(r.position + Vector2(26, 18), title, 13, GOLD)
	if right != "":
		_t(r.position + Vector2(0, 18), right, 12, DIM, HORIZONTAL_ALIGNMENT_RIGHT, r.size.x - 10)


# Doppelter Goldrahmen mit verzierten Ecken
func _frame(r: Rect2) -> void:
	draw_rect(r, Color(GOLD, 0.75), false, 2.0)
	draw_rect(r.grow(-4), Color(GOLD, 0.22), false, 1.0)
	for c in [r.position, Vector2(r.end.x, r.position.y), Vector2(r.position.x, r.end.y), r.end]:
		var sx: float = 1.0 if c.x == r.position.x else -1.0
		var sy: float = 1.0 if c.y == r.position.y else -1.0
		draw_colored_polygon(PackedVector2Array([c, c + Vector2(14 * sx, 0), c + Vector2(0, 14 * sy)]), GOLD)
		draw_colored_polygon(PackedVector2Array([c + Vector2(4 * sx, 4 * sy), c + Vector2(10 * sx, 4 * sy), c + Vector2(4 * sx, 10 * sy)]), Color(0.35, 0.25, 0.1))
		draw_circle(c + Vector2(17 * sx, 2 * sy), 1.8, GOLD)
		draw_circle(c + Vector2(2 * sx, 17 * sy), 1.8, GOLD)


# Reiter oben: Schnellwahl zu den anderen Fenstern
const TABS := [["status", "Charakter", "C"], ["pfade", "Pfade", "P"], ["inv", "Inventar", "I"], ["karte", "Karte", "M"], ["menu", "System", "Esc"]]
var tab_rects := []
var hover_tab := -1


func _tab_icon(kind: String, c: Vector2, col: Color) -> void:
	match kind:
		"inv":
			draw_rect(Rect2(c + Vector2(-9, -5), Vector2(18, 14)), col, false, 2.0)
			draw_arc(c + Vector2(0, -5), 5.0, PI, TAU, 10, col, 2.0)
			draw_line(c + Vector2(-9, 1), c + Vector2(9, 1), col, 1.5)
		"status":
			draw_circle(c + Vector2(0, -6), 4.5, col)
			draw_colored_polygon(PackedVector2Array([c + Vector2(-8, 10), c + Vector2(-5, 0), c + Vector2(5, 0), c + Vector2(8, 10)]), col)
		"pfade":
			draw_line(c + Vector2(-9, 9), c + Vector2(9, -9), col, 2.5)
			draw_line(c + Vector2(-9, -9), c + Vector2(9, 9), col, 2.5)
			draw_line(c + Vector2(-9, 3), c + Vector2(-3, 9), col, 2.0)
			draw_line(c + Vector2(9, 3), c + Vector2(3, 9), col, 2.0)
		"karte":
			var pts := PackedVector2Array([c + Vector2(-10, -7), c + Vector2(-3, -9), c + Vector2(3, -7), c + Vector2(10, -9), c + Vector2(10, 7), c + Vector2(3, 9), c + Vector2(-3, 7), c + Vector2(-10, 9), c + Vector2(-10, -7)])
			draw_polyline(pts, col, 1.5)
			draw_line(c + Vector2(-3, -9), c + Vector2(-3, 7), col, 1.0)
			draw_line(c + Vector2(3, -7), c + Vector2(3, 9), col, 1.0)
		"menu":
			for i in 3:
				draw_line(c + Vector2(-8, -6 + i * 6), c + Vector2(8, -6 + i * 6), col, 2.0)


func _tab_click(i: int) -> void:
	var kind: String = TABS[i][0]
	if kind == "inv":
		return
	close_inv()
	match kind:
		"status":
			main.hud.status_open = true
			get_tree().paused = true
		"pfade":
			main.pfade.open_paths()
		"karte":
			main.hud._open_map()
		"menu":
			var m = get_tree().get_first_node_in_group("pause_menu")
			if m != null:
				m.open_menu()


func _bar(r: Rect2, frac: float, col: Color, label: String) -> void:
	draw_rect(r, Color(0.02, 0.02, 0.03, 0.9))
	draw_rect(Rect2(r.position, Vector2(r.size.x * clampf(frac, 0.0, 1.0), r.size.y)), col)
	draw_rect(Rect2(r.position, Vector2(r.size.x * clampf(frac, 0.0, 1.0), 2)), Color(1, 1, 1, 0.25))
	draw_rect(r, Color(GOLD, 0.35), false, 1.0)
	_t(r.position + Vector2(0, r.size.y - 3), label, 11, TXT, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)


# Die Heldenfigur groß in der Mitte, auf einem leuchtenden Sockel, leicht atmend
func _draw_hero(c: Vector2) -> void:
	var p = main.player
	var tx: Texture2D = p.look_texture()
	if tx == null:
		return
	var frames: int = int(Data.PLAYER["sprite"][1])
	var fw: float = tx.get_width() / float(frames)
	var fh: float = tx.get_height()
	var sc: float = floorf(170.0 / fh)
	var tt: float = Time.get_ticks_msec() / 1000.0
	var w: float = sin(tt * 3.4)
	# Sockel: Lichtkreis und Runenring
	for i in 6:
		var k := float(i) / 6.0
		draw_circle(c + Vector2(0, 2), 70.0 * (1.0 - k * 0.8), Color(GOLD, 0.03 + k * 0.03))
	draw_arc(c + Vector2(0, 2), 74.0, 0, TAU, 48, Color(GOLD, 0.35), 1.5)
	draw_arc(c + Vector2(0, 2), 64.0, tt * 0.4, tt * 0.4 + TAU * 0.8, 40, Color(GOLD, 0.2), 1.0)
	# Schatten unter den Füßen
	draw_set_transform(c, 0.0, Vector2(1.0, 0.3))
	draw_circle(Vector2.ZERO, 34.0 - w * 2.0, Color(0, 0, 0, 0.45))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	var h: float = fh * sc * (1.0 + w * 0.03)
	var wd: float = fw * sc * (1.0 - w * 0.02)
	var dst := Rect2(c + Vector2(-wd / 2.0, -h), Vector2(wd, h))
	draw_texture_rect_region(tx, dst, Rect2(0, 0, fw, fh))


func _draw() -> void:
	rects.clear()
	tab_rects.clear()
	if not open or main == null:
		return
	var p = main.player
	var vs := get_viewport_rect().size
	draw_rect(Rect2(Vector2.ZERO, vs), Color(0, 0, 0, 0.72))
	var gap := 10.0
	var hero_w := 360.0
	var bag_w := COLS * (CELL + 6) - 6 + 24.0
	var det_w := 300.0
	var total := hero_w + bag_w + det_w + gap * 2
	var x0: float = floorf((vs.x - total) / 2.0)
	var h := 560.0
	var top: float = floorf((vs.y - h - 70.0) / 2.0)
	var y0: float = top + 46.0
	# --- Reiter oben, wie Buchrücken ---
	var tw := 128.0
	var tx0: float = floorf(vs.x / 2.0 - (tw + 6.0) * TABS.size() / 2.0)
	for i in TABS.size():
		var br := Rect2(tx0 + i * (tw + 6.0), top, tw, 34)
		tab_rects.append(br)
		var active: bool = TABS[i][0] == "inv"
		var hov: bool = i == hover_tab
		draw_rect(br, Color(0.2, 0.14, 0.06, 0.97) if active else (Color(0.13, 0.13, 0.17, 0.97) if hov else Color(0.08, 0.085, 0.11, 0.95)))
		draw_rect(br, Color(GOLD, 0.95 if active else 0.45), false, 2.0 if active else 1.0)
		if active:
			var m := Vector2(br.get_center().x, br.end.y)
			draw_colored_polygon(PackedVector2Array([m + Vector2(-6, 0), m + Vector2(6, 0), m + Vector2(0, 6)]), GOLD)
		_tab_icon(TABS[i][0], br.position + Vector2(20, 17), GOLD if active else DIM)
		_t(br.position + Vector2(36, 22), TABS[i][1], 14, Color(1, 0.88, 0.55) if active else TXT)
		_t(br.position + Vector2(0, 22), TABS[i][2], 10, Color(DIM, 0.7), HORIZONTAL_ALIGNMENT_RIGHT, tw - 6)
	# Gold rechts oben
	var gr := Rect2(x0 + total - 130, top + 2, 130, 30)
	draw_rect(gr, BG)
	_frame(gr)
	draw_circle(gr.position + Vector2(18, 15), 8.0, Color(1, 0.78, 0.25))
	draw_circle(gr.position + Vector2(18, 15), 5.0, Color(0.8, 0.55, 0.15))
	_t(gr.position + Vector2(0, 21), "%d" % p.gold, 15, Color(1, 0.88, 0.5), HORIZONTAL_ALIGNMENT_RIGHT, gr.size.x - 12)
	# --- Held mit Ausrüstung ---
	var hx := x0
	var hr2 := Rect2(hx, y0, hero_w, h)
	_window(hr2, "HELD", p.title())
	_t(Vector2(hx, y0 + 50), p.display_name, 16, TXT, HORIZONTAL_ALIGNMENT_CENTER, hero_w)
	_t(Vector2(hx, y0 + 68), "Stufe %d" % p.level, 12, DIM, HORIZONTAL_ALIGNMENT_CENTER, hero_w)
	var center := Vector2(hx + hero_w / 2.0, y0 + 352)
	_draw_hero(center)
	# Plätze: Waffe oben links groß, Kopf/Rüstung links, Schmuck rechts; graue Plätze kommen später
	var big := CELL + 14.0
	var pos_slots := [
		Rect2(hx + 22, y0 + 46, big, big),                   # Waffe
		Rect2(hx + 22, y0 + 46 + big + 18, big, big),       # Kopf
		Rect2(hx + 22, y0 + 46 + (big + 18) * 2, big, big), # Rüstung
		Rect2(hx + hero_w - 22 - big, y0 + 46, big, big),   # Schmuck
	]
	for i in NSLOT:
		var slot: String = Data.SLOTS[i]
		var cr: Rect2 = pos_slots[i]
		rects.append(cr)
		_cell(cr, p.equipment[slot], sel == i)
		_t(Vector2(cr.position.x, cr.end.y + 13), Data.SLOT_NAMES[slot], 11, DIM, HORIZONTAL_ALIGNMENT_CENTER, cr.size.x)
		# feine Linie vom Platz zur Figur
		var from := Vector2(cr.end.x + 4, cr.get_center().y) if cr.position.x < center.x else Vector2(cr.position.x - 4, cr.get_center().y)
		var to := center + Vector2(-28 if cr.position.x < center.x else 28, -150 + i * 30)
		draw_line(from, to, Color(GOLD, 0.15), 1.0)
	for j in 3:
		var later := Rect2(hx + hero_w - 22 - big, y0 + 46 + (big + 18) * (j + 1), big, big)
		draw_rect(later, Color(0.07, 0.07, 0.09, 0.8))
		draw_rect(later, Color(0.25, 0.24, 0.22, 0.6), false, 1.0)
		_t(Vector2(later.position.x, later.get_center().y + 4), ["Hände", "Füße", "Nebenhand"][j], 11, Color(DIM, 0.45), HORIZONTAL_ALIGNMENT_CENTER, later.size.x)
		_t(Vector2(later.position.x, later.end.y + 13), "bald", 10, Color(DIM, 0.4), HORIZONTAL_ALIGNMENT_CENTER, later.size.x)
	# Balken und Kurzwerte unten
	var by := y0 + 392.0
	_bar(Rect2(hx + 30, by, hero_w - 60, 16), p.hp / p.max_hp, Color(0.65, 0.12, 0.12), "Leben  %d / %d" % [p.hp, p.max_hp])
	_bar(Rect2(hx + 30, by + 22, hero_w - 60, 16), p.st / p.max_st, Color(0.75, 0.6, 0.15), "Ausdauer  %d / %d" % [p.st, p.max_st])
	var rows := [
		["Angriff", "%d" % p.attack_power()],
		["Tempo", "%d %%" % round(p.weapon_speed() * 100.0)],
		["Schutz", "%d %%" % round((1.0 - p.defense_mult()) * 100.0)],
		["Krit", "%d %%" % round(p.crit_chance() * 100.0)],
		["Leben", "%d" % p.max_hp],
		["Stärke", "%d" % p.str_total()],
	]
	var sy := by + 64.0
	for i in rows.size():
		var cx: float = hx + 34 + (i % 2) * (hero_w / 2.0 - 10)
		var ry: float = sy + (i / 2) * 24.0
		_t(Vector2(cx, ry), rows[i][0], 13, DIM)
		_t(Vector2(cx, ry), rows[i][1], 13, TXT, HORIZONTAL_ALIGNMENT_RIGHT, hero_w / 2.0 - 50)
	# --- Reisetasche ---
	var gx := hx + hero_w + gap
	var bag_h := 28.0 + (Data.INVENTORY_SIZE / COLS) * (CELL + 6) + 18.0
	_window(Rect2(gx, y0, bag_w, bag_h), "REISETASCHE", "%d / %d" % [p.inventory.size(), Data.INVENTORY_SIZE])
	for k in Data.INVENTORY_SIZE:
		var cr := Rect2(gx + 12 + (k % COLS) * (CELL + 6), y0 + 38 + (k / COLS) * (CELL + 6), CELL, CELL)
		rects.append(cr)
		_cell(cr, p.inventory[k] if k < p.inventory.size() else null, sel == NSLOT + k)
	# --- Gürtel: Tränke für den schnellen Griff ---
	var belt_y := y0 + bag_h + gap
	var belt_h := h - bag_h - gap
	_window(Rect2(gx, belt_y, bag_w, belt_h), "GÜRTEL", "Q = Heiltrank")
	var potions := ["heiltrank", "grosser_heiltrank", "krafttrank", "gifttrank"]
	for i in potions.size():
		var cr := Rect2(gx + 12 + i * (CELL + 14), belt_y + 40, CELL, CELL)
		var cnt: int = p.count_item(potions[i])
		var bit: Variant = null
		if cnt > 0:
			bit = {"id": potions[i], "rarity": 0, "count": cnt}
		_cell(cr, bit, false)
		if cnt <= 0:
			var tx := icon(potions[i])
			if tx != null:
				draw_texture_rect(tx, Rect2(cr.position + Vector2(9, 9), Vector2(CELL - 18, CELL - 18)), false, Color(1, 1, 1, 0.2))
	_t(Vector2(gx + 12, belt_y + belt_h - 14), "Tränke wirken über Benutzen (E) oder Q.", 11, DIM)
	# --- Beschreibung als Karte ---
	var dx0 := gx + bag_w + gap
	var dr := Rect2(dx0, y0, det_w, h)
	var it: Variant = item_at(sel)
	var rcol: Color = DIM
	if it != null:
		rcol = Data.RARITIES[int(it.get("rarity", 0))]["color"]
	_window(dr, "GEGENSTAND")
	if it == null:
		_t(Vector2(dx0, y0 + 80), "Leerer Platz.", 13, DIM, HORIZONTAL_ALIGNMENT_CENTER, det_w)
	else:
		# großes Bild mit Leuchten in Seltenheitsfarbe
		var hd := Rect2(dx0 + 8, y0 + 32, det_w - 16, 112)
		draw_rect(hd, Color(rcol.darkened(0.55), 0.55))
		draw_rect(Rect2(hd.position, Vector2(hd.size.x, 3)), rcol)
		var ic := Vector2(dx0 + det_w / 2.0, y0 + 88)
		for i in 5:
			draw_circle(ic, 46.0 - i * 7.0, Color(rcol, 0.05 + i * 0.03))
		var tx := icon(str(it["id"]))
		if tx != null:
			draw_texture_rect(tx, Rect2(ic - Vector2(36, 36), Vector2(72, 72)), false)
		var dy := y0 + 160.0
		draw_rect(Rect2(dx0 + 16, dy - 8, det_w - 32, 1), Color(rcol, 0.7))
		dy += 18.0
		for line in describe(it, sel < NSLOT):
			var lines: int = _wrap(Vector2(dx0 + 18, dy), line[0], line[2], line[1], det_w - 36)
			dy += (float(line[2]) + 7.0) * lines
	# --- Fußzeile ---
	var fy := y0 + h + 20.0
	if msg_t > 0.0:
		_t(Vector2(0, fy), msg, 14, Color(1, 0.9, 0.6, minf(1.0, msg_t)), HORIZONTAL_ALIGNMENT_CENTER, vs.x)
		fy += 18.0
	_t(Vector2(0, fy), "E / Enter / A: anlegen · ablegen · trinken     X / Entf: wegwerfen     Doppelklick / Rechtsklick: benutzen     I / Esc: schließen", 12, DIM, HORIZONTAL_ALIGNMENT_CENTER, vs.x)


# Text mit Zeilenumbruch, gibt die Zeilenzahl zurück
func _wrap(pos: Vector2, s: String, sz: int, col: Color, w: float) -> int:
	var words := s.split(" ")
	var line := ""
	var n := 0
	for wd in words:
		var test := wd if line == "" else line + " " + wd
		if line != "" and font.get_string_size(test, HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x > w:
			_t(pos + Vector2(0, n * (sz + 7)), line, sz, col)
			n += 1
			line = wd
		else:
			line = test
	_t(pos + Vector2(0, n * (sz + 7)), line, sz, col)
	return n + 1


# Zeilen für die Beschreibung: [Text, Farbe, Größe]
func describe(it, equipped: bool) -> Array:
	var p = main.player
	var d: Dictionary = Data.ITEMS.get(it["id"], {})
	var rar: int = int(it.get("rarity", 0))
	var out := []
	out.append([d.get("name", it["id"]), Data.RARITIES[rar]["color"], 16])
	var t: String = d.get("type", "")
	var kind: String = {"weapon": "Waffe", "head": "Kopf", "body": "Rüstung", "trinket": "Schmuck", "potion": "Trank", "material": "Material"}.get(t, "")
	if t in Data.SLOTS:
		kind += "  ·  " + Data.RARITIES[rar]["name"]
	out.append([kind, DIM, 12])
	# Vergleich mit dem, was gerade angelegt ist
	var cur = null
	if t in Data.SLOTS and not equipped:
		cur = p.equipment[t]
	if t == "weapon":
		out.append(["Fertigkeit: " + Data.SKILLS[d["skill"]]["name"], TXT, 13])
		out.append(_cmp("Schaden", p.item_stat(it, "dmg"), cur, "dmg", "%d", 1.0))
		out.append(_cmp("Tempo", d.get("speed", 1.0), cur, "speed", "%d %%", 100.0))
		out.append(_cmp("Reichweite", d.get("reach", 40.0), cur, "reach", "%d", 1.0))
		out.append(_cmp("Krit", p.item_stat(it, "crit"), cur, "crit", "%d %%", 100.0))
	for k in [["def", "Schutz", "%d %%", 100.0], ["hp", "Leben", "+%d", 1.0], ["strength", "Stärke", "+%d", 1.0],
			["agility", "Geschick", "+%d", 1.0], ["vitality", "Vitalität", "+%d", 1.0]]:
		if d.has(k[0]):
			out.append(_cmp(k[1], p.item_stat(it, k[0]), cur, k[0], k[2], k[3]))
	if d.has("speed") and t != "weapon":
		out.append(["Lauftempo %d" % d["speed"], Color(1, 0.6, 0.5), 13])
	if t == "potion" and d.has("heal"):
		out.append(["Heilt %d %% deines Lebens." % round(float(d.get("heal", 0.3)) * 100.0), TXT, 13])
		out.append(["Schnell trinken: Q / rechter Stick", DIM, 12])
	if t == "material":
		out.append(["Wird später zum Handeln und", DIM, 12])
		out.append(["Herstellen gebraucht.", DIM, 12])
	if d.has("note"):
		out.append([d["note"], DIM, 12])
	if d.has("req"):
		var ok: bool = p.str_total() >= int(d["req"])
		out.append(["Braucht Stärke %d" % d["req"], Color(0.6, 0.9, 0.6) if ok else Color(1, 0.45, 0.4), 13])
	out.append(["Wert: %d Gold" % roundi(float(d.get("value", 0)) * p.rarity_mult(it) * int(it.get("count", 1))), Color(1, 0.85, 0.3), 12])
	if equipped:
		out.append(["Angelegt", GOLD, 12])
	elif cur != null:
		out.append(["Vergleich mit: " + p.item_name(cur), DIM, 11])
	return out


func _cmp(label: String, v: float, cur, key: String, fmt: String, mul: float) -> Array:
	var s := label + "  " + fmt % roundi(v * mul)
	var col := TXT
	if cur != null:
		var cd: Dictionary = Data.ITEMS.get(cur["id"], {})
		var cv: float = main.player.item_stat(cur, key) if key != "speed" and key != "reach" else float(cd.get(key, 0.0))
		var diff := roundi((v - cv) * mul)
		if diff > 0:
			s += "   (+%d)" % diff
			col = Color(0.55, 0.95, 0.5)
		elif diff < 0:
			s += "   (%d)" % diff
			col = Color(1, 0.5, 0.45)
	return [s, col, 13]
