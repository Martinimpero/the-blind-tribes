extends Node
## Screenshots for report 10 (windowed, not part of the suite). MODE=styles: the demo level, one picture per cave style.
## Otherwise: sonar, memory, water, clinging, a thrown stone, the burrower's tunnel. Output: docs/report_assets/r10_*.png
const OUT := "res://docs/report_assets/"
var main: Node
var pl: Node3D
var cave: Node3D

func frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame

func snap(name: String) -> void:
	await RenderingServer.frame_post_draw
	var dir := OS.get_environment("SHOT_DIR")
	get_viewport().get_texture().get_image().save_png((dir if dir != "" else OUT) + "/" + name if dir != "" else OUT + name)
	print("saved ", name)

func place(pos: Vector3, yaw: float, pitch: float = 0.0) -> void:
	pl.global_position = pos
	pl.velocity = Vector3.ZERO
	pl.rotation.y = yaw
	pl._pitch = pitch
	pl._prev_pos = pos
	pl._curr_pos = pos
	await frames(4)

func yaw_to(from: Vector3, to: Vector3) -> float:
	var d := to - from
	return atan2(-d.x, -d.z)

func _ready() -> void:
	NetSession.terrain_seed = 1
	var styles := OS.get_environment("MODE") == "styles"
	var contours := OS.get_environment("MODE") == "contours"
	NetSession.demo_level = styles or OS.get_environment("DEMO") == "1"
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await frames(15)
	pl = get_tree().get_first_node_in_group("players")
	cave = get_tree().get_first_node_in_group("cave")
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	pl.set_process_unhandled_input(false)
	pl.test_capture = true
	for p in get_tree().get_nodes_in_group("prey"):
		p.set_physics_process(false)
	var pred: Node3D = get_tree().get_first_node_in_group("predator")
	if pred != null:
		pred.set_physics_process(false)
	# the report shows the map all the time as a wireframe (the demo level's view), with the sonar waves on top
	for n in main.get_children():
		if n.get("_mat") != null and n.has_method("add_pulse") and not contours:
			n._mat.set_shader_parameter("reveal_all", 1.0)
		if n is CanvasLayer and n.get("perception") != null:
			n.visible = false          # the developer overlay
	if contours:
		await _contours()
	elif styles:
		await _styles()
	else:
		await _game()
	get_tree().quit()

## The contour lines as the game draws them (no forced wireframe): a click in three places, plus the demo level's grid.
func _contours() -> void:
	var tag := OS.get_environment("TAG")
	if NetSession.demo_level:
		var r: Dictionary = cave.demo_regions[1]
		var s: Vector3 = r["start"]
		await place(s + Vector3(-1.2, 0.05, 0), yaw_to(s, r["centre"]))
		await get_tree().create_timer(1.5).timeout
		await snap("c_%s_demo_warren.png" % tag)
		return
	var start: Vector3 = cave.get_node("deposit").global_position
	var mouth: Vector3 = cave.mouth
	var spots := [
		["chamber", start + Vector3(0, 0.05, 0), yaw_to(start, mouth), 0.0],
		["tunnel", mouth + (start - mouth).normalized() * 3.0 + Vector3(0, 0.05, 0), yaw_to(start, mouth), 0.0],
		["tunnel_down", mouth + Vector3(0, 0.05, 0), yaw_to(start, mouth), -0.4],
	]
	for sp in spots:
		await place(sp[1], sp[2], sp[3])
		await get_tree().create_timer(1.2).timeout
		SensoryBus._ready_at.clear()
		SensoryBus.request_action(pl.entity_id, "click")
		await get_tree().create_timer(0.55).timeout
		await snap("c_%s_%s_a.png" % [tag, sp[0]])
		await get_tree().create_timer(0.5).timeout
		await snap("c_%s_%s_b.png" % [tag, sp[0]])
	# a long pulse (call): the rings spread far, the grazing floor is where they bunch up
	SensoryBus._ready_at.clear()
	SensoryBus.request_action(pl.entity_id, "call")
	await get_tree().create_timer(1.3).timeout
	await snap("c_%s_call.png" % tag)

func _styles() -> void:
	# a top-down view of each style, lit, with the wireframe contour lines
	cave.set_fullbright(true)
	for n in main.get_children():
		if n is WorldEnvironment:
			n.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
			n.environment.ambient_light_color = Color.WHITE
			n.environment.ambient_light_energy = 1.0
	var cam := Camera3D.new()
	cam.current = true
	cam.far = 600.0
	main.add_child(cam)
	var i := 1
	for r in cave.demo_regions:
		var c: Vector3 = r["centre"]
		cam.global_position = c + Vector3(0, 62.0, 0.01)
		cam.look_at(c, Vector3(0, 0, -1))
		await frames(8)
		await snap("r10_style_%d_%s.png" % [i, String(r["name"]).to_lower()])
		i += 1

