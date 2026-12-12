extends Node
## Developer probe: where does a walking test player get stuck? Prints position, speed and route every second.
var pl: Node3D
var cave: Node
var t := 0.0
var path: Array = []
var started := false
func _ready() -> void:
	NetSession.terrain_seed = 1
	add_child(load("res://scenes/main.tscn").instantiate())
func _physics_process(delta: float) -> void:
	t += delta
	if pl == null:
		pl = get_tree().get_first_node_in_group("players")
		cave = get_tree().get_first_node_in_group("cave")
		return
	if not started and t > 2.0:
		started = true
		pl.test_drive = true
		var start: Vector3 = cave.get_node("deposit").global_position + Vector3(0, 0.05, 0)
		pl.global_position = start
		var best: Vector3 = start
		for m in cave.marker_positions("feeding_spot"):
			if m.distance_to(start) > best.distance_to(start):
				best = m
		path = cave.path_points(start, best, true)
		print("WALK route points %d, goal %s" % [path.size(), str(best)])
		pl.test_dir = Vector2(0, -1)
	if started:
		while path.size() > 1 and Vector2(path[0].x - pl.global_position.x, path[0].z - pl.global_position.z).length() < 0.8:
			path.remove_at(0)
		if not path.is_empty():
			var to: Vector3 = path[0] - pl.global_position
			to.y = 0.0
			if to.length() > 0.1:
				pl.rotation.y = atan2(-to.x, -to.z)
		if int(t * 10) % 10 == 0 and fmod(t, 0.1) < delta:
			print("WALK n=%d t %.1f pos %s next %s vel %s floor %s" % [path.size(), t, str(pl.global_position), str(path[0]) if not path.is_empty() else "-", str(pl.velocity), str(pl.is_on_floor())])
	if t > 9.0:
		get_tree().quit()
