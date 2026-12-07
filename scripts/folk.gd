# Bewohner eines fremden Orts (towns.gd). Einfacher als die eigenen Dorfbewohner:
# gehen zur Arbeit, über den Platz, abends nach Hause und schlafen nachts im Haus.
extends CharacterBody2D

const Data = preload("res://scripts/data.gd")
const HeroLook = preload("res://scripts/hero_look.gd")
const RADIUS := 12.0

var main
var town
var npc_name := ""
var gender := "m"
var race := "mensch"
var role := "holzfaeller"
var look := {}
var level := 1
var hp := 60.0
var max_hp := 60.0
var age := 25.0
var home := Rect2()
var work := Rect2()
var center := Vector2.ZERO
var goal := Vector2.ZERO
var state := "rest"
var state_t := 0.0
var wait := 1.0
var action := ""
var face := Vector2.DOWN
var swing := 0.0
var flash := 0.0
var sleeping := false
var downed := false
var partner := ""
var carrying := 0
var carry_res := ""


func setup(m, t, nm: String, g: String, r: String, ro: String, h: Rect2, w: Rect2, c: Vector2) -> void:
	main = m
	town = t
	npc_name = nm
	gender = g
	race = r
	role = ro
	home = h
	work = w
	center = c
	look = HeroLook.random_look(g)
	look["gender"] = g
	look["cape"] = int(Data.ROLES[role]["cape"])
	look = HeroLook.sanitize(look)
	level = randi_range(1, 8) if role != "kind" else 1
	age = randf_range(6.0, 12.0) if role == "kind" else randf_range(17.0, 60.0)
	position = door() + Vector2(randf_range(-20, 20), randf_range(0, 30))
	wait = randf_range(0.2, 3.0)


func _ready() -> void:
	add_to_group("townsfolk")
	collision_layer = 0
	collision_mask = 1
	var cs := CollisionShape2D.new()
	var c := CircleShape2D.new()
	c.radius = RADIUS
	cs.shape = c
	add_child(cs)


func is_child() -> bool:
	return role == "kind"


func look_key() -> String:
	return HeroLook.key(race, look) + ("k" if is_child() else "")


func role_name() -> String:
	if gender == "w":
		return Data.ROLES[role].get("name_w", Data.ROLES[role]["name"])
	return Data.ROLES[role]["name"]


func door() -> Vector2:
	return Vector2(home.get_center().x, home.end.y + 24.0)


func _go(s: String) -> void:
	state = s
	state_t = 0.0


func _physics_process(delta: float) -> void:
	state_t += delta
	swing = maxf(0.0, swing - delta)
	var ph: String = main.settlement.phase() if main.settlement != null else "tag"
	var v := Vector2.ZERO
	if ph == "nacht":
		if not sleeping:
			action = "geht nach Hause"
			if position.distance_to(door()) < 14.0 or state_t > 25.0:
				sleeping = true
				visible = false
				position = home.get_center()
			else:
				if state != "heim":
					_go("heim")
				v = (door() - position).normalized() * 70.0
	else:
		if sleeping:
			sleeping = false
			visible = true
			position = door() + Vector2(randf_range(-12, 12), 6)
			_go("rest")
		v = _day()
	if v.length() > 1.0:
		face = v.normalized()
	velocity = v
	move_and_slide()


func _day() -> Vector2:
	match state:
		"rest":
			action = "unterhält sich" if randf() < 0.5 else "schaut sich um"
			if state_t > wait:
				_pick()
		"gehen":
			if position.distance_to(goal) < 12.0 or state_t > 20.0:
				_go("tun")
				wait = randf_range(3.0, 8.0)
			else:
				return (goal - position).normalized() * (60.0 if is_child() else 75.0)
		"tun":
			if not is_child() and swing <= 0.0 and work != Rect2():
				swing = 0.5
			if state_t > wait:
				_go("rest")
				wait = randf_range(0.5, 3.0)
	return Vector2.ZERO


func _pick() -> void:
	var r := randf()
	if is_child():
		goal = center + Vector2.RIGHT.rotated(randf() * TAU) * randf_range(30.0, 160.0)
		action = "spielt auf dem Platz"
	elif work != Rect2() and r < 0.6:
		goal = Vector2(work.get_center().x + randf_range(-30, 30), work.end.y + 24.0)
		action = "arbeitet"
	elif r < 0.8:
		goal = center + Vector2.RIGHT.rotated(randf() * TAU) * randf_range(60.0, 150.0)
		action = "geht über den Platz"
	else:
		goal = door()
		action = "geht nach Hause"
	_go("gehen")
