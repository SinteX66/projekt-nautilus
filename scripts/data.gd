# Alle Spielwerte an einem Ort. Hier kann man später leicht Balance ändern.
extends RefCounted

const MAP_W := 6400
const MAP_H := 3200

# Hier stehen alle Spielwerte als Listen. Neue Monster, Berufe oder Orte
# kommen hier dazu, ohne dass man den Programmcode anfassen muss.

# ---------- Held ----------
const PLAYER := {"name": "Wanderer", "sprite": ["hero", 4, 1.0], "hp": 120.0, "stamina": 100.0,
	"strength": 6, "vitality": 6, "agility": 5}

# ---------- Monster ----------
# sprite: [Bild in assets/, Anzahl Einzelbilder, Größe]
# hp/dmg sind Werte auf Stufe 1, sie wachsen mit der Stufe.
const ENEMIES := {
	"wolf": {"sprite": ["wolf", 2, 1.0], "name": "Grauwolf", "shape": "wolf", "hp": 38.0, "dmg": 7.0, "speed": 150.0, "radius": 13.0,
		"color": Color(0.56, 0.56, 0.6), "xp": 14.0, "range": 34.0, "windup": 0.6, "recover": 0.65,
		"behavior": "pack", "unblock": 0.0, "aggro": 260.0},
	"schattenwolf": {"sprite": ["wolf_dark", 2, 1.05], "name": "Schattenwolf", "shape": "wolf", "hp": 52.0, "dmg": 10.0, "speed": 165.0, "radius": 14.0,
		"color": Color(0.28, 0.22, 0.38), "xp": 18.0, "range": 36.0, "windup": 0.55, "recover": 0.6,
		"behavior": "pack", "unblock": 0.12, "aggro": 300.0},
	"goblin": {"sprite": ["goblin", 2, 1.0], "name": "Goblin", "shape": "goblin", "hp": 48.0, "dmg": 9.0, "speed": 122.0, "radius": 12.0,
		"color": Color(0.38, 0.55, 0.25), "xp": 16.0, "range": 32.0, "windup": 0.65, "recover": 0.7,
		"behavior": "melee", "unblock": 0.1, "aggro": 280.0},
	"goblin_bogen": {"sprite": ["goblin_archer", 2, 1.0], "name": "Goblin-Bogenschütze", "shape": "archer", "hp": 34.0, "dmg": 10.0, "speed": 118.0, "radius": 12.0,
		"color": Color(0.45, 0.5, 0.22), "xp": 18.0, "range": 300.0, "windup": 0.85, "recover": 1.0,
		"behavior": "ranged", "unblock": 0.0, "aggro": 340.0},
	"ork": {"sprite": ["orc", 2, 0.85], "name": "Ork-Schlächter", "shape": "orc", "hp": 130.0, "dmg": 20.0, "speed": 98.0, "radius": 19.0,
		"color": Color(0.36, 0.45, 0.28), "xp": 40.0, "range": 46.0, "windup": 1.0, "recover": 1.1,
		"behavior": "brute", "unblock": 0.35, "aggro": 300.0},
	"skelett": {"sprite": ["skeleton", 2, 1.0], "name": "Knochenschütze", "shape": "skeleton", "hp": 58.0, "dmg": 15.0, "speed": 105.0, "radius": 12.0,
		"color": Color(0.82, 0.8, 0.72), "xp": 28.0, "range": 320.0, "windup": 0.8, "recover": 0.9,
		"behavior": "ranged", "unblock": 0.0, "aggro": 360.0},
	"wyvern": {"sprite": ["wyvern", 1, 1.0], "name": "Aschenwyvern", "shape": "wyvern", "hp": 240.0, "dmg": 28.0, "speed": 135.0, "radius": 24.0,
		"color": Color(0.45, 0.14, 0.1), "xp": 80.0, "range": 62.0, "windup": 0.95, "recover": 1.0,
		"behavior": "brute", "unblock": 0.3, "aggro": 360.0},
	"drache": {"sprite": ["dragon", 1, 1.0], "name": "Vharzul, der Aschendrache", "shape": "dragon", "hp": 900.0, "dmg": 45.0, "speed": 115.0, "radius": 56.0,
		"color": Color(0.55, 0.13, 0.08), "xp": 700.0, "range": 110.0, "windup": 1.1, "recover": 1.2,
		"behavior": "dragon", "unblock": 0.0, "aggro": 460.0, "legendary": true},
}

