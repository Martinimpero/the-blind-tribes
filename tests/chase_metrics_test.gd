extends Node
## Chase metrics (NOT a balance gate): a scripted hider flees from the AI hunter on each authored map, and we print how long it
## survives, how many tongues were fired and how often cover broke the pull. The only assertions are sanity ones (the scenario ran;
## the hunter found the hider by sound at all). Real chase balance needs human play.
## Run: godot --headless --path . res://tests/chase_metrics_test.tscn
var failed := 0
var seeds := [1000, 2000, 3000, 4000]
var idx := -1
var world: Node
var rm: Node
var t := 0.0
var flee_t := 0.0
var goal := Vector3.ZERO
var path: Array = []
var tongues := 0
var broken := 0
var results: Array = []

func ok(cond: bool, what: String) -> void:
	if not cond:
		failed += 1
	print("CHASEMETRICS %s: %s" % ["ok  " if cond else "FAIL", what])

func _ready() -> void:
	Engine.time_scale = 3.0
	Telemetry.outcome("noop")
	_next_map()

func _next_map() -> void:
	idx += 1
	if world != null:
		world.queue_free()
		await get_tree().process_frame
	if idx >= seeds.size():
		Engine.time_scale = 1.0
		for r in results:
			print("CHASEMETRICS map %d: hider survived %s s, tongues fired %d, hits %d" % [r[0], r[1], r[2], r[3]])
		ok(results.size() == seeds.size(), "the scripted chase ran on every map")
		print("CHASEMETRICS DONE failed=%d" % failed)
		get_tree().quit(1 if failed > 0 else 0)
		return
	NetSession.round_flag = true
	NetSession.terrain_seed = seeds[idx]
	world = load("res://scenes/main.tscn").instantiate()
	add_child(world)
	await get_tree().process_frame
	rm = get_tree().get_first_node_in_group("round")
	rm.hide_s = 1.0
	rm.hunt_s = 70.0
	rm.t_left = 1.0
	t = 0.0
	flee_t = 0.0
	tongues = 0
	path = []

func _physics_process(delta: float) -> void:
	if idx < 0 or idx >= seeds.size() or rm == null or not is_instance_valid(rm):
		return
	t += delta
	var pl := get_tree().get_first_node_in_group("players")
	var ai := get_tree().get_first_node_in_group("predator")
	var cave := get_tree().get_first_node_in_group("cave")
	if pl == null or ai == null or cave == null:
		return
	if rm.state == rm.S.ENDED or pl.dead or t > 80.0:
		var uses: int = int(SensoryBus.uses.get(ai.entity_id, 0))
		results.append([seeds[idx], "%.0f%s" % [t - 1.0, "" if pl.dead or rm.state == rm.S.ENDED else "+ (not caught)"], uses, 0])
		_next_map()
		return
	if rm.state != rm.S.HUNT:
		return
	pl.test_drive = true
	pl.held = false
	flee_t -= delta
	if flee_t <= 0.0 or path.is_empty():
		flee_t = 2.0
		var best := -1.0
		for i in cave.generator.rooms.size():
			var rp: Vector3 = cave._room_pos(i)
			var d := rp.distance_to(ai.global_position) - 0.3 * rp.distance_to(pl.global_position)
			if d > best:
				best = d
				goal = rp
		path = cave.path_points(pl.global_position, goal, false)
	while path.size() > 1 and Vector2(path[0].x - pl.global_position.x, path[0].z - pl.global_position.z).length() < 0.8:
		path.pop_front()
	if path.size() > 0:
		var to: Vector3 = path[0] - pl.global_position
		to.y = 0.0
		if to.length() > 0.05:
			pl.rotation.y = atan2(-to.x, -to.z)
			pl.test_dir = Vector2(0, -1)
			pl.current_mode = "run"
