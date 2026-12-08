class_name TerrainCreature
extends Node3D
## Minimal host-side chaser used to show that AI reacts to excavation: it walks a TerrainNav route
## toward `goal`, re-plans whenever the terrain changes, and if the goal is unreachable it waits
## at the nearest reachable point. (The real brains keep using Cave.path_points until the terrain
## is part of the game; this uses the same path_points contract.)

var nav: TerrainNav
var big := false
var speed := 3.0
var goal := Vector3.ZERO
var route: Array = []
var step := 0
var replans := 0

func setup(n: TerrainNav, start: Vector3, is_big: bool) -> void:
	nav = n
	big = is_big
	position = start
	nav.nav_updated.connect(func(_b: AABB) -> void: replan())

func set_goal(g: Vector3) -> void:
	goal = g
	replan()

func replan() -> void:
	replans += 1
	route = nav.path_points(position, goal, big)
	step = 1

func at_goal() -> bool:
	return position.distance_to(goal) < 0.8

func advance(delta: float) -> void:
	var budget := speed * delta
	while budget > 0.0 and step < route.size():
		var t: Vector3 = route[step]
		var d := position.distance_to(t)
		if d <= budget:
			position = t
			budget -= d
			step += 1
		else:
			position += (t - position) / d * budget
			budget = 0.0

func _physics_process(delta: float) -> void:
	if nav != null:
		advance(delta)
