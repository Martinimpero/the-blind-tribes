extends Node
## Captures the report-2 screenshots from the running game (windowed). Not part of the test suite.
const OUT := "res://docs/report_assets/"
var main: Node
var pl: Node3D

func frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame

func snap(name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(OUT + name)
	print("saved ", name)

func place(pos: Vector3, yaw: float) -> void:
	pl.global_position = pos
	pl.velocity = Vector3.ZERO
	pl.rotation.y = yaw
	pl._prev_pos = pos
	pl._curr_pos = pos
	await frames(3)

func _ready() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await frames(10)
	pl = get_tree().get_first_node_in_group("players")
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	pl.set_process_unhandled_input(false)
	var pred: Node3D = get_tree().get_first_node_in_group("predator")
	for p in get_tree().get_nodes_in_group("prey"):
		p.set_physics_process(false)
	pred.set_physics_process(false)
	var chamber: Node = get_tree().get_first_node_in_group("chamber")

	# 1. Start chamber with the new status line quiet, full cave.
	await place(Vector3(6, 0.05, -22), 0.0)
	await snap("10_full_cave_start.png")

	# 2. Predator at the junction, revealed by a call (dev labels on). Click does not alert it.
	pred.global_position = Vector3(9.5, 0, -8)
	pred.rotation.y = PI / 2
	await place(Vector3(6, 0.05, -8), -PI / 2)
	pred._state_t = 0.0
	SensoryBus.request_action(pl.entity_id, "click")
	await get_tree().create_timer(0.9).timeout
	print("predator after click: state=%s suspicion=%.1f" % [pred.S.keys()[pred.state], pred.suspicion])
	await snap("11_predator_click_ignored.png")

	# 3. Injured status.
	pl.health.reset()
	pl.take_hit(null)
	await place(Vector3(6, 0.05, -21), 0.0)
	await frames(5)
	await snap("12_injured_status.png")

	# 4. Downed status.
	pl.take_hit(null)
	await frames(5)
	await snap("13_downed_status.png")

	# 5a. Carrying hint near the tunnel mouth, 5b. push hint while crawling at a carcass.
	pl.health.reset()
	var FoodScript = load("res://scripts/food.gd")
	var f: Node3D = FoodScript.new()
	f.cave = get_tree().get_first_node_in_group("cave")
	main.add_child(f)
	f.global_position = Vector3(6, 0.0, -10.2)
	await place(Vector3(6, 0.05, -9.7), 0.0)
	f.carried_by = pl
	pl.held_food = f
	pl.carrying = true
	await frames(5)
	await snap("15_carry_hint.png")
	pl.release_food()
	f.global_position = Vector3(6, 0.0, -11.2)
	pl.crawling = true
	await place(Vector3(6, 0.05, -10.7), 0.0)
	await frames(8)
	await snap("16_push_hint.png")
	pl.crawling = false
	f.queue_free()
	# 5. Win banner.
	pl.health.reset()
	chamber.count = 2
	chamber.won = true
	chamber._refresh()
	await frames(5)
	await snap("14_session_won.png")
	get_tree().quit()
