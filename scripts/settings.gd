# Einstellungen: werden in user://einstellungen.cfg gespeichert und beim Start geladen.
extends RefCounted

const Data = preload("res://scripts/data.gd")
const PATH := "user://einstellungen.cfg"

const QUALITY_NAMES := ["Niedrig", "Mittel", "Hoch"]
const DAY_NAMES := ["8 Minuten", "16 Minuten", "32 Minuten"]

static var values := {
	"quality": 2,        # Grafikqualität 0..2
	"dof": true,         # Tiefenunschärfe
	"shake": true,       # Kamerawackeln bei Treffern
	"fullscreen": false,
	"volume": 80,        # Gesamtlautstärke in Prozent
	"hint": true,        # Perfekt-Block-Hinweis
	"numbers": true,     # Schadenszahlen
	"day": 1,            # Tageslänge (Index in Data.DAY_LENGTHS)
	"idle_anim": false,  # Figuren atmen im Stand (leichte Bewegung)
}


static func load_file() -> void:
	var cf := ConfigFile.new()
	if cf.load(PATH) != OK:
		return
	for k in values.keys():
		values[k] = cf.get_value("einstellungen", k, values[k])


static func save_file() -> void:
	var cf := ConfigFile.new()
	for k in values.keys():
		cf.set_value("einstellungen", k, values[k])
	cf.save(PATH)


static func get_v(k: String):
	return values[k]


static func get_bob() -> bool:
	return bool(values.get("idle_anim", false))


static func day_length() -> float:
	return Data.DAY_LENGTHS[clampi(int(values["day"]), 0, Data.DAY_LENGTHS.size() - 1)]


# Wendet alles an, was sofort sichtbar sein soll.
static func apply(main) -> void:
	main.hint_enabled = bool(values["hint"])
	if main.view3d != null:
		main.view3d.apply_quality(int(values["quality"]), bool(values["dof"]))
	var vol: float = clampf(float(values["volume"]) / 100.0, 0.0, 1.0)
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(vol, 0.0001)))
	AudioServer.set_bus_mute(0, vol <= 0.0)
	if not main.autotest and DisplayServer.get_name() != "headless":
		var want := DisplayServer.WINDOW_MODE_FULLSCREEN if values["fullscreen"] else DisplayServer.WINDOW_MODE_WINDOWED
		if DisplayServer.window_get_mode() != want:
			DisplayServer.window_set_mode(want)
