# Schwebender Text (Schaden, Meldungen über Köpfen).
extends Node2D

var text := ""
var color := Color.WHITE
var size := 14
var life := 1.1
var max_life := 1.1


func _process(delta: float) -> void:
	life -= delta
	position.y -= 32.0 * delta
	if life <= 0.0:
		queue_free()
	else:
		queue_redraw()


func _draw() -> void:
	var f := ThemeDB.fallback_font
	var a: float = clamp(life / max_life * 1.6, 0.0, 1.0)
	draw_string_outline(f, Vector2(-120, 0), text, HORIZONTAL_ALIGNMENT_CENTER, 240, size, 4, Color(0, 0, 0, 0.85 * a))
	draw_string(f, Vector2(-120, 0), text, HORIZONTAL_ALIGNMENT_CENTER, 240, size, Color(color, a))
