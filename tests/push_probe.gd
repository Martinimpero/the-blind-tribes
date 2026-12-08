extends Node
## Handcrafted cave: a bot must push a carcass dropped at a given spot through the crawl tunnel.
## Run: Godot --headless --path . res://tests/push_probe.tscn -- X Z   (exit 1 if it never arrives)
const FoodScript = preload("res://scripts/food.gd")
func _ready() -> void:
	NetSession.sim_mode = true
	var a := OS.get_cmdline_user_args()
	var x := float(a[0])
	var z := float(a[1])
	var main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	for i in 10:
		await get_tree().process_frame
	for p in get_tree().get_nodes_in_group("prey"):
		p.queue_free()
	var pred = get_tree().get_first_node_in_group("predator")
	if pred:
		pred.set_physics_process(false)
		pred.global_position = Vector3(-30, 0, 30)
	var f: Node3D = FoodScript.new()
	f.cave = get_tree().get_first_node_in_group("cave")
	main.add_child(f)
	f.global_position = Vector3(x, 0, z)
	NetSync.food_added(f)
	Engine.time_scale = 4.0
	var t := 0.0
	var ok := false
	while t < 120.0:
		await get_tree().physics_frame
		t += get_physics_process_delta_time() * Engine.time_scale
		if not is_instance_valid(f) or f.global_position.z < -14.0:
			ok = true
			break
	print("PUSH x=%.1f z=%.1f %s after %.0f s (food at %s)" % [x, z, "ARRIVED" if ok else "STUCK", t, str(f.global_position) if is_instance_valid(f) else "consumed"])
	get_tree().quit(0 if ok else 1)
