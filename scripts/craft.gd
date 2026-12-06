# Handwerks-Fenster am Alchemietisch oder Amboss (E im Dorf).
# Links die Rezepte, rechts Zutaten und Ergebnis. Enter/E/(A) stellt her.
extends Control

const Data = preload("res://scripts/data.gd")
const GOLD := Color(0.82, 0.7, 0.45)
const GREEN := Color(0.55, 0.9, 0.6)
const BG := Color(0.05, 0.055, 0.08, 0.95)
const TXT := Color(0.93, 0.91, 0.86)
const DIM := Color(0.62, 0.6, 0.56)

var main
var font: Font
var open := false
var station := "alchemie"
var sel := 0
var rects := []
var msg := ""
var msg_t := 0.0
var icons := {}


func _ready() -> void:
	font = ThemeDB.fallback_font
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST


func icon(id: String) -> Texture2D:
	if not icons.has(id):
		var path := "res://assets/i_%s.png" % id
		var tx: Texture2D = null
		if ResourceLoader.exists(path):
			tx = load(path)
		elif FileAccess.file_exists(ProjectSettings.globalize_path(path)):
			tx = ImageTexture.create_from_image(Image.load_from_file(ProjectSettings.globalize_path(path)))
		icons[id] = tx
	return icons[id]


func _process(delta: float) -> void:
	msg_t = maxf(0.0, msg_t - delta)
	if open:
		queue_redraw()


func recipes() -> Array:
	var out := []
	for r in Data.RECIPES:
		if r["station"] == station:
			out.append(r)
	return out


func open_station(st: String) -> void:
	station = st
	open = true
	sel = 0
	msg = ""
	main.hud.help_open = false
	get_tree().paused = true


func close_craft() -> void:
	open = false
	get_tree().paused = false
	queue_redraw()


func _do(i: int) -> void:
	var list := recipes()
	if i < 0 or i >= list.size():
		return
	msg = main.craft(list[i])
	msg_t = 3.0


func _unhandled_input(ev: InputEvent) -> void:
	if not open:
		return
	get_viewport().set_input_as_handled()
	var n := recipes().size()
	if ev is InputEventMouseButton and ev.pressed:
		for i in rects.size():
			if (rects[i] as Rect2).has_point(ev.position):
				if sel == i or ev.button_index == MOUSE_BUTTON_RIGHT:
					_do(i)
				sel = i
				return
		return
	if ev.is_action_pressed("cancel") or ev.is_action_pressed("menu") or ev.is_action_pressed("inventory"):
		close_craft()
	elif ev.is_action_pressed("ui_up_alt") or ev.is_action_pressed("ui_up"):
		sel = wrapi(sel - 1, 0, n)
	elif ev.is_action_pressed("ui_down_alt") or ev.is_action_pressed("ui_down"):
		sel = wrapi(sel + 1, 0, n)
	elif ev.is_action_pressed("confirm"):
		_do(sel)
	elif ev.is_action_pressed("ability_4"):
		var abid: String = Data.PROFESSIONS[station]["ability"]
		if main.player.prof_level(station) >= int(Data.PROF_ABILITIES[abid]["lvl"]):
			main.player.prof_slot = abid
			msg = "%s liegt jetzt auf Platz 4." % Data.PROF_ABILITIES[abid]["name"]
		else:
			msg = "Noch nicht erlernt."
		msg_t = 2.5


func _t(pos: Vector2, s: String, sz: int = 14, col: Color = TXT, align: int = HORIZONTAL_ALIGNMENT_LEFT, w: float = -1.0) -> void:
	draw_string(font, pos, s, align, w, sz, col)


func _recipe_name(r: Dictionary) -> String:
	if r["id"] == "_verbessern":
		return "Waffe verbessern"
	return Data.ITEMS[r["id"]]["name"]


func _ingredients(r: Dictionary) -> Dictionary:
	if r["id"] == "_verbessern":
		var w = main.player.weapon()
		if w == null or int(w["rarity"]) >= Data.UPGRADE.size():
			return {}
		return Data.UPGRADE[int(w["rarity"])]["in"]
	return r["in"]


func _req_level(r: Dictionary) -> int:
	if r["id"] == "_verbessern":
		var w = main.player.weapon()
		if w != null and int(w["rarity"]) < Data.UPGRADE.size():
			return int(Data.UPGRADE[int(w["rarity"])]["lvl"])
	return int(r["lvl"])


