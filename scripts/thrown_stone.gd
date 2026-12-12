extends Node3D
## A thrown stone (M9, PROVISIONAL). Host only, invisible (the tribe is blind): it flies a ballistic arc, and every time it
## lands it makes a sound event at that point. First landing: a clack and a short bounce; the second landing is quieter and
## ends it. In water it makes a plop and stops. Nothing else is simulated: no body, no pickup.

const Tuning = preload("res://resources/tuning.gd")

const GRAVITY := 9.8
const MAX_LIFE := 5.0

var velocity: Vector3 = Vector3.ZERO
var thrower_id: int = 0
var landings: int = 0              # how many times it has hit something
var impacts: Array = []            # [{pos, water, n}] kept for tests
var _life: float = 0.0

static func launch(parent: Node, origin: Vector3, dir: Vector3, thrower: int):
	var T := Tuning.get_default() as Tuning
	var s := load("res://scripts/thrown_stone.gd").new() as Node3D
	parent.add_child(s)
	s.global_position = origin
	s.velocity = dir.normalized() * T.stone_speed
	s.thrower_id = thrower
	return s

func _physics_process(delta: float) -> void:
	_life += delta
	if _life > MAX_LIFE or global_position.y < -40.0:
		queue_free()
		return
	var T := Tuning.get_default() as Tuning
	velocity.y -= GRAVITY * delta
	var next := global_position + velocity * delta
	var q := PhysicsRayQueryParameters3D.create(global_position, next, 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		global_position = next
		return
	var normal: Vector3 = hit["normal"]
	var pos: Vector3 = hit["position"] + normal * 0.05
	global_position = pos
	landings += 1
	var cave := get_tree().get_first_node_in_group("cave")
	var wet: bool = cave != null and cave.has_method("water_depth_at") and cave.water_depth_at(pos) > T.wade_depth
	impacts.append({"pos": pos, "water": wet, "n": landings})
	var mult := 1.0 if landings == 1 else T.stone_second_clack
	if wet:
		SensoryBus.emit_preset("stone_splash", pos, 0, mult)
		queue_free()
		return
	SensoryBus.emit_preset("stone_impact", pos, 0, mult)
	if landings >= 2 or velocity.length() < 1.5:
		queue_free()
		return
	velocity = velocity.bounce(normal) * 0.35