# Zonen von West (sicher) nach Ost (tödlich).
# table: [Monster-Typ, Gewicht, Gruppengröße min, max]
const ZONES := [
	{"name": "Dorf Morgenrot", "sub": "Sicherer Ort", "x0": 0, "x1": 1000, "lv": [0, 0],
		"color": Color(0.25, 0.34, 0.19), "target": 0, "table": []},
	{"name": "Waldrand", "sub": "Stufe 1 – 4", "x0": 1000, "x1": 2400, "lv": [1, 4],
		"color": Color(0.2, 0.3, 0.16), "target": 24,
		"table": [["wolf", 5, 2, 4], ["goblin", 2, 1, 2]]},
	{"name": "Dunkelwald", "sub": "Stufe 5 – 9", "x0": 2400, "x1": 3800, "lv": [5, 9],
		"color": Color(0.12, 0.19, 0.12), "target": 28,
		"table": [["schattenwolf", 4, 2, 4], ["goblin", 4, 2, 3], ["goblin_bogen", 3, 1, 2]]},
	{"name": "Verfluchte Ruinen", "sub": "Stufe 10 – 15", "x0": 3800, "x1": 5200, "lv": [10, 15],
		"color": Color(0.19, 0.18, 0.16), "target": 26,
		"table": [["ork", 4, 1, 2], ["skelett", 3, 1, 3], ["schattenwolf", 2, 2, 3]]},
	{"name": "Drachenhorst", "sub": "Stufe 17 – 25  ·  Legendär", "x0": 5200, "x1": 6400, "lv": [17, 21],
		"color": Color(0.2, 0.11, 0.09), "target": 10,
		"table": [["wyvern", 3, 1, 1], ["ork", 2, 1, 2]]},
]

# ---------- Dorfbewohner ----------
const ROLES := {
	"holzfaeller": {"name": "Holzfäller", "prof": "Holzfällen", "sprite": ["woodcutter", 2, 1.0],
		"hp": 70.0, "hp_per_level": 8.0, "speed": 85.0, "resource": "holz", "goods": "Holz"},
	"sammlerin": {"name": "Sammlerin", "prof": "Sammeln", "sprite": ["gatherer", 2, 1.0],
		"hp": 70.0, "hp_per_level": 8.0, "speed": 85.0, "resource": "nahrung", "goods": "Beeren"},
	"jaeger": {"name": "Jäger", "prof": "Jagd", "sprite": ["hunter", 2, 1.0],
		"hp": 110.0, "hp_per_level": 14.0, "speed": 112.0, "resource": "", "goods": ""},
}
# Wer im Dorf lebt: [Beruf, Name, Startpunkt]
const VILLAGERS := [
	["holzfaeller", "Arn", Vector2(430, 1540)],
	["sammlerin", "Mira", Vector2(350, 1540)],
	["jaeger", "Brandt", Vector2(900, 1600)],
]

# ---------- Wegsteine ----------
# [id, Name, x-Position, Abstand zum Weg (+ unten, − oben), von Anfang an aktiv]
const WAYSTONES := [
	["dorf", "Wegstein Morgenrot", 690, -110, true],
	["waldrand", "Wegstein Waldrand", 1800, -85, false],
	["dunkelwald", "Wegstein Dunkelwald", 3100, 85, false],
	["ruinen", "Wegstein Ruinentor", 4100, -85, false],
	["horst", "Wegstein Aschenpass", 5300, 85, false],
]

# ---------- Zeit ----------
const DAY_LENGTHS := [480.0, 960.0, 1920.0]   # 8, 16 oder 32 Minuten pro Tag

const SKILL_ORDER := ["schwert", "block", "parade", "ausweichen", "verteidigung"]
const SKILLS := {
	"schwert": {"name": "Einhandschwert", "desc": "steigt durch Treffer · mehr Schaden, mehr Krits"},
	"block": {"name": "Blocken", "desc": "steigt durch Blocken · weniger Schaden und Ausdauerkosten"},
	"parade": {"name": "Perfekt-Block", "desc": "steigt durch Perfekt-Blocks · größeres Zeitfenster"},
	"ausweichen": {"name": "Ausweichen", "desc": "steigt durch knappes Ausweichen · billiger, länger unverwundbar"},
	"verteidigung": {"name": "Verteidigung", "desc": "steigt durch erlittene Treffer · weniger Schaden"},
}


