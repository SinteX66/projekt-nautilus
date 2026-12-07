# Pausenmenü (Esc / Start) mit Einstellungen. Steuerbar mit Tastatur, Maus und Controller.
extends Control

const Settings = preload("res://scripts/settings.gd")
const GOLD := Color(0.82, 0.7, 0.45)
const BG := Color(0.05, 0.055, 0.08, 0.92)
const TXT := Color(0.93, 0.91, 0.86)
const DIM := Color(0.62, 0.6, 0.56)

var main
var font: Font
var open := false
var page := "main"      # "main" oder "settings"
var sel := 0
var confirm_new := false
var row_rects := []
var flash_msg := ""
var flash_t := 0.0


func _ready() -> void:
	add_to_group("pause_menu")
	font = ThemeDB.fallback_font
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(delta: float) -> void:
	flash_t = maxf(0.0, flash_t - delta)
	if open:
		queue_redraw()
	elif row_rects.size() > 0:
		row_rects.clear()
		queue_redraw()


func open_menu() -> void:
	open = true
	page = "main"
	sel = 0
	confirm_new = false
	main.hud.help_open = false
	get_tree().paused = true


func close_menu() -> void:
	open = false
	get_tree().paused = false
	Settings.save_file()


# ---------- Einträge ----------
func _rows() -> Array:
	if page == "main":
		return [
			["Weiterspielen", ""],
			["Einstellungen", ""],
			["Pfade und Fähigkeiten", ""],
			["Aussehen ändern", ""],
			["Steuerung anzeigen", ""],
			["Spiel speichern", ""],
			["Neues Spiel" if not confirm_new else "Wirklich neu anfangen? Fortschritt wird gelöscht!", ""],
			["Spiel beenden", ""],
		]
	var v := Settings.values
	return [
		["Grafikqualität", Settings.QUALITY_NAMES[int(v["quality"])]],
		["Tiefenunschärfe", "An" if v["dof"] else "Aus"],
		["Kamerawackeln bei Treffern", "An" if v["shake"] else "Aus"],
		["Vollbild", "An" if v["fullscreen"] else "Aus"],
		["Lautstärke", "%d %%" % int(v["volume"])],
		["Perfekt-Block-Hinweis", "An" if v["hint"] else "Aus"],
		["Schadenszahlen", "An" if v["numbers"] else "Aus"],
		["Länge eines Tages", Settings.DAY_NAMES[int(v["day"])]],
		["Ansicht", "HD-2D" if main.hd else "Alte Draufsicht"],
		["Figuren atmen im Stand", "An" if v.get("idle_anim", false) else "Aus"],
		["Zurück", ""],
	]


func _activate(i: int) -> void:
	if page == "main":
		match i:
			0:
				close_menu()
			1:
				page = "settings"
				sel = 0
			2:
				close_menu()
				main.pfade.open_paths()
			3:
				close_menu()
				main.creation.open_editor(true)
			4:
				close_menu()
				main.hud.help_open = true
				main.hud.help_auto = 0.0
			5:
				main.save_game()
				flash_msg = "Gespeichert."
				flash_t = 2.0
			6:
				if confirm_new:
					open = false
					main.new_game_t = 1.0
					main.request_new_game()
				else:
					confirm_new = true
			7:
				main.save_game()
				get_tree().quit()
		return
	if i == _rows().size() - 1:
		page = "main"
		sel = 1
		Settings.save_file()
		return
	_change(i, 1)


# Wert ändern: dir = +1 (rechts) oder −1 (links)
func _change(i: int, dir: int) -> void:
	if page != "settings":
		return
	var v := Settings.values
	match i:
		0:
			v["quality"] = wrapi(int(v["quality"]) + dir, 0, 3)
		1:
			v["dof"] = not v["dof"]
		2:
			v["shake"] = not v["shake"]
		3:
			v["fullscreen"] = not v["fullscreen"]
		4:
			v["volume"] = clampi(int(v["volume"]) + dir * 10, 0, 100)
		5:
			v["hint"] = not v["hint"]
		6:
			v["numbers"] = not v["numbers"]
		7:
			v["day"] = wrapi(int(v["day"]) + dir, 0, 3)
		8:
			main.set_hd(not main.hd)
		9:
			v["idle_anim"] = not v.get("idle_anim", false)
		_:
			return
	Settings.apply(main)


