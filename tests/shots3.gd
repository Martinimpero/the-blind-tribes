extends Node
## Screenshots of the generated terrain cave (windowed). Not part of the test suite.
const OUT := "res://docs/report_assets/"
var main: Node
var pl: Node3D
var cave: Node3D

func frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame

func snap(name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(OUT + name)
	print("saved ", name)

func place(pos: Vector3, yaw: float, pitch: float = 0.0) -> void:
	pl.global_position = pos
	pl.velocity = Vector3.ZERO
	pl.rotation.y = yaw
	pl._pitch = pitch
	pl._prev_pos = pos
	pl._curr_pos = pos
	await frames(4)

func look_at_yaw(from: Vector3, to: Vector3) -> float:
	var d := to - from
	return atan2(-d.x, -d.z)

func _ready() -> void:
	NetSession.terrain_seed = 1
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await frames(15)
	pl = get_tree().get_first_node_in_group("players")
	cave = get_tree().get_first_node_in_group("cave")
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	pl.set_process_unhandled_input(false)
	for p in get_tree().get_nodes_in_group("prey"):
		p.set_physics_process(false)
	var pred: Node3D = get_tree().get_first_node_in_group("predator")
	pred.set_physics_process(false)
	var start: Vector3 = cave.get_node("deposit").global_position
	var mouth: Vector3 = cave.mouth

	# 1. normal view in the start chamber (black world, near-field lines only)
	await place(start + Vector3(-1.5, 0.05, 0), PI / 2)
	await snap("t1_start_chamber_dark.png")
	# 2. a click toward the tunnel mouth
	await place(start + Vector3(0, 0.05, 0), look_at_yaw(start, mouth))
	SensoryBus.request_action(pl.entity_id, "click")
	await get_tree().create_timer(0.9).timeout
	await snap("t2_click_toward_tunnel.png")
	# 3. a call: the long pulse in the start chamber
	SensoryBus.request_action(pl.entity_id, "call")
	await get_tree().create_timer(1.2).timeout
	await snap("t3_call_in_chamber.png")
	# 4. in the crawl tunnel
	pl.crawling = true
	await place(mouth + Vector3(0, 0.05, 0), look_at_yaw(mouth, cave._room_pos(cave.den_room)))
	SensoryBus.request_action(pl.entity_id, "click")
	await get_tree().create_timer(0.9).timeout
	await snap("t4_crawling_in_tunnel.png")
	pl.crawling = false
	# 5. a room with the predator revealed by a call
	var room: Vector3 = cave._room_pos(cave.den_room)
	pred.global_position = room + Vector3(2.0, 0, 0)
	await place(room + Vector3(-2.2, 0.05, 0), PI / -2)
	await get_tree().create_timer(4.0).timeout
	SensoryBus.request_action(pl.entity_id, "call")
	await get_tree().create_timer(1.2).timeout
	await snap("t5_den_room_predator.png")
	# 6. lit view for orientation (developer full-bright)
	cave.set_fullbright(true)
	for n in main.get_children():
		if n is WorldEnvironment:
			n.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
			n.environment.ambient_light_color = Color.WHITE
			n.environment.ambient_light_energy = 1.0
	await place(start + Vector3(0, 0.05, 0), look_at_yaw(start, mouth))
	await snap("t6_lit_start_to_tunnel.png")
	await place(room + Vector3(-3.0, 1.0, 0), PI / -2, -0.15)
	await snap("t7_lit_den_room.png")
	get_tree().quit()
