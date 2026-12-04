extends Node
## Headless regression tests. Run: ./tests/run_tests.ps1  (exit code 0 = pass).
## Each test builds its own creatures and places them in the start chamber (open floor
## in both maps); nothing depends on the live AI of the main scene.

const SE = preload("res://scripts/sensory_event.gd")
const Propagation = preload("res://scripts/propagation.gd")
const PreyBrain = preload("res://scripts/prey_brain.gd")
const FoodScript = preload("res://scripts/food.gd")
const DevLabels = preload("res://scripts/dev_labels.gd")

var main: Node
var cave: Node3D
var pl: CharacterBody3D
var rend: Node
var chamber: Node
var failures: Array[String] = []
var passed: int = 0

func check(name: String, cond: bool, detail: String = "") -> void:
	if cond:
		passed += 1
		print("  ok    ", name)
	else:
		failures.append(name)
		print("  FAIL  ", name, "  ", detail)

func frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame
	await get_tree().process_frame

func place_player(pos: Vector3, yaw: float = 0.0) -> void:
	pl.global_position = pos
	pl._prev_pos = pos
	pl._curr_pos = pos
	pl.rotation.y = yaw
	await frames(3)

func make_prey(pos: Vector3, static_test: bool = false) -> Node3D:
	var p: Node3D = PreyBrain.new()
	p.cave = cave
	p.static_test = static_test
	p.static_pos = pos
	main.add_child(p)
	p.global_position = pos
	return p

func step_event(mode: String, air: float, origin: Vector3) -> RefCounted:
	var ev = SE.new()
	ev.type = SE.Type.STEP
	ev.faction = SE.Faction.TRIBE
	ev.mode = mode
	ev.air_radius = air
	ev.origin = origin
	ev.source_id = pl.entity_id
	return ev

func _ready() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await frames(2)
	cave = main.get_node("Cave")
	pl = get_tree().get_first_node_in_group("players")
	pl.set_process_unhandled_input(false)
	for n in main.get_children():
		if n.get("_silhouettes") != null:
			rend = n
		if n.get("count") != null and n is CanvasLayer:
			chamber = n
	for p in get_tree().get_nodes_in_group("prey"):
		p.remove_from_group("prey")
		p.queue_free()
	await frames(2)
	print("Running tests (map: %s)" % ("simple" if cave.SIMPLE_MAP else "full cave"))

	await test_propagation()
	await test_event_mode()
	await test_prey_reactions()
	await test_pounce()
	await test_food_and_deposit()
	await test_hide_timer()
	await test_hide_exit()
	await test_pulse_clear_and_colours()

	print("\n%d passed, %d failed" % [passed, failures.size()])
	for f in failures:
		print("  FAILED: ", f)
	get_tree().quit(1 if failures.size() > 0 else 0)

func test_propagation() -> void:
	print("Propagation")
	var ear := Vector3(6, 0.5, -22)
	var ev = step_event("walk", 8.0, Vector3(6, 0.0, -19))  # on the floor, 3 m away, open chamber
	var r: Dictionary = Propagation.evaluate(ev, ear, Vector3(6, 0.05, -22), 1.0, 1.0)
	check("floor-level sound in an open room is not occluded", not r["occluded"], str(r))
	check("... and has the straight-line strength 1 - 3/8", absf(float(r["s_air"]) - (1.0 - 3.0 / 8.0)) < 0.05, str(r["s_air"]))
	var ev2 = step_event("walk", 14.0, Vector3(13.5, 0.3, -22))  # inside solid rock beside the chamber
	var r2: Dictionary = Propagation.evaluate(ev2, ear, Vector3(6, 0.05, -22), 1.0, 1.0)
	check("sound behind a wall is flagged occluded", r2["occluded"], str(r2))

func test_event_mode() -> void:
	print("SensoryEvent")
	var ev = SensoryBus.emit_preset("player_run", Vector3(6, 0.05, -24), pl.entity_id)
	check("emit_preset sets mode from the preset", ev.mode == "run", ev.mode)
	var copy = SE.new()
	copy.fill(ev.to_dict())
	check("mode survives the network round trip", copy.mode == "run")
	var inj = SensoryBus.emit_preset("player_walk", Vector3(6, 0.05, -24), pl.entity_id, 1.5)
	check("injured walk is 9 m but keeps mode walk", is_equal_approx(inj.air_radius, 9.0) and inj.mode == "walk")

func test_prey_reactions() -> void:
	print("PreyBrain reactions")
	var prey := make_prey(Vector3(6, 0, -20))
	prey._enter(prey.S.UNAWARE)
	# walk, mid strength (s ~ 0.44): ALERT. Injury scaling must not turn it into a run (9 m).
	var walk = step_event("walk", 9.0, Vector3(6, 0.05, -23.5))
	SensoryBus.event_received.emit(walk)
	check("mid-strength walk (even injured, 9 m) only alerts", prey.state == prey.S.ALERT, str(prey.state))
	prey._enter(prey.S.UNAWARE)
	var run = step_event("run", 14.0, Vector3(6, 0.05, -23.5))
	SensoryBus.event_received.emit(run)
	check("mid-strength run makes it bolt", prey.state == prey.S.BOLT, str(prey.state))
	prey._enter(prey.S.UNAWARE)
	var creep = step_event("creep", 2.0, Vector3(6, 0.05, -21.6))
	SensoryBus.event_received.emit(creep)
	check("a creeping player nearby is ignored at mid strength or below", prey.state in [prey.S.UNAWARE, prey.S.ALERT], str(prey.state))
	prey.queue_free()
	await frames(1)

