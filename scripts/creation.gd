# Charakter-Editor: Name, Geschlecht, Rasse, Frisur, Bart und Farben.
# Erscheint beim neuen Spiel. Über das Menü („Aussehen ändern“) später erneut aufrufbar,
# dann ist nur die Rasse fest (sie bestimmt Startwerte).
# Steuerung: W/S bzw. Steuerkreuz wählen · A/D ändern · Enter/(A) bestätigen. Maus: auf ◀ ▶ klicken.
extends Control

const Data = preload("res://scripts/data.gd")
const HeroLook = preload("res://scripts/hero_look.gd")
const LpcLook = preload("res://scripts/lpc_look.gd")
const GOLD := Color(0.82, 0.7, 0.45)
const BG := Color(0.05, 0.055, 0.08, 0.96)
const TXT := Color(0.93, 0.91, 0.86)
const DIM := Color(0.62, 0.6, 0.56)
const NAMES := {
	"mensch": {"m": ["Aldric", "Bran", "Corwin", "Edric", "Garreth", "Rowan"], "w": ["Alina", "Brena", "Elsa", "Ilka", "Maren", "Seraphine"]},
	"elf": {"m": ["Aelion", "Caelir", "Faenor", "Ithil", "Lethril", "Thalion"], "w": ["Aerin", "Elanwe", "Ithiel", "Lirael", "Nimwen", "Sylwen"]},
	"zwerg": {"m": ["Balrik", "Durgan", "Grimbald", "Korrin", "Thrain", "Urgrim"], "w": ["Brunhild", "Dagna", "Helga", "Kathra", "Runa", "Thora"]},
}
const ROW_NAMES := ["Name", "Geschlecht", "Rasse", "Frisur", "Haarfarbe", "Bart", "Hautfarbe", "Augenfarbe", "Umhangfarbe", "Zufällig", "START"]

var main
var font: Font
var open := false
var edit_mode := false   # true = aus dem Menü (Rasse fest)
var sel := 1
var race := "mensch"
var look := HeroLook.default_look()
var name_edit: LineEdit
var rects := []
var anim := 0.0


func _ready() -> void:
	font = ThemeDB.fallback_font
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	name_edit = LineEdit.new()
	name_edit.max_length = 18
	name_edit.visible = false
	name_edit.add_theme_font_size_override("font_size", 16)
	name_edit.text_submitted.connect(func(_t): name_edit.release_focus(); sel = 1)
	add_child(name_edit)


func open_editor(edit: bool) -> void:
	open = true
	edit_mode = edit
	sel = 1
	var p = main.player
	race = p.race
	look = p.look.duplicate()
	name_edit.text = p.display_name if edit or p.display_name != Data.PLAYER["name"] else _random_name()
	name_edit.visible = true
	main.hud.help_open = false
	get_tree().paused = true


func _random_name() -> String:
	var list: Array = NAMES[race][look["gender"]]
	return list[randi() % list.size()]


func finish() -> void:
	var p = main.player
	var n := name_edit.text.strip_edges()
	p.display_name = n if n != "" else Data.PLAYER["name"]
	p.look = look.duplicate()
	if not edit_mode:
		p.apply_race(race)
	open = false
	name_edit.visible = false
	name_edit.release_focus()
	get_tree().paused = false
	if not edit_mode:
		main.hud.help_open = true
		main.hud.help_auto = 16.0
		main.log_msg("%s, %s, erwacht in einer fremden Welt." % [p.display_name, Data.RACES[race]["name"]], Color(1, 0.9, 0.7))
	else:
		main.log_msg("Aussehen geändert.", DIM)
	main.save_game()
	queue_redraw()


func _process(delta: float) -> void:
	if open:
		anim += delta
		queue_redraw()


# ---------- Werte ändern ----------
func _cycle(arr_size: int, cur: int, dir: int) -> int:
	return wrapi(cur + dir, 0, arr_size)


