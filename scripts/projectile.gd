# Pfeil von Schützen. Kann geblockt, perfekt geblockt oder ausgewichen werden.
extends Node2D

var main
var shooter
var vel := Vector2.ZERO
var dmg := 5.0
var life := 1.6
var friendly := false   # true = vom Helden geworfen, trifft Monster


func _ready() -> void:
	add_to_group("projectiles")


func setup(m, s, pos: Vector2, v: Vector2, dm: float) -> void:
	main = m
	shooter = s
	position = pos
	vel = v
	dmg = dm


func _physics_process(delta: float) -> void:
	position += vel * delta
	life -= delta
	if life <= 0.0 or main.world.blocked(position):
		queue_free()
		return
	if friendly:
		for e in main.enemies_near(position, 80.0):
			if e.hp > 0.0 and position.distance_to(e.position) < e.radius + 8.0:
				e.take_damage(dmg, shooter, false)
				queue_free()
				return
		return
	for t in get_tree().get_nodes_in_group("targets"):
		if t.is_dead():
			continue
		if position.distance_to(t.position) < t.hit_radius() + 5.0:
			t.take_hit(self, dmg, false)
			queue_free()
			return
	queue_redraw()


func _draw() -> void:
	var dir := vel.normalized()
	draw_line(-dir * 16.0, Vector2.ZERO, Color(0.85, 0.75, 0.55), 2.0)
	draw_line(-dir * 16.0, -dir * 12.0, Color(0.9, 0.9, 0.9), 4.0)
	draw_circle(Vector2.ZERO, 2.0, Color(0.8, 0.8, 0.85))
