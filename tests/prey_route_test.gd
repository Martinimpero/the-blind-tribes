extends Node
## Terrain: every prey trip between feeding spots, flee nodes and crevices must arrive.
## Run: Godot --headless --path . res://tests/prey_route_test.tscn -- SEED  (exit code 1 on failure)
const Propagation = preload("res://scripts/propagation.gd")
func _ready() -> void:
	NetSession.terrain_seed = int(OS.get_cmdline_user_args()[0])
	var main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	for i in 20:
		await get_tree().process_frame
	var cave = get_tree().get_first_node_in_group("cave")
	var prey = get_tree().get_nodes_in_group("prey")[0]
	prey.set_physics_process(false)
	var goals: Array = []
	for g in ["flee_node", "hide_crevice", "feeding_spot"]:
		goals.append_array(cave.marker_positions(g))
	var starts: Array = cave.marker_positions("feeding_spot")
	var fails := 0
	var total := 0
	for s in starts:
		for g in goals:
			total += 1
			prey.global_position = s
			var ok := false
			for k in 3000:
				if prey._move_toward(g, 3.0, 0.016):
					ok = true
					break
			if not ok:
				fails += 1
				if fails <= 12:
					var ap: Dictionary = cave.air_path(prey.global_position, g)
					print('PROBE fail from ', s.snapped(Vector3(0.1,0.1,0.1)), ' to ', g.snapped(Vector3(0.1,0.1,0.1)), ' stopped ', prey.global_position.snapped(Vector3(0.1,0.1,0.1)), ' first ', (ap['first'] as Vector3).snapped(Vector3(0.1,0.1,0.1)), ' len ', ap['length'], ' los ', Propagation.has_los(prey.global_position + Vector3.UP*0.2, g + Vector3.UP*0.2))
	print("PROBE seed ", NetSession.terrain_seed, " trips ", total, " failed ", fails)
	get_tree().quit(1 if fails > 0 else 0)