func change(row: int, dir: int) -> void:
	match row:
		0:
			name_edit.grab_focus()
		1:
			var was_default: bool = name_edit.text in NAMES[race][look["gender"]]
			look["gender"] = "w" if look["gender"] == "m" else "m"
			if look["gender"] == "w":
				look["beard"] = 0   # Bart nur bei Männern
			if was_default:
				name_edit.text = _random_name()
		2:
			if edit_mode:
				return
			var was_default2: bool = name_edit.text in NAMES[race][look["gender"]]
			race = Data.RACE_ORDER[_cycle(Data.RACE_ORDER.size(), Data.RACE_ORDER.find(race), dir)]
			if was_default2:
				name_edit.text = _random_name()
		3:
			look["hair"] = _cycle(HeroLook.HAIR.size(), look["hair"], dir)
		4:
			look["hair_color"] = _cycle(HeroLook.HAIR_COLORS.size(), look["hair_color"], dir)
		5:
			if look["gender"] == "m":
				look["beard"] = _cycle(HeroLook.BEARDS.size(), look["beard"], dir)
		6:
			look["skin"] = _cycle(HeroLook.SKIN.size(), look["skin"], dir)
		7:
			look["eyes"] = _cycle(HeroLook.EYE_COLORS.size(), look["eyes"], dir)
		8:
			look["cape"] = _cycle(HeroLook.CAPE_COLORS.size(), look["cape"], dir)
		9:
			look = HeroLook.random_look()
			if not edit_mode:
				race = Data.RACE_ORDER[randi() % Data.RACE_ORDER.size()]
			name_edit.text = _random_name()
		10:
			finish()


func value(row: int) -> String:
	match row:
		1:
			return HeroLook.GENDER_NAMES[look["gender"]]
		2:
			return Data.RACES[race]["name"] + ("  (fest)" if edit_mode else "")
		3:
			return HeroLook.HAIR_NAMES[HeroLook.HAIR[look["hair"]]]
		4:
			return HeroLook.HAIR_COLORS[look["hair_color"]][0]
		5:
			if look["gender"] == "w":
				return "—"
			return HeroLook.BEARD_NAMES[HeroLook.BEARDS[look["beard"]]]
		6:
			return HeroLook.SKIN[look["skin"]][0]
		7:
			return HeroLook.EYE_COLORS[look["eyes"]][0]
		8:
			return HeroLook.CAPE_COLORS[look["cape"]][0]
	return ""


func _unhandled_input(ev: InputEvent) -> void:
	if not open:
		return
	get_viewport().set_input_as_handled()
	if name_edit.has_focus():
		if ev.is_action_pressed("ui_cancel") or (ev is InputEventMouseButton and ev.pressed):
			name_edit.release_focus()
		return
	if ev is InputEventMouseMotion:
		for i in rects.size():
			if (rects[i] as Rect2).has_point(ev.position):
				sel = i
		return
	if ev is InputEventMouseButton and ev.pressed and ev.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
		for i in rects.size():
			var r: Rect2 = rects[i]
			if r.has_point(ev.position):
				sel = i
				var dir := -1 if (ev.position.x < r.position.x + r.size.x * 0.55 or ev.button_index == MOUSE_BUTTON_RIGHT) else 1
				change(i, dir)
				return
		return
	if ev.is_action_pressed("ui_up_alt") or ev.is_action_pressed("ui_up"):
		sel = wrapi(sel - 1, 0, ROW_NAMES.size())
	elif ev.is_action_pressed("ui_down_alt") or ev.is_action_pressed("ui_down"):
		sel = wrapi(sel + 1, 0, ROW_NAMES.size())
	elif ev.is_action_pressed("ui_left_alt") or ev.is_action_pressed("ui_left"):
		if sel >= 1 and sel <= 8:
			change(sel, -1)
	elif ev.is_action_pressed("ui_right_alt") or ev.is_action_pressed("ui_right"):
		if sel >= 1 and sel <= 8:
			change(sel, 1)
	elif ev.is_action_pressed("confirm"):
		change(sel, 1)
	elif edit_mode and (ev.is_action_pressed("cancel") or ev.is_action_pressed("menu")):
		open = false
		name_edit.visible = false
		get_tree().paused = false