func _game() -> void:
	var start: Vector3 = cave.get_node("deposit").global_position
	var mouth: Vector3 = cave.mouth
	# 1. a click toward the tunnel mouth, then the same view 9 s later (explored-area memory)
	await place(start + Vector3(0, 0.05, 0), yaw_to(start, mouth))
	SensoryBus.request_action(pl.entity_id, "click")
	await get_tree().create_timer(0.9).timeout
	await snap("r10_01_click_start.png")
	# 2. water: stand at the edge of a pool and click
	var pool: Dictionary = cave.pools[0]
	var c: Vector3 = pool["pos"]
	var wl: float = cave.waterline_radius(pool)
	var spot := Vector3.INF
	for r in [wl + 2.0, wl + 2.6, wl + 3.2]:
		for k in 16:
			var q: Vector3 = c + Vector3(cos(k * TAU / 16.0), 0.0, sin(k * TAU / 16.0)) * r
			var cell: Vector2i = cave.world_to_cell(q)
			if spot == Vector3.INF and cave.is_open(cell.x, cell.y) and not cave.in_pool(q):
				spot = q
	print("water spot ", spot, " pool ", c, " wl ", wl)
	await place(spot + Vector3(0, 0.05, 0), yaw_to(spot, c), -0.45)
	await get_tree().create_timer(1.0).timeout
	SensoryBus.request_action(pl.entity_id, "click")
	await get_tree().create_timer(0.75).timeout
	await snap("r10_03_water_click.png")
	await get_tree().create_timer(2.0).timeout
	SensoryBus._ready_at.clear()
	SensoryBus.request_action(pl.entity_id, "call")
	await get_tree().create_timer(1.1).timeout
	await snap("r10_04_water_call.png")
	# 4. clinging on a wall: walk into one, grab, move along it, click
	await place(start + Vector3(0, 0.05, 0), TAU * 2.0 / 8.0)
	pl.test_drive = true
	pl.test_dir = Vector2(0, -1)
	await get_tree().create_timer(5.0).timeout
	pl.test_cling = true
	await get_tree().create_timer(4.0).timeout
	SensoryBus._ready_at.clear()
	SensoryBus.request_action(pl.entity_id, "click")
	await get_tree().create_timer(0.8).timeout
	print("clinging: ", pl.clinging)
	await snap("r10_06_clinging.png")
	pl.test_dir = Vector2.ZERO
	pl.test_cling = false
	pl.test_drive = false
	# 5. the burrower digs: feed it a tremor target and let it work, then look at the result lit
	var b: Node3D = get_tree().get_first_node_in_group("burrower")
	if b != null:
		var here: Vector3 = b.global_position
		var dir := Vector3.ZERO
		for a in 12:
			var d := Vector3.RIGHT.rotated(Vector3.UP, a * TAU / 12.0)
			if b.can_enter(here + d * 1.2) and b.can_enter(here + d * 4.0) and b.can_enter(here + d * 8.0):
				dir = d
				break
		if dir != Vector3.ZERO:
			var tgt := here + dir * 12.0
			for k in 26:
				SensoryBus.emit_preset("player_dig_rock", tgt, 1)
				await get_tree().create_timer(1.0).timeout
			print("burrower dug %.1f m" % b.tunnel_m)
			cave.set_fullbright(true)
			for n in main.get_children():
				if n is WorldEnvironment:
					n.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
					n.environment.ambient_light_color = Color.WHITE
					n.environment.ambient_light_energy = 1.0
			var mid: Vector3 = here + dir * (b.tunnel_m * 0.5)
			# from above
			var cam := Camera3D.new()
			cam.current = true
			cam.far = 400.0
			main.add_child(cam)
			cam.global_position = mid + Vector3(0, 22.0, 0.01)
			cam.look_at(mid, Vector3(0, 0, -1))
			await frames(6)
			await snap("r10_08_burrower_tunnel_top.png")
			cam.global_position = here - dir * 4.0 + Vector3(0, 3.5, 0)
			cam.look_at(here + dir * 6.0 + Vector3(0, 0.5, 0), Vector3.UP)
			await frames(6)
			await snap("r10_07_burrower_tunnel_oblique.png")
	# 6. the pool lit, for what water looks like with the lights on
	var cam2 := Camera3D.new()
	cam2.current = true
	main.add_child(cam2)
	cave.set_fullbright(true)
	cam2.global_position = spot + Vector3(0, 2.4, 0)
	cam2.look_at(c, Vector3.UP)
	await frames(6)
	await snap("r10_09_water_lit.png")