func test_pounce() -> void:
	print("Pounce")
	var bolting := make_prey(Vector3(3, 0, -24))
	bolting._enter(bolting.S.BOLT)
	check("a bolting prey cannot be pounced", not bolting.on_pounced(pl))
	var calm := make_prey(Vector3(9, 0, -24))
	calm._enter(calm.S.UNAWARE)
	check("a calm prey is killed and leaves food", calm.on_pounced(pl))
	await frames(2)
	check("... food object exists", get_tree().get_nodes_in_group("food").size() >= 1)
	for f in get_tree().get_nodes_in_group("food"):
		f.queue_free()
	bolting.queue_free()
	await frames(1)
	# Sweep: whole-body hit along the 3 m lunge, any distance along it, within 0.8 m sideways.
	var near := make_prey(Vector3(6.6, 0, -21.0), true)
	var far_side := make_prey(Vector3(7.6, 0, -21.0), true)  # 1.6 m off the line
	await place_player(Vector3(6, 0.05, -18.4), 0.0)  # facing -z
	pl._lunge_dir = Vector3(0, 0, -1)
	pl._lunge_from = pl.global_position
	pl._lunge_time = 0.4
	await frames(30)
	check("lunge hits prey 0.6 m off the line, 2.6 m along it", not is_instance_valid(near) or near.is_queued_for_deletion())
	check("lunge misses prey 1.6 m off the line", is_instance_valid(far_side) and not far_side.is_queued_for_deletion())
	for f in get_tree().get_nodes_in_group("food"):
		f.queue_free()
	if is_instance_valid(far_side):
		far_side.queue_free()
	await frames(2)

func test_food_and_deposit() -> void:
	print("Food and deposit")
	var before: int = chamber.count
	var f: Node3D = FoodScript.new()
	f.cave = cave
	main.add_child(f)
	f.global_position = (cave.get_node("deposit") as Node3D).global_position
	await frames(3)
	check("food inside the deposit area is counted once", chamber.count == before + 1, str(chamber.count))
	check("... and consumed", not is_instance_valid(f) or f.is_queued_for_deletion())

func test_hide_timer() -> void:
	print("Prey hide timer")
	var prey := make_prey(Vector3(6, 0, -20))
	prey._enter(prey.S.HIDE)
	prey._hid = true
	prey._timer = 10.0
	SensoryBus.event_received.emit(step_event("walk", 6.0, Vector3(6, 0.05, -22.0)))  # 2 m: mid
	check("a mid-strength sound does not reset the hide timer", is_equal_approx(prey._timer, 10.0), str(prey._timer))
	SensoryBus.event_received.emit(step_event("walk", 6.0, Vector3(6, 0.05, -20.5)))  # 0.5 m: close
	check("a close sound does", is_equal_approx(prey._timer, 0.0), str(prey._timer))
	prey.queue_free()
	await frames(1)

func test_hide_exit() -> void:
	print("Prey leaves hiding")
	var crevice: Vector3 = cave.marker_positions("hide_crevice")[0]
	var prey := make_prey(crevice)
	prey.global_position = crevice
	prey._enter(prey.S.HIDE)
	prey._hid = true
	for i in 60 * 27:
		prey._physics_process(1.0 / 60.0)
	check("after 27 s of silence it comes out (Unaware)", prey.state != prey.S.HIDE, str(prey.state))
	for i in 60 * 20:
		prey._physics_process(1.0 / 60.0)
	check("... and walks away from the crevice", prey.global_position.distance_to(crevice) > 2.5, str(prey.global_position.distance_to(crevice)))
	prey.queue_free()
	await frames(1)

func test_pulse_clear_and_colours() -> void:
	print("Pulses and marker colours")
	await place_player(Vector3(5, 0.05, -22), PI)
	var dummy := make_prey(Vector3(5, 0, -19.5), true)  # 2.5 m ahead (facing +z), open chamber
	dummy.marker_color = Color(1.0, 0.9, 0.1)
	await get_tree().create_timer(3.0).timeout  # let any click cooldown expire
	SensoryBus.request_action(pl.entity_id, "click")
	await frames(3)
	check("a click marks the creature", rend._silhouettes.size() == 1, str(rend._silhouettes.size()))
	if rend._silhouettes.size() == 0:
		return
	var first: Node = rend._silhouettes[0]["node"]
	DevLabels.on = false
	await frames(2)
	var tint: Color = (first as MeshInstance3D).material_override.get_shader_parameter("tint")
	check("outline is neutral outside dev mode", tint.is_equal_approx(rend.NEUTRAL), str(tint))
	DevLabels.on = true
	await frames(2)
	tint = (first as MeshInstance3D).material_override.get_shader_parameter("tint")
	check("outline takes the source colour in dev mode", tint.is_equal_approx(Color(1.0, 0.9, 0.1)), str(tint))
	await get_tree().create_timer(2.7).timeout
	SensoryBus.request_action(pl.entity_id, "click")
	await frames(3)
	check("a new click removes the old marker", not is_instance_valid(first) or first.is_queued_for_deletion())
	check("... and shows exactly one fresh marker", rend._silhouettes.size() == 1, str(rend._silhouettes.size()))
	dummy.queue_free()