# ---------- Zeichnen ----------
func _t(pos: Vector2, s: String, sz: int = 14, col: Color = TXT, align: int = HORIZONTAL_ALIGNMENT_LEFT, w: float = -1.0) -> void:
	draw_string(font, pos, s, align, w, sz, col)


func _race_lines() -> Array:
	var rd: Dictionary = Data.RACES[race]
	var parts := []
	var names := {"strength": "Stärke", "vitality": "Vitalität", "agility": "Geschick"}
	for k in ["strength", "vitality", "agility"]:
		var v: int = int(rd["bonus"].get(k, 0))
		if v != 0:
			parts.append("%s %+d" % [names[k], v])
	if float(rd["hp"]) != 0.0:
		parts.append("Leben %+d" % int(rd["hp"]))
	if float(rd["speed"]) != 0.0:
		parts.append("Tempo %+d" % int(rd["speed"]))
	if float(rd["skill_rate"]) != 1.0:
		parts.append("Fertigkeiten +%d %%" % roundi((float(rd["skill_rate"]) - 1.0) * 100.0))
	var sk := []
	for id in rd["skills"]:
		sk.append("%s %d" % [Data.SKILLS[id]["name"], rd["skills"][id]])
	return [rd["desc"], "  ·  ".join(parts), ("Startet mit: " + ", ".join(sk)) if sk.size() > 0 else ""]


