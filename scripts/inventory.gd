# Inventar und Ausrüstung (I / Controller Y).
# Links die 4 Ausrüstungsplätze, rechts 30 Taschenplätze, unten die Beschreibung mit Vergleich.
# Steuerung: Pfeile/WASD/Stick wählen · E/Enter/A anlegen, ablegen, trinken · X/Entf wegwerfen · I/Esc/B schließen
# Maus: Linksklick wählen, Doppelklick oder Rechtsklick benutzen.
extends Control

const Data = preload("res://scripts/data.gd")
const GOLD := Color(0.82, 0.7, 0.45)
const BG := Color(0.05, 0.055, 0.08, 0.94)
const TXT := Color(0.93, 0.91, 0.86)
const DIM := Color(0.62, 0.6, 0.56)
const COLS := 6
const CELL := 62.0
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


func _move(dx: int, dy: int) -> void:
	if sel < NSLOT:
		if dy != 0:
			sel = clampi(sel + dy, 0, NSLOT - 1)
		elif dx > 0:
			sel = NSLOT + mini(sel, 4) * COLS
		return
	var k := sel - NSLOT
	var col := k % COLS
	var row := k / COLS
	if dx < 0 and col == 0:
		sel = clampi(row, 0, NSLOT - 1)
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
		return
	if ev is InputEventMouseButton and ev.pressed:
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


func _draw() -> void:
	rects.clear()
	if not open or main == null:
		return
	var p = main.player
	var vs := get_viewport_rect().size
	draw_rect(Rect2(Vector2.ZERO, vs), Color(0, 0, 0, 0.55))
	var r := Rect2(vs.x / 2 - 540, vs.y / 2 - 310, 1080, 620)
	draw_rect(r, BG)
	draw_rect(r, Color(GOLD, 0.7), false, 1.5)
	var x0 := r.position.x
	var y0 := r.position.y
	_t(Vector2(x0, y0 + 38), "I N V E N T A R", 22, GOLD, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
	draw_line(Vector2(x0 + 40, y0 + 54), Vector2(r.end.x - 40, y0 + 54), Color(GOLD, 0.35), 1.0)
	# Ausrüstung
	var ex := x0 + 44.0
	var ey := y0 + 80.0
	_t(Vector2(ex, ey), "AUSRÜSTUNG", 13, GOLD)
	ey += 14.0
	for i in NSLOT:
		var slot: String = Data.SLOTS[i]
		var cr := Rect2(ex, ey + i * (CELL + 12), CELL, CELL)
		rects.append(cr)
		var it = p.equipment[slot]
		_cell(cr, it, sel == i, Data.SLOT_NAMES[slot])
		_t(Vector2(ex + CELL + 12, cr.position.y + 22), Data.SLOT_NAMES[slot], 12, DIM)
		if it != null:
			_t(Vector2(ex + CELL + 12, cr.position.y + 42), p.item_name(it), 13, Data.RARITIES[int(it["rarity"])]["color"], HORIZONTAL_ALIGNMENT_LEFT, 200)
		else:
			_t(Vector2(ex + CELL + 12, cr.position.y + 42), "—", 13, DIM)
	# Kurzwerte unter der Ausrüstung
	var sy := ey + NSLOT * (CELL + 12) + 14.0
	var rows := [
		["Angriff", "%d" % p.attack_power()],
		["Tempo", "%d %%" % round(p.weapon_speed() * 100.0)],
		["Schutz", "%d %%" % round((1.0 - p.defense_mult()) * 100.0)],
		["Leben", "%d" % p.max_hp],
		["Gold", "%d" % p.gold],
	]
	for row in rows:
		_t(Vector2(ex, sy), row[0], 13, DIM)
		_t(Vector2(ex + 110, sy), row[1], 13, TXT)
		sy += 20.0
	# Tasche
	var gx := x0 + 320.0
	var gy := y0 + 80.0
	_t(Vector2(gx, gy), "TASCHE", 13, GOLD)
	_t(Vector2(gx, gy), "%d / %d" % [p.inventory.size(), Data.INVENTORY_SIZE], 12, DIM, HORIZONTAL_ALIGNMENT_RIGHT, COLS * (CELL + 6) - 6)
	gy += 14.0
	for k in Data.INVENTORY_SIZE:
		var cr := Rect2(gx + (k % COLS) * (CELL + 6), gy + (k / COLS) * (CELL + 6), CELL, CELL)
		rects.append(cr)
		_cell(cr, p.inventory[k] if k < p.inventory.size() else null, sel == NSLOT + k)
	# Beschreibung
	var dx := gx + COLS * (CELL + 6) + 14.0
	var dy := y0 + 80.0
	_t(Vector2(dx, dy), "BESCHREIBUNG", 13, GOLD)
	dy += 26.0
	var it = item_at(sel)
	var dw := r.end.x - 30.0 - dx
	if it == null:
		_t(Vector2(dx, dy), "Leerer Platz.", 13, DIM)
	else:
		for line in describe(it, sel < NSLOT):
			var lines: int = _wrap(Vector2(dx, dy), line[0], line[2], line[1], dw)
			dy += (float(line[2]) + 7.0) * lines
	# Fußzeile
	draw_line(Vector2(x0 + 40, r.end.y - 52), Vector2(r.end.x - 40, r.end.y - 52), Color(GOLD, 0.35), 1.0)
	if msg_t > 0.0:
		_t(Vector2(x0, r.end.y - 30), msg, 14, Color(1, 0.9, 0.6, minf(1.0, msg_t)), HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
	_t(Vector2(x0, r.end.y - 12), "E / Enter / A: anlegen · ablegen · trinken     X / Entf: wegwerfen     Doppelklick / Rechtsklick: benutzen     I / Esc: schließen", 12, DIM, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)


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
	if t == "potion":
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