func _draw() -> void:
	rects.clear()
	if not open or main == null:
		return
	var p = main.player
	var vs := get_viewport_rect().size
	draw_rect(Rect2(Vector2.ZERO, vs), Color(0, 0, 0, 0.55))
	var r := Rect2(vs.x / 2 - 480, vs.y / 2 - 300, 960, 600)
	draw_rect(r, BG)
	draw_rect(r, Color(GOLD, 0.7), false, 1.5)
	var title := "A L C H E M I E T I S C H" if station == "alchemie" else "A M B O S S"
	_t(Vector2(r.position.x, r.position.y + 38), title, 22, GOLD, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
	var pn: String = Data.PROFESSIONS[station]["name"]
	var lvl: int = p.prof_level(station)
	var pr: Dictionary = p.profs.get(station, {"lvl": 1, "xp": 0.0})
	_t(Vector2(r.position.x, r.position.y + 62), "%s  Stufe %d" % [pn, lvl], 14, GREEN, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
	var bw := 300.0
	var bx := r.position.x + r.size.x / 2 - bw / 2
	draw_rect(Rect2(bx, r.position.y + 70, bw, 5), Color(0.15, 0.15, 0.18))
	draw_rect(Rect2(bx, r.position.y + 70, bw * clampf(float(pr["xp"]) / p.prof_need(lvl), 0.0, 1.0), 5), GREEN)
	# Rezeptliste
	var list := recipes()
	var lx := r.position.x + 36.0
	var y := r.position.y + 96.0
	for i in list.size():
		var rec: Dictionary = list[i]
		var rr := Rect2(lx, y, 400, 30)
		rects.append(rr)
		if i == sel:
			draw_rect(rr, Color(GOLD, 0.16))
			draw_rect(rr, Color(GOLD, 0.6), false, 1.0)
		var need := _req_level(rec)
		var ok_lvl := lvl >= need
		var ok_mat: bool = p.has_items(_ingredients(rec))
		var ic := icon(rec["id"]) if rec["id"] != "_verbessern" else (icon(str(p.weapon()["id"])) if p.weapon() != null else null)
		if ic != null:
			draw_texture_rect(ic, Rect2(rr.position + Vector2(6, 3), Vector2(24, 24)), false)
		var col := TXT if ok_lvl and ok_mat else (DIM if ok_lvl else Color(DIM, 0.6))
		_t(Vector2(rr.position.x + 40, rr.position.y + 21), _recipe_name(rec), 14, col)
		var tag := ("Stufe %d" % need) if not ok_lvl else ("bereit" if ok_mat else "Zutaten fehlen")
		_t(Vector2(rr.position.x, rr.position.y + 21), tag, 12, GREEN if ok_lvl and ok_mat else (Color(1, 0.55, 0.45) if not ok_lvl else DIM), HORIZONTAL_ALIGNMENT_RIGHT, rr.size.x - 8)
		y += 32.0
	# Beschreibung
	var dx := r.position.x + 470.0
	var dy := r.position.y + 110.0
	if list.size() > 0:
		var rec2: Dictionary = list[clampi(sel, 0, list.size() - 1)]
		_t(Vector2(dx, dy), _recipe_name(rec2), 18, GOLD)
		dy += 28.0
		if rec2["id"] == "_verbessern":
			var w = p.weapon()
			if w == null:
				_t(Vector2(dx, dy), "Lege zuerst eine Waffe an.", 13, DIM)
			elif int(w["rarity"]) >= Data.UPGRADE.size():
				_t(Vector2(dx, dy), "%s ist schon so gut, wie ein Schmied sie machen kann." % p.item_name(w), 13, DIM)
			else:
				var nr: int = int(w["rarity"]) + 1
				_t(Vector2(dx, dy), p.item_name(w), 14, Data.RARITIES[int(w["rarity"])]["color"])
				dy += 22.0
				_t(Vector2(dx, dy), "→  " + Data.RARITIES[nr]["name"], 14, Data.RARITIES[nr]["color"])
				dy += 26.0
				var g: int = int(Data.UPGRADE[int(w["rarity"])]["gold"])
				_t(Vector2(dx, dy), "Kosten: %d Gold (du hast %d)" % [g, p.gold], 13, Color(1, 0.85, 0.3) if p.gold >= g else Color(1, 0.5, 0.45))
				dy += 26.0
		else:
			var d: Dictionary = Data.ITEMS[rec2["id"]]
			if d.has("note"):
				_t(Vector2(dx, dy), d["note"], 13, DIM, HORIZONTAL_ALIGNMENT_LEFT, 440)
				dy += 22.0
			if d.has("heal"):
				_t(Vector2(dx, dy), "Heilt %d %% Leben." % round(float(d["heal"]) * 100.0), 13, DIM)
				dy += 22.0
			if d.get("type", "") in Data.SLOTS:
				_t(Vector2(dx, dy), "Mit Glück gelingt es seltener (grün/blau), je erfahrener du bist.", 12, DIM)
				dy += 22.0
		dy += 8.0
		_t(Vector2(dx, dy), "ZUTATEN", 12, GOLD)
		dy += 22.0
		var ing := _ingredients(rec2)
		for id in ing:
			var have: int = p.count_item(id)
			var want: int = int(ing[id])
			var ic2 := icon(id)
			if ic2 != null:
				draw_texture_rect(ic2, Rect2(dx, dy - 16, 20, 20), false)
			_t(Vector2(dx + 28, dy), Data.ITEMS[id]["name"], 14, TXT)
			_t(Vector2(dx, dy), "%d / %d" % [have, want], 14, GREEN if have >= want else Color(1, 0.5, 0.45), HORIZONTAL_ALIGNMENT_RIGHT, 420)
			dy += 26.0
		if ing.is_empty() and rec2["id"] != "_verbessern":
			_t(Vector2(dx, dy), "—", 14, DIM)
	# Berufs-Fähigkeit
	var abid: String = Data.PROFESSIONS[station]["ability"]
	var ad: Dictionary = Data.PROF_ABILITIES[abid]
	var fy := r.end.y - 92.0
	draw_line(Vector2(r.position.x + 40, fy - 18), Vector2(r.end.x - 40, fy - 18), Color(GOLD, 0.3), 1.0)
	var got: bool = lvl >= int(ad["lvl"])
	_t(Vector2(r.position.x + 40, fy), "Berufs-Fähigkeit: %s %s" % [ad["name"], "(auf Platz 4)" if got else "(ab Stufe %d)" % ad["lvl"]], 13, GREEN if got else DIM)
	_t(Vector2(r.position.x + 40, fy + 20), ad["desc"], 12, DIM)
	var foot := msg if msg_t > 0.0 else "W/S: wählen  ·  Enter / E / (A): herstellen  ·  Doppelklick: herstellen  ·  Esc: schließen"
	_t(Vector2(r.position.x, r.end.y - 16), foot, 13 if msg_t > 0.0 else 12, Color(1, 0.9, 0.6) if msg_t > 0.0 else DIM, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