# Tastenbelegung. Tastatur/Maus und Controller (Xbox-Belegung; PlayStation entsprechend).
static func setup_input() -> void:
	if InputMap.has_action("move_up") and InputMap.action_get_events("move_up").size() > 0:
		return  # schon eingerichtet (z. B. nach „Neues Spiel“)
	# Bewegen
	_keys("move_up", [KEY_W, KEY_UP])
	_keys("move_down", [KEY_S, KEY_DOWN])
	_keys("move_left", [KEY_A, KEY_LEFT])
	_keys("move_right", [KEY_D, KEY_RIGHT])
	_axis("move_left", JOY_AXIS_LEFT_X, -1.0)
	_axis("move_right", JOY_AXIS_LEFT_X, 1.0)
	_axis("move_up", JOY_AXIS_LEFT_Y, -1.0)
	_axis("move_down", JOY_AXIS_LEFT_Y, 1.0)
	_joy("move_up", JOY_BUTTON_DPAD_UP)
	_joy("move_down", JOY_BUTTON_DPAD_DOWN)
	_joy("move_left", JOY_BUTTON_DPAD_LEFT)
	_joy("move_right", JOY_BUTTON_DPAD_RIGHT)
	# Kampf
	_keys("attack", [KEY_J])
	_mouse("attack", MOUSE_BUTTON_LEFT)
	_joy("attack", JOY_BUTTON_X)
	_axis("attack", JOY_AXIS_TRIGGER_RIGHT, 1.0)
	_keys("block", [KEY_K])
	_mouse("block", MOUSE_BUTTON_RIGHT)
	_joy("block", JOY_BUTTON_RIGHT_SHOULDER)
	_axis("block", JOY_AXIS_TRIGGER_LEFT, 1.0)
	_keys("dodge", [KEY_SPACE, KEY_SHIFT])
	_joy("dodge", JOY_BUTTON_A)
	_joy("dodge", JOY_BUTTON_B)
	# Fenster und Welt
	_keys("interact", [KEY_E])
	_joy("interact", JOY_BUTTON_Y)
	_keys("status", [KEY_TAB, KEY_C])
	_joy("status", JOY_BUTTON_LEFT_SHOULDER)
	_keys("map", [KEY_M])
	_joy("map", JOY_BUTTON_BACK)
	_keys("menu", [KEY_ESCAPE])
	_joy("menu", JOY_BUTTON_START)
	_keys("toggle_hint", [KEY_H])
	_keys("help", [KEY_F1])
	_keys("new_game", [KEY_F9])
	_keys("toggle_view", [KEY_F3])
	# In Menüs
	_keys("ui_up_alt", [KEY_W, KEY_UP])
	_keys("ui_down_alt", [KEY_S, KEY_DOWN])
	_keys("ui_left_alt", [KEY_A, KEY_LEFT])
	_keys("ui_right_alt", [KEY_D, KEY_RIGHT])
	_joy("ui_up_alt", JOY_BUTTON_DPAD_UP)
	_joy("ui_down_alt", JOY_BUTTON_DPAD_DOWN)
	_joy("ui_left_alt", JOY_BUTTON_DPAD_LEFT)
	_joy("ui_right_alt", JOY_BUTTON_DPAD_RIGHT)
	_axis("ui_up_alt", JOY_AXIS_LEFT_Y, -1.0)
	_axis("ui_down_alt", JOY_AXIS_LEFT_Y, 1.0)
	_axis("ui_left_alt", JOY_AXIS_LEFT_X, -1.0)
	_axis("ui_right_alt", JOY_AXIS_LEFT_X, 1.0)
	_keys("confirm", [KEY_ENTER, KEY_KP_ENTER, KEY_E, KEY_SPACE])
	_joy("confirm", JOY_BUTTON_A)
	_keys("cancel", [KEY_ESCAPE, KEY_BACKSPACE])
	_joy("cancel", JOY_BUTTON_B)


static func _ensure(a: String) -> void:
	if not InputMap.has_action(a):
		InputMap.add_action(a, 0.4)


static func _keys(a: String, keys: Array) -> void:
	_ensure(a)
	for k in keys:
		var ev := InputEventKey.new()
		ev.physical_keycode = k
		InputMap.action_add_event(a, ev)


static func _mouse(a: String, b: int) -> void:
	_ensure(a)
	var ev := InputEventMouseButton.new()
	ev.button_index = b
	InputMap.action_add_event(a, ev)


static func _joy(a: String, b: int) -> void:
	_ensure(a)
	var ev := InputEventJoypadButton.new()
	ev.button_index = b
	InputMap.action_add_event(a, ev)


static func _axis(a: String, axis: int, v: float) -> void:
	_ensure(a)
	var ev := InputEventJoypadMotion.new()
	ev.axis = axis
	ev.axis_value = v
	InputMap.action_add_event(a, ev)


# Hilfsfunktion: Kreissektor als Polygon (für Angriffsflächen)
static func sector(center: Vector2, angle: float, half: float, r: float, segs: int = 16) -> PackedVector2Array:
	var pts := PackedVector2Array()
	pts.append(center)
	for i in segs + 1:
		var a := angle - half + 2.0 * half * float(i) / float(segs)
		pts.append(center + Vector2.RIGHT.rotated(a) * maxf(r, 1.0))
	return pts
