# Beute auf dem Boden: wird automatisch aufgehoben, wenn der Held darüber läuft.
# Gold, Material, Tränke und Ausrüstung (mit Seltenheit).
extends Node2D

const Data = preload("res://scripts/data.gd")
const LIFETIME := 120.0
const PICKUP_R := 34.0
const MAGNET_R := 90.0

var main
var item := {}   # {"id", "rarity", "count"}
var age := 0.0
var vel := Vector2.ZERO
var failed_t := 0.0


func setup(m, id: String, rarity: int, count: int, pos: Vector2) -> void:
	main = m
	item = {"id": id, "rarity": rarity, "count": count}
	position = pos
	vel = Vector2.RIGHT.rotated(randf() * TAU) * randf_range(40.0, 110.0)
	add_to_group("loot")


func rarity() -> int:
	return int(item["rarity"])


func icon_name() -> String:
	return "i_" + str(item["id"])


func label() -> String:
	if item["id"] == "gold":
		return "%d Gold" % item["count"]
	var n: String = main.player.item_name(item)
	if int(item["count"]) > 1:
		n += " ×%d" % item["count"]
	return n


func color() -> Color:
	if item["id"] == "gold":
		return Color(1, 0.85, 0.3)
	return Data.RARITIES[rarity()]["color"]


func _physics_process(delta: float) -> void:
	age += delta
	failed_t = maxf(0.0, failed_t - delta)
	position += vel * delta
	vel = vel.move_toward(Vector2.ZERO, 260.0 * delta)
	if age > LIFETIME:
		queue_free()
		return
	var p = main.player
	if p == null or p.downed or age < 0.4 or failed_t > 0.0:
		return
	var dist: float = position.distance_to(p.position)
	if dist < MAGNET_R:
		position = position.move_toward(p.position, (MAGNET_R - dist + 60.0) * 4.0 * delta)
	if dist < PICKUP_R:
		if p.add_item(str(item["id"]), rarity(), int(item["count"])):
			queue_free()
		else:
			failed_t = 3.0   # Inventar voll: liegen lassen, später nochmal versuchen
	if not main.hd:
		queue_redraw()


func _draw() -> void:
	var c := color()
	var bob := sin(age * 4.0) * 2.0
	draw_circle(Vector2(0, 4), 7.0, Color(0, 0, 0, 0.3))
	draw_circle(Vector2(0, -4 + bob), 6.0, c)
	if rarity() >= 1:
		draw_arc(Vector2(0, 2), 11.0 + sin(age * 3.0) * 2.0, 0, TAU, 20, Color(c, 0.6), 2.0)
