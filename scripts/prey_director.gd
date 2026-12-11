extends Node
## Prey respawn (M9.1). Host only. The cave starts with `prey_target` prey; when fewer are alive (caught,
## eaten), one new individual appears every `prey_respawn_s` seconds at a feeding spot well away from every
## player, until the population is back to the target. Nothing else changes: the new prey is an ordinary
## PreyBrain, and the guest is told about it so both screens agree.

const Tuning = preload("res://resources/tuning.gd")
const PreyBrain = preload("res://scripts/prey_brain.gd")

var cave: Node3D
var T := Tuning.get_default() as Tuning
var spawned: int = 0              # for tests and the debug overlay
var _clock: float = 0.0
var _retry: float = 0.0
var _spots: Array = []

func _ready() -> void:
	_spots = cave.marker_positions("feeding_spot")
	_spots.sort_custom(func(a: Vector3, b: Vector3) -> bool: return a.x < b.x)   # the order PreyBrain indexes them in

func _physics_process(delta: float) -> void:
	if not multiplayer.is_server() or cave == null or _spots.is_empty():
		return
	var alive := _alive()
	if alive >= T.prey_target:
		_clock = 0.0
		return
	_clock += delta
	if _clock < T.prey_respawn_s:
		return
	_retry -= delta
	if _retry > 0.0:
		return
	var spot := _pick_spot()
	if spot < 0:
		_retry = 5.0                  # every spot is too close to a player right now: look again shortly
		return
	_clock = 0.0
	_spawn(spot)

func _alive() -> int:
	var n := 0
	for p in get_tree().get_nodes_in_group("prey"):
		if not p.is_queued_for_deletion():
			n += 1
	return n

## The feeding spot farthest from the players, if it is at least `prey_respawn_min_dist` from all of them
## and not inside the start chamber.
func _pick_spot() -> int:
	var best := -1
	var best_d := T.prey_respawn_min_dist
	for i in _spots.size():
		var p: Vector3 = _spots[i]
		if cave.in_start_chamber(p):
			continue
		var d := INF
		for pl in get_tree().get_nodes_in_group("players"):
			if not pl.dead:
				d = minf(d, Vector2(pl.global_position.x - p.x, pl.global_position.z - p.z).length())
		for q in get_tree().get_nodes_in_group("prey"):
			if Vector2(q.global_position.x - p.x, q.global_position.z - p.z).length() < 2.0:
				d = 0.0               # someone is already feeding there
		if d >= best_d:
			best_d = d
			best = i
	return best

func _spawn(spot: int) -> void:
	var prey: Node3D = PreyBrain.new()
	prey.cave = cave
	prey.start_spot = spot
	get_parent().add_child(prey)
	spawned += 1
	NetSync.prey_added(prey)