# ---------- Eingabe ----------
func _unhandled_input(ev: InputEvent) -> void:
	if not open:
		if ev.is_action_pressed("menu") and not main.hud.status_open and not main.hud.map_open:
			if main.hud.help_open:
				main.hud.help_open = false
			else:
				open_menu()
			get_viewport().set_input_as_handled()
		return
	get_viewport().set_input_as_handled()
	var rows := _rows()
	if ev is InputEventMouseMotion:
		for i in row_rects.size():
			if (row_rects[i] as Rect2).has_point(ev.position):
				sel = i
		return
	if ev is InputEventMouseButton and ev.pressed:
		for i in row_rects.size():
			if (row_rects[i] as Rect2).has_point(ev.position):
				sel = i
				if ev.button_index == MOUSE_BUTTON_RIGHT:
					_change(i, -1)
				else:
					_activate(i)
				return
		return
	if ev.is_action_pressed("cancel") or ev.is_action_pressed("menu"):
		if page == "settings":
			page = "main"
			sel = 1
			Settings.save_file()
		else:
			close_menu()
	elif ev.is_action_pressed("ui_up_alt"):
		sel = (sel - 1 + rows.size()) % rows.size()
		confirm_new = false
	elif ev.is_action_pressed("ui_down_alt"):
		sel = (sel + 1) % rows.size()
		confirm_new = false
	elif ev.is_action_pressed("ui_left_alt"):
		_change(sel, -1)
	elif ev.is_action_pressed("ui_right_alt"):
		_change(sel, 1)
	elif ev.is_action_pressed("confirm"):
		_activate(sel)


# ---------- Zeichnen ----------
func _draw() -> void:
	if not open:
		return
	var vs := get_viewport_rect().size
	draw_rect(Rect2(Vector2.ZERO, vs), Color(0, 0, 0, 0.6))
	var rows := _rows()
	var w := 560.0
	var h := 120.0 + rows.size() * 34.0
	var r := Rect2(vs.x / 2 - w / 2, vs.y / 2 - h / 2, w, h)
	draw_rect(r, BG)
	draw_rect(r, GOLD, false, 1.5)
	draw_rect(r.grow(-4), Color(GOLD, 0.3), false, 1.0)
	var title := "P A U S E" if page == "main" else "E I N S T E L L U N G E N"
	draw_string(font, Vector2(r.position.x, r.position.y + 40), title, HORIZONTAL_ALIGNMENT_CENTER, w, 22, GOLD)
	draw_line(Vector2(r.position.x + 40, r.position.y + 56), Vector2(r.end.x - 40, r.position.y + 56), Color(GOLD, 0.5), 1.0)
	row_rects.clear()
	var y := r.position.y + 76.0
	for i in rows.size():
		var rr := Rect2(r.position.x + 30, y, w - 60, 30)
		row_rects.append(rr)
		var active := i == sel
		if active:
			draw_rect(rr, Color(GOLD, 0.16))
			draw_rect(rr, Color(GOLD, 0.6), false, 1.0)
		var label: String = rows[i][0]
		var col := TXT if active else Color(TXT, 0.8)
		if page == "main" and i == 6 and confirm_new:
			col = Color(1, 0.5, 0.4)
		if rows[i][1] == "":
			draw_string(font, Vector2(rr.position.x, rr.position.y + 21), label, HORIZONTAL_ALIGNMENT_CENTER, rr.size.x, 16, col)
		else:
			draw_string(font, Vector2(rr.position.x + 14, rr.position.y + 21), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, col)
			var val: String = rows[i][1]
			var vt := ("◀  %s  ▶" % val) if active else val
			draw_string(font, Vector2(rr.position.x, rr.position.y + 21), vt, HORIZONTAL_ALIGNMENT_RIGHT, rr.size.x - 14, 15, GOLD)
		y += 34.0
	var foot := "W/S oder Steuerkreuz: wählen   ·   A/D: ändern   ·   Enter / (A): bestätigen   ·   Esc / (B): zurück"
	if flash_t > 0.0:
		foot = flash_msg
	draw_string(font, Vector2(r.position.x, r.end.y - 16), foot, HORIZONTAL_ALIGNMENT_CENTER, w, 11, DIM)
