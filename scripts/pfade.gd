# Fenster „Pfade“ (Taste P, Controller: über das Menü).
# Zeigt alle Pfade, wie man sie betritt, Rang und Fortschritt, und ihre Fähigkeiten.
# Erlernte Fähigkeiten legt man auf die Plätze 5–8 der Leiste:
#   Enter/E/(A) = auf den nächsten Platz legen (nochmal = weiter, am Ende wieder herunter)
#   Tasten 5–8 = direkt auf diesen Platz.
extends Control

const Data = preload("res://scripts/data.gd")
const GOLD := Color(0.82, 0.7, 0.45)
const PURPLE := Color(0.78, 0.62, 1.0)
const BG := Color(0.05, 0.055, 0.08, 0.95)
const TXT := Color(0.93, 0.91, 0.86)
const DIM := Color(0.62, 0.6, 0.56)

var main
var font: Font
var open := false
var sel := 0
var rows := []      # [Art ("path"/"ab"), id]
var rects := []
var msg := ""
var msg_t := 0.0


func _ready() -> void:
	add_to_group("paths_ui")
	font = ThemeDB.fallback_font
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(delta: float) -> void:
	msg_t = maxf(0.0, msg_t - delta)
	if open:
		queue_redraw()


func open_paths() -> void:
	open = true
	sel = 0
	main.hud.help_open = false
	get_tree().paused = true


func close_paths() -> void:
	open = false
	get_tree().paused = false
	queue_redraw()


func _build_rows() -> void:
	rows.clear()
	for id in Data.PATH_ORDER:
		rows.append(["path", id])
		for ab in Data.PATHS[id]["abilities"]:
			rows.append(["ab", ab])


# Fähigkeit auf einen Platz legen. slot = -1: nächsten Platz nehmen
func assign(ab: String, slot: int = -1) -> void:
	var p = main.player
	if not p.ab.unlocked(ab):
		msg = "Noch nicht erlernt."
		msg_t = 2.5
		return
	var cur: int = p.path_slots.find(ab)
	if slot < 0:
		if cur < 0:
			slot = p.path_slots.find("")
			if slot < 0:
				slot = 0
		else:
			slot = cur + 1
	if cur >= 0:
		p.path_slots[cur] = ""
	if slot >= 4:
		msg = "%s von der Leiste genommen." % Data.PATH_ABILITIES[ab]["name"]
	else:
		p.path_slots[slot] = ab
		msg = "%s liegt auf Platz %d." % [Data.PATH_ABILITIES[ab]["name"], slot + 5]
	msg_t = 2.5


func _unhandled_input(ev: InputEvent) -> void:
	if not open:
		if ev.is_action_pressed("paths") and not main.hud.status_open and not main.hud.map_open and not main.player.downed:
			open_paths()
			get_viewport().set_input_as_handled()
		return
	get_viewport().set_input_as_handled()
	_build_rows()
	if ev is InputEventMouseButton and ev.pressed:
		for i in rects.size():
			if (rects[i] as Rect2).has_point(ev.position):
				if sel == i or ev.button_index == MOUSE_BUTTON_RIGHT:
					if rows[i][0] == "ab":
						assign(rows[i][1])
				sel = i
				return
		return
	if ev.is_action_pressed("paths") or ev.is_action_pressed("cancel") or ev.is_action_pressed("menu"):
		close_paths()
	elif ev.is_action_pressed("ui_up_alt") or ev.is_action_pressed("ui_up"):
		sel = wrapi(sel - 1, 0, rows.size())
	elif ev.is_action_pressed("ui_down_alt") or ev.is_action_pressed("ui_down"):
		sel = wrapi(sel + 1, 0, rows.size())
	elif ev.is_action_pressed("confirm") and rows[sel][0] == "ab":
		assign(rows[sel][1])
	elif rows[sel][0] == "ab":
		for k in 4:
			if ev.is_action_pressed("ability_%d" % (k + 5)):
				assign(rows[sel][1], k)


func _t(pos: Vector2, s: String, sz: int = 14, col: Color = TXT, align: int = HORIZONTAL_ALIGNMENT_LEFT, w: float = -1.0) -> void:
	draw_string(font, pos, s, align, w, sz, col)