# Text in Zeilen aufteilen, die in die Breite passen
func _split(s: String, sz: int, w: float) -> Array:
	var out := []
	var line := ""
	for wd in s.split(" "):
		var test: String = wd if line == "" else line + " " + wd
		if line != "" and font.get_string_size(test, HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x > w:
			out.append(line)
			line = wd
		else:
			line = test
	out.append(line)
	return out


func _draw() -> void:
	rects.clear()
	if not open:
		return
	var vs := get_viewport_rect().size
	draw_rect(Rect2(Vector2.ZERO, vs), Color(0.02, 0.02, 0.03, 0.92 if not edit_mode else 0.7))
	var r := Rect2(vs.x / 2 - 520, vs.y / 2 - 320, 1040, 640)
	draw_rect(r, BG)
	draw_rect(r, GOLD, false, 1.5)
	draw_rect(r.grow(-4), Color(GOLD, 0.3), false, 1.0)
	var title := "W I E D E R G E B U R T" if not edit_mode else "A U S S E H E N"
	_t(Vector2(r.position.x, r.position.y + 42), title, 24, GOLD, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
	var sub := "Wer wirst du in dieser Welt sein?" if not edit_mode else "Die Rasse bleibt, alles andere kannst du ändern."
	_t(Vector2(r.position.x, r.position.y + 66), sub, 14, DIM, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
	draw_line(Vector2(r.position.x + 40, r.position.y + 80), Vector2(r.end.x - 40, r.position.y + 80), Color(GOLD, 0.4), 1.0)
	# Vorschau: großer Held auf einem Lichtkreis, läuft auf der Stelle
	var lpc: bool = LpcLook.available()
	var tex: Texture2D = LpcLook.sheet(race, look) if lpc else HeroLook.texture(race, look)
	var scale := 8.0
	var center := Vector2(r.position.x + 250, r.position.y + 330)
	draw_set_transform(center + Vector2(0, 128), 0, Vector2(1, 0.3))
	draw_circle(Vector2.ZERO, 110, Color(GOLD, 0.08))
	draw_circle(Vector2.ZERO, 70, Color(0, 0, 0, 0.35))
	draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)
	if lpc:
		# läuft auf der Stelle, Blick zum Spieler
		var lf: int = LpcLook.frame_index(LpcLook.A_WALK, 2, int(anim * 9.0) % 8)
		var ls := 5.0
		var lsrc := Rect2((lf % LpcLook.COLS) * LpcLook.F, (lf / LpcLook.COLS) * LpcLook.F, LpcLook.F, LpcLook.F)
		draw_texture_rect_region(tex, Rect2(center + Vector2(-32.0 * ls, 128.0 - float(LpcLook.FOOT) * ls), Vector2(64, 64) * ls), lsrc)
	else:
		var frame := int(anim * 5.0) % 4
		var src := Rect2(frame * 26, 0, 26, 36)
		draw_texture_rect_region(tex, Rect2(center - Vector2(13, 20) * scale, Vector2(26, 36) * scale), src)
	# Rassenbeschreibung unter der Vorschau
	var y := r.position.y + 512.0
	_t(Vector2(r.position.x + 40, y), Data.RACES[race]["name"].to_upper(), 16, GOLD, HORIZONTAL_ALIGNMENT_CENTER, 420)
	y += 24.0
	var lines := _race_lines()
	for k in lines.size():
		var line: String = lines[k]
		if line == "":
			continue
		for part in _split(line, 12, 420.0):
			_t(Vector2(r.position.x + 40, y), part, 12, TXT if k == 0 else DIM, HORIZONTAL_ALIGNMENT_CENTER, 420)
			y += 18.0
	# Auswahl-Zeilen rechts
	var x0 := r.position.x + 500.0
	var w := 500.0
	y = r.position.y + 100.0
	for i in ROW_NAMES.size():
		var rh := 38.0 if i < 9 else 44.0
		if i == 9:
			y += 10.0
		var rr := Rect2(x0, y, w, rh - 6)
		rects.append(rr)
		var active := i == sel
		if active:
			draw_rect(rr, Color(GOLD, 0.16))
			draw_rect(rr, Color(GOLD, 0.6), false, 1.0)
		if i == 0:
			_t(Vector2(rr.position.x + 14, rr.position.y + 22), "Name", 15, TXT)
			name_edit.position = Vector2(rr.position.x + 170, rr.position.y + 2)
			name_edit.size = Vector2(rr.size.x - 184, rr.size.y - 4)
		elif i >= 9:
			var label := "Zufällig würfeln" if i == 9 else ("ABENTEUER BEGINNEN" if not edit_mode else "FERTIG")
			_t(Vector2(rr.position.x, rr.position.y + 25), label, 17 if i == 10 else 15, GOLD if i == 10 else TXT, HORIZONTAL_ALIGNMENT_CENTER, rr.size.x)
		else:
			var locked: bool = (i == 2 and edit_mode) or (i == 5 and look["gender"] == "w")
			_t(Vector2(rr.position.x + 14, rr.position.y + 22), ROW_NAMES[i], 15, TXT if not locked else DIM)
			var val := value(i)
			var vt := ("◀   %s   ▶" % val) if (active and not locked) else val
			_t(Vector2(rr.position.x, rr.position.y + 22), vt, 15, GOLD if not locked else DIM, HORIZONTAL_ALIGNMENT_RIGHT, rr.size.x - 14)
			# Farbfeld bei Farben
			var sw = null
			match i:
				4: sw = HeroLook.HAIR_COLORS[look["hair_color"]][1]
				6: sw = HeroLook.SKIN[look["skin"]][1]
				7: sw = HeroLook.EYE_COLORS[look["eyes"]][1]
				8: sw = HeroLook.CAPE_COLORS[look["cape"]][1]
			if sw != null:
				var sq := Rect2(rr.position.x + 140, rr.position.y + 8, 16, 16)
				draw_rect(sq, sw)
				draw_rect(sq, Color(0, 0, 0, 0.8), false, 1.0)
		y += rh
	_t(Vector2(r.position.x, r.end.y - 16), "W/S oder Steuerkreuz: wählen   ·   A/D: ändern   ·   Enter / (A): bestätigen   ·   Maus: auf eine Zeile klicken (links = zurück, rechts = weiter)", 11, DIM, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