func _wrap(pos: Vector2, s: String, sz: int, col: Color, w: float) -> float:
	var line := ""
	var y := pos.y
	for wd in s.split(" "):
		var test: String = wd if line == "" else line + " " + wd
		if line != "" and font.get_string_size(test, HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x > w:
			_t(Vector2(pos.x, y), line, sz, col)
			y += sz + 6
			line = wd
		else:
			line = test
	_t(Vector2(pos.x, y), line, sz, col)
	return y + sz + 6


func _draw() -> void:
	rects.clear()
	if not open or main == null:
		return
	_build_rows()
	var p = main.player
	var vs := get_viewport_rect().size
	draw_rect(Rect2(Vector2.ZERO, vs), Color(0, 0, 0, 0.55))
	var r := Rect2(vs.x / 2 - 520, vs.y / 2 - 320, 1040, 640)
	draw_rect(r, BG)
	draw_rect(r, Color(PURPLE, 0.7), false, 1.5)
	_t(Vector2(r.position.x, r.position.y + 38), "P F A D E", 22, PURPLE, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
	_t(Vector2(r.position.x, r.position.y + 60), "Titel: " + p.title(), 14, GOLD, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
	draw_line(Vector2(r.position.x + 40, r.position.y + 72), Vector2(r.end.x - 40, r.position.y + 72), Color(PURPLE, 0.35), 1.0)
	# Liste links
	var lx := r.position.x + 36.0
	var y := r.position.y + 86.0
	for i in rows.size():
		var kind: String = rows[i][0]
		var id: String = rows[i][1]
		var h := 26.0 if kind == "path" else 20.0
		if kind == "path" and i > 0:
			y += 6.0
		var rr := Rect2(lx, y, 440, h)
		rects.append(rr)
		if i == sel:
			draw_rect(rr, Color(PURPLE, 0.16))
			draw_rect(rr, Color(PURPLE, 0.6), false, 1.0)
		if kind == "path":
			var rank: int = p.path_rank(id)
			_t(Vector2(rr.position.x + 8, rr.position.y + 20), Data.PATHS[id]["name"], 16, TXT if rank > 0 else DIM)
			_t(Vector2(rr.position.x + 160, rr.position.y + 20), Data.PATHS[id]["family"], 11, DIM)
			_t(Vector2(rr.position.x, rr.position.y + 20), ("Rang %d" % rank) if rank > 0 else "nicht betreten", 13, PURPLE if rank > 0 else DIM, HORIZONTAL_ALIGNMENT_RIGHT, rr.size.x - 8)
		else:
			var a: Dictionary = Data.PATH_ABILITIES[id]
			var ok: bool = p.ab.unlocked(id)
			_t(Vector2(rr.position.x + 28, rr.position.y + 16), a["name"], 13, TXT if ok else Color(DIM, 0.7))
			var slot: int = p.path_slots.find(id)
			var tag := ("Platz %d" % (slot + 5)) if slot >= 0 else (("Rang %d" % a["rank"]) if not ok else "")
			_t(Vector2(rr.position.x, rr.position.y + 16), tag, 12, GOLD if slot >= 0 else DIM, HORIZONTAL_ALIGNMENT_RIGHT, rr.size.x - 8)
		y += h
	_t(Vector2(lx, r.end.y - 58), "Weitere %d Pfade warten irgendwo in der Welt …" % (Data.PATHS_PLANNED - Data.PATHS.size()), 12, Color(PURPLE, 0.7))
	# Beschreibung rechts
	var dx := r.position.x + 510.0
	var dw := 480.0
	var dy := r.position.y + 104.0
	var row: Array = rows[sel]
	var pid: String = row[1] if row[0] == "path" else Data.PATH_ABILITIES[row[1]]["path"]
	var pd: Dictionary = Data.PATHS[pid]
	var rank2: int = p.path_rank(pid)
	_t(Vector2(dx, dy), pd["name"].to_upper(), 18, PURPLE)
	dy += 26.0
	_t(Vector2(dx, dy), "Familie: " + pd["family"], 12, DIM)
	dy += 26.0
	_t(Vector2(dx, dy), "So betrittst du diesen Pfad:", 12, GOLD)
	dy += 20.0
	dy = _wrap(Vector2(dx, dy), pd["how"], 14, TXT, dw)
	dy += 6.0
	var ranks: Array = pd["ranks"]
	var pts: int = p.path_points(pid)
	var next: int = int(ranks[mini(rank2, ranks.size() - 1)])
	var txt := "Rang %d  ·  %d / %d Punkte" % [rank2, pts, next] if rank2 < ranks.size() else "Rang %d  ·  höchster Rang (vorerst)" % rank2
	_t(Vector2(dx, dy), txt, 13, TXT)
	dy += 10.0
	draw_rect(Rect2(dx, dy, dw, 6), Color(0.15, 0.15, 0.18))
	draw_rect(Rect2(dx, dy, dw * clampf(float(pts) / float(next), 0.0, 1.0), 6), PURPLE)
	dy += 30.0
	_t(Vector2(dx, dy), "Auch jede Nutzung einer Pfad-Fähigkeit bringt 1 Punkt.", 11, DIM)
	dy += 30.0
	if row[0] == "ab":
		var a2: Dictionary = Data.PATH_ABILITIES[row[1]]
		_t(Vector2(dx, dy), a2["name"], 17, TXT)
		dy += 24.0
		dy = _wrap(Vector2(dx, dy), a2["desc"], 14, TXT, dw)
		var info := "Ab Rang %d  ·  Abklingzeit %d s" % [a2["rank"], a2["cd"]]
		if float(a2["cost"]) > 0.0:
			info += "  ·  %d Ausdauer" % int(a2["cost"])
		_t(Vector2(dx, dy + 4), info, 12, DIM)
		dy += 34.0
		if p.ab.unlocked(row[1]):
			_t(Vector2(dx, dy), "Enter / (A): auf die Leiste legen  ·  Tasten 5–8: direkt auf diesen Platz", 12, GOLD)
		else:
			_t(Vector2(dx, dy), "Noch nicht erlernt.", 12, Color(1, 0.55, 0.45))
	draw_line(Vector2(r.position.x + 40, r.end.y - 40), Vector2(r.end.x - 40, r.end.y - 40), Color(PURPLE, 0.35), 1.0)
	var foot := msg if msg_t > 0.0 else "W/S: wählen  ·  Enter / (A): Fähigkeit auf die Leiste  ·  Doppelklick: auf die Leiste  ·  P / Esc: schließen"
	_t(Vector2(r.position.x, r.end.y - 16), foot, 12, Color(1, 0.9, 0.6) if msg_t > 0.0 else DIM, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
