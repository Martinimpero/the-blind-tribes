extends Node
## Screenshots of the round interface in a real window (not part of the suite): lobby, hiding period, hunt HUD for both roles,
## caught state, result screen. Run: SHOT_DIR=<folder> Godot --path . --screen 1 res://tests/round_shots.tscn
var world: Node
var rm: Node
var pl: Node3D

func frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame

func snap(name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(OS.get_environment("SHOT_DIR") + "/" + name)
	print("saved ", name)

func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(OS.get_environment("SHOT_DIR"))
	if OS.get_environment("MODE") == "menu":
		var menu: Node = load("res://scenes/menu.tscn").instantiate()
		add_child(menu)
		await frames(20)
		await snap("m1_menu.png")
		menu._show_join(true)
		menu._ip.text = "192.168.1.20"
		await frames(10)
		await snap("m2_join.png")
		menu._show_join(false)
		menu._advanced_box.visible = true
		await frames(10)
		await snap("m3_advanced.png")
		get_tree().quit()
		return
	# 1. the lobby, hosting, one guest slot empty
	if OS.get_environment("MODE") == "lobby":
		NetSession.round_flag = true
		NetSession.from_menu = true
		NetSession.host_game()
		if OS.get_environment("SEED") != "":
			NetSession.terrain_seed = int(OS.get_environment("SEED"))
		if OS.get_environment("PEERS") != "":
			NetSession.peer_slot = {1: 1, 555: 2, 556: 3}
			NetSession.ready_flags = {1: true, 2: false, 3: true}
		if OS.get_environment("WIN") != "":
			get_window().size = Vector2i(int(OS.get_environment("WIN").split("x")[0]), int(OS.get_environment("WIN").split("x")[1]))
		var lobby: Node = load("res://scenes/lobby.tscn").instantiate()
		add_child(lobby)
		await frames(20)
		await snap("1_lobby.png")
		get_tree().quit()
		return
	if OS.get_environment("MODE") == "sonar":
		NetSession.round_flag = true
		NetSession.terrain_seed = 1
		world = load("res://scenes/main.tscn").instantiate()
		add_child(world)
		await frames(60)
		pl = get_tree().get_first_node_in_group("players")
		SensoryBus.request_action(pl.entity_id, "click")
		await frames(40)
		await snap("s1_click.png")
		pl.rotate_y(PI * 0.6)
		SensoryBus.request_action(pl.entity_id, "click")
		await frames(40)
		await snap("s2_click.png")
		get_tree().quit()
		return
	if OS.get_environment("MODE") == "materials":
		# the textured sensory terrain: every solid sample around the player is repainted by compass sector (earth, sediment, soft
		# rock, hard rock, masonry), then one loud pulse per sector. REVEAL=1 shows the whole pattern (pulse at full strength).
		NetSession.round_flag = true
		NetSession.terrain_seed = int(OS.get_environment("SEED")) if OS.get_environment("SEED") != "" else 1
		world = load("res://scenes/main.tscn").instantiate()
		add_child(world)
		await frames(60)
		pl = get_tree().get_first_node_in_group("players")
		var DevL3 = load("res://scripts/dev_labels.gd")
		if DevL3.on:
			DevL3.toggle(get_tree())
		var rend3: Node
		for c in world.get_children():
			if c.get_script() == load("res://scripts/perception_renderer.gd"):
				rend3 = c
		var cv3 = rend3.cave
		MaterialLab.repaint(cv3, pl.global_position)
		rend3._setup_material_colours()
		rend3.set_textured(OS.get_environment("TEX") != "0")
		for pr in get_tree().get_nodes_in_group("predator"):
			pr.queue_free()
		if OS.get_environment("WATER") != "" and not cv3.pools.is_empty():
			var pool: Dictionary = cv3.pools[0]
			var pc: Vector3 = pool["pos"]
			pc = cv3._world(pc)
			pl.global_position = Vector3(pc.x + float(pool["r"]) * 0.6, float(pool["surface"]) + 0.3, pc.z)
			pl.rotation.y = PI / 2.0
			pl.velocity = Vector3.ZERO
			await frames(40)
			SensoryBus.request_action(pl.entity_id, "click")
			await frames(30)
			await snap("w_pool.png")
			await frames(25)
			await snap("w_pool2.png")
			get_tree().quit()
			return
		var names3 := ["earth", "sediment", "soft", "hard", "masonry"]
		for k in 5:
			var mid := -PI + (float(k) + 0.5) * TAU / 5.0
			pl.rotation.y = atan2(-cos(mid), -sin(mid))
			await frames(5)
			SensoryBus.request_action(pl.entity_id, "click")
			await frames(int(OS.get_environment("WAIT")) if OS.get_environment("WAIT") != "" else 30)
			await snap("t_%d_%s.png" % [k, names3[k]])
		get_tree().quit()
		return
	if OS.get_environment("MODE") == "memory":
		NetSession.round_flag = true
		NetSession.terrain_seed = 1
		world = load("res://scenes/main.tscn").instantiate()
		add_child(world)
		await frames(60)
		pl = get_tree().get_first_node_in_group("players")
		SensoryBus.request_action(pl.entity_id, "call")
		await frames(40)
		await snap("k1_call.png")
		await frames(1000)      # the pulse is long gone: only the memory is left
		await snap("k2_after_walk_and_wait.png")
		get_tree().quit()
		return
	if OS.get_environment("MODE") == "geo":
		NetSession.round_flag = true
		NetSession.terrain_seed = int(OS.get_environment("SEED")) if OS.get_environment("SEED") != "" else 1
		world = load("res://scenes/main.tscn").instantiate()
		add_child(world)
		await frames(60)
		pl = get_tree().get_first_node_in_group("players")
		var rend: Node
		var DevL = load("res://scripts/dev_labels.gd")
		if DevL.on:
			DevL.toggle(get_tree())                   # the real view: no developer labels
		for c in world.get_children():
			if c.get_script() == load("res://scripts/perception_renderer.gd"):
				rend = c
		rend._mat.set_shader_parameter("reveal_all", 1.0)
		var cave = rend.cave
		var y0: float = pl.global_position.y
		var pools = cave.get("pools")
		print("GEO pools ", 0 if pools == null else pools.size())
		var n := 0
		if pools != null and pools.size() > 0:
			var pp: Vector3 = pools[0]["pos"]
			var best := Vector3(pp.x, y0, pp.z)
			var bd := 1000.0
			for a in 16:                                  # an open spot about 2.5 m from the waterline, looking at the pool
				var dir := Vector3(cos(a * TAU / 16.0), 0.0, sin(a * TAU / 16.0))
				var cand: Vector3 = pp + dir * (float(pools[0]["r"]) + 2.5)
				if cave.is_open(cave.world_to_cell(cand).x, cave.world_to_cell(cand).y):
					var dd: float = absf(cand.x - pp.x)
					if dd < bd:
						bd = dd
						best = Vector3(cand.x, y0, cand.z)
			pl.global_position = best
			pl.rotation.y = atan2(-(pp.x - best.x), -(pp.z - best.z))
			pl._pitch = -0.45
			rend._mat.set_shader_parameter("reveal_all", 0.0)       # the real view: only what a call shows
			await frames(30)
			SensoryBus.request_action(pl.entity_id, "call")
			await frames(30)
			await snap("g_pool.png")
			pl._pitch = 0.0
			rend._mat.set_shader_parameter("reveal_all", 1.0)
		var cells: Array = []
		for j in range(0, cave.GH, 14):
			for i in range(0, cave.GW, 14):
				if cave.is_open(i, j):
					cells.append(cave.cell_center(Vector2i(i, j)))
		var step: int = maxi(1, cells.size() / 5)
		for k in range(0, cells.size(), step):
			if n >= 5:
				break
			pl.global_position = Vector3(cells[k].x, y0, cells[k].z)
			pl.rotation.y = float(k) * 0.9
			await frames(30)
			await snap("g_spot%d.png" % n)
			n += 1
		get_tree().quit()
		return
	if OS.get_environment("MODE") == "ruin":
		NetSession.round_flag = true
		NetSession.terrain_seed = int(OS.get_environment("SEED")) if OS.get_environment("SEED") != "" else 1
		world = load("res://scenes/main.tscn").instantiate()
		add_child(world)
		await frames(60)
		pl = get_tree().get_first_node_in_group("players")
		var DevL2 = load("res://scripts/dev_labels.gd")
		if DevL2.on:
			DevL2.toggle(get_tree())
		var rend2: Node
		for c in world.get_children():
			if c.get_script() == load("res://scripts/perception_renderer.gd"):
				rend2 = c
		rend2._mat.set_shader_parameter("reveal_all", 1.0)
		var cv = rend2.cave
		var y2: float = pl.global_position.y
		var k := 0
		for rn in cv.ruins:
			var ang: float = rn["angle"]
			var radial := Vector3(cos(ang), 0.0, sin(ang))
			pl.global_position = Vector3(rn["pos"].x, y2, rn["pos"].z) - radial * 2.6
			pl.rotation.y = atan2(-radial.x, -radial.z)
			await frames(30)
			await snap("r_ruin%d.png" % k)
			k += 1
		get_tree().quit()
		return
	if OS.get_environment("MODE") == "cathedral":
		NetSession.round_flag = true
		NetSession.terrain_seed = int(OS.get_environment("SEED")) if OS.get_environment("SEED") != "" else 1000
		world = load("res://scenes/main.tscn").instantiate()
		add_child(world)
		await frames(60)
		pl = get_tree().get_first_node_in_group("players")
		var rendc: Node
		for c in world.get_children():
			if c.get_script() == load("res://scripts/perception_renderer.gd"):
				rendc = c
		if OS.get_environment("TEX") != "0":
			rendc.set_textured(true)
		var views := [["c1_nave_east", Vector3(31.0, 0.3, 27.0), -PI * 0.5], ["c2_crossing", Vector3(44.0, 0.3, 27.0), -PI * 0.5],
			["c3_apse", Vector3(58.0, 0.3, 27.0), -PI * 0.5], ["c4_transept", Vector3(46.0, 0.3, 18.0), 0.0], ["c5_gallery_stair", Vector3(27.0, 0.3, 26.0), -PI * 0.5]]
		var sd: int = NetSession.terrain_seed
		if sd >= 2000 and sd < 3000:
			views = [["d1_hub", Vector3(34.0, 0.3, 36.0), 0.0], ["d2_hub_side", Vector3(29.0, 0.3, 30.0), -PI * 0.5], ["d3_ring_shaft", Vector3(20.0, 0.3, 17.5), 0.0], ["d4_tunnel", Vector3(27.0, 0.3, 21.0), PI * 0.8]]
		elif sd >= 3000 and sd < 4000:
			views = [["w1_mother", Vector3(26.0, 0.3, 30.0), -PI * 0.5], ["w2_burrow", Vector3(18.0, 0.3, 19.0), PI], ["w3_tunnel", Vector3(24.0, 0.3, 20.0), PI * 0.1], ["w4_den", Vector3(49.0, 0.3, 30.0), -PI * 0.5]]
		elif sd >= 4000:
			views = [["f1_great_hall", Vector3(30.0, 0.3, 32.0), -PI * 0.5], ["f2_alcove", Vector3(18.0, 0.3, 13.0), PI * 0.8], ["f3_hall", Vector3(20.0, 0.3, 20.0), PI], ["f4_east", Vector3(46.0, 0.3, 32.0), -PI * 0.5]]
		for v in views:
			pl.global_position = v[1]
			pl.rotation.y = v[2]
			await frames(20)
			SensoryBus.request_action(pl.entity_id, "click")
			await frames(14)
			SensoryBus.request_action(pl.entity_id, "click")
			await frames(26)
			await snap(String(v[0]) + ".png")
		if OS.get_environment("OVERVIEW") != "":
			rendc._mat.set_shader_parameter("reveal_all", 1.0)
			pl.global_position = Vector3(46.0, 0.3, 27.0)
			await frames(20)
			await snap("c9_overview.png")
		get_tree().quit()
		return
	if OS.get_environment("MODE") == "tunnel":
		NetSession.round_flag = true
		NetSession.terrain_seed = int(OS.get_environment("SEED")) if OS.get_environment("SEED") != "" else 1
		world = load("res://scenes/main.tscn").instantiate()
		add_child(world)
		await frames(60)
		pl = get_tree().get_first_node_in_group("players")
		var rend4: Node
		for c in world.get_children():
			if c.get_script() == load("res://scripts/perception_renderer.gd"):
				rend4 = c
		var ts = world.get_node("TerrainSync")
		var cv4 = rend4.cave
		var fw := -pl.global_transform.basis.z
		var a4: Vector3 = pl.global_position + Vector3.UP * 0.4
		ts.request_dig("capsule", cv4._local(a4), cv4._local(a4 + fw * 7.0), 0.55, 100)
		ts.request_dig("capsule", cv4._local(a4 + fw * 4.0), cv4._local(a4 + fw * 4.0 + pl.global_transform.basis.x * 5.0), 0.55, 100)
		await frames(40)
		pl.global_position = a4 - Vector3.UP * 0.4 - fw * 1.0
		await frames(20)
		SensoryBus.request_action(pl.entity_id, "call")
		await frames(25)
		await snap("t1_tunnel_call.png")
		pl.global_position = a4 + fw * 3.0 - Vector3.UP * 0.4
		await frames(20)
		SensoryBus.request_action(pl.entity_id, "click")
		await frames(25)
		await snap("t2_inside_tunnel.png")
		rend4._mat.set_shader_parameter("reveal_all", 1.0)
		pl.global_position = a4 - fw * 4.0 - Vector3.UP * 0.4
		await frames(20)
		await snap("t3_tunnel_overview.png")
		get_tree().quit()
		return
	if OS.get_environment("MODE") == "result":
		NetSession.round_flag = true
		NetSession.terrain_seed = 2
		world = load("res://scenes/main.tscn").instantiate()
		add_child(world)
		await frames(40)
		rm = get_tree().get_first_node_in_group("round")
		rm.set_physics_process(false)
		NetSession.scores = {1: 6, 2: 4, 3: 9, 4: 3}
		rm.report = [
			{"slot": 1, "hunter": true, "fate": "caught 2 of 3", "pts": 2, "moves": 14},
			{"slot": 2, "hunter": false, "fate": "caught at 1:52  (1 close calls, 1 decoys)", "pts": 2, "moves": 6},
			{"slot": 3, "hunter": false, "fate": "survived  (2 close calls, 0 decoys)", "pts": 4, "moves": 8},
			{"slot": 4, "hunter": false, "fate": "caught at 2:40", "pts": 0, "moves": 3}]
		rm.result_title = "THE HUNTER WINS"
		rm.result_stats = "Round 2      Hunt 2:51      Caught 2 / 3"
		rm.scores_text = rm.summary_text()
		rm.state = rm.S.ENDED
		rm.won = true
		await frames(40)
		await snap("e1_result.png")
		get_tree().quit()
		return
	if OS.get_environment("MODE") == "status":
		NetSession.round_flag = true
		NetSession.terrain_seed = 1
		world = load("res://scenes/main.tscn").instantiate()
		add_child(world)
		await frames(60)
		var rm7: Node = get_tree().get_first_node_in_group("round")
		var me7 = get_tree().get_first_node_in_group("players")
		var cv7: Node = rm7.cave
		var r07: Vector3 = cv7.generator.rooms[0]["pos"]
		me7.global_position = cv7._world(Vector3(r07.x, 0.05, r07.z))
		await frames(20)
		await snap("s_nest.png")                 # in the nest
		me7.global_position += Vector3(60, 0, 0)
		await frames(40)
		SensoryBus._ready_at.clear()
		me7._hush_left = 5.0
		await frames(30)
		print("HUSHLEFT ", me7._hush_left)
		await snap("s_hush_wounded.png")
		me7.hits = 1
		await frames(10)
		await snap("s_wounded.png")
		me7.dead = true
		await frames(30)
		await snap("s_out.png")
		get_tree().quit()
		return
	if OS.get_environment("MODE") == "hitfx":
		NetSession.round_flag = true
		world = load("res://scenes/main.tscn").instantiate()
		add_child(world)
		await frames(60)
		var rm6: Node = get_tree().get_first_node_in_group("round")
		var me6 = get_tree().get_first_node_in_group("players")
		for k in ["hit_taken", "hit_caught", "strike_hit", "strike_caught", "strike_miss"]:
			rm6._hitfx.play(k)
			await get_tree().create_timer(float(HitFx.LEN[k]) * 0.35).timeout
			await snap("h_%s.png" % k)
			await get_tree().create_timer(1.5).timeout
		get_tree().quit()
		return
	if OS.get_environment("MODE") == "pause":
		NetSession.round_flag = true
		world = load("res://scenes/main.tscn").instantiate()
		add_child(world)
		await frames(60)
		var su: Node = world.find_child("SessionUI", true, false)
		if su == null:
			for c in world.get_children():
				if c.has_method("_open_pause"):
					su = c
		su._open_pause()
		su._help_btn.pressed.emit()
		await frames(10)
		await snap("p_pause.png")
		var me5 = get_tree().get_first_node_in_group("players")
		me5.apply_effect("hit_taken", 1.5)
		su._pause_root.visible = false
		get_tree().paused = false
		await frames(5)
		await snap("p_hit.png")
		get_tree().quit()
		return
	if OS.get_environment("MODE") == "showcase":
		# The integrated visual prototype, in the real game on the Ancient Ruins map: the Great Hall (arch, masonry pillars), rock,
		# a hunter and a hider as sensory silhouettes side by side. Shot 1 shows the geometry (developer reveal-all), shot 2 is the
		# real view after a loud pulse.
		NetSession.round_flag = true
		NetSession.terrain_seed = 4
		world = load("res://scenes/main.tscn").instantiate()
		add_child(world)
		await frames(60)
		pl = get_tree().get_first_node_in_group("players")
		var DevL5 = load("res://scripts/dev_labels.gd")
		if DevL5.on:
			DevL5.toggle(get_tree())
		var rend5: Node
		for c in world.get_children():
			if c.get_script() == load("res://scripts/perception_renderer.gd"):
				rend5 = c
		var hall: Dictionary = {}
		for rn in rend5.cave.ruins:
			if rn.get("hall", false):
				hall = rn
		var hp: Vector3 = hall["pos"]
		var y5: float = pl.global_position.y
		var radial5 := Vector3(0, 0, 1)
		pl.global_position = Vector3(hp.x, y5, hp.z) - radial5 * 3.4
		pl.rotation.y = atan2(-radial5.x, -radial5.z)
		var tang5 := Vector3(1, 0, 0)
		var hs: MeshInstance3D = rend5._make_silhouette(2, 1.0, 2)
		hs.global_position = Vector3(hp.x, y5, hp.z) - radial5 * 1.1 + tang5 * 0.9
		hs.rotation.y = 0.9
		var hd: MeshInstance3D = rend5._make_silhouette(1, 1.0, 0)
		hd.global_position = Vector3(hp.x, y5, hp.z) - radial5 * 1.1 - tang5 * 0.9
		hd.rotation.y = -0.9
		rend5._mat.set_shader_parameter("reveal_all", 1.0)
		await frames(30)
		await snap("v1_hall_silhouettes.png")
		rend5._mat.set_shader_parameter("reveal_all", 0.0)
		await frames(10)
		SensoryBus.request_action(pl.entity_id, "call")
		await frames(40)
		await snap("v2_hall_real_view.png")
		get_tree().quit()
		return
	if OS.get_environment("MODE") == "creature":
		NetSession.round_flag = true
		NetSession.terrain_seed = 1
		world = load("res://scenes/main.tscn").instantiate()
		add_child(world)
		await frames(60)
		pl = get_tree().get_first_node_in_group("players")
		var rend3: Node
		for c in world.get_children():
			if c.get_script() == load("res://scripts/perception_renderer.gd"):
				rend3 = c
		var fwd := -pl.global_transform.basis.z
		pl._pitch = -0.32
		var k3 := 0
		for fac in [0, 2]:
			var sil: MeshInstance3D = rend3._make_silhouette(2 if fac == 2 else 1, 1.0, [0, 1, 2][fac])
			sil.global_position = pl.global_position + fwd * 3.4 + pl.global_transform.basis.x * (k3 * 2 - 1) * 1.2 + Vector3.UP * float(sil.get_meta("lift"))
			sil.rotation.y = pl.rotation.y + PI * 0.5
			k3 += 1
		await frames(10)
		await snap("c_creatures.png")
		get_tree().quit()
		return
	if OS.get_environment("MODE") == "hunter":
		NetSession.round_flag = true
		NetSession.terrain_seed = int(OS.get_environment("SEED")) if OS.get_environment("SEED") != "" else 1
		world = load("res://scenes/main.tscn").instantiate()
		add_child(world)
		await frames(30)
		rm = get_tree().get_first_node_in_group("round")
		rm.hide_s = 1.0
		rm.hunt_s = 60.0
		pl = get_tree().get_first_node_in_group("players")
		pl.set_role("hunter")
		await frames(20)
		pl.set_role("hunter")
		rm.set_physics_process(false)          # a solo shot has no hiders: keep the round from ending at once
		rm.state = rm.S.HUNT
		rm.t_left = 120.0
		SensoryBus.request_action(pl.entity_id, "call")
		SensoryBus.request_action(pl.entity_id, "stomp")
		pl.test_melee = true
		await frames(40)
		await snap("h1_hunter_1280.png")
		pl.listening_left = 3.0
		await frames(20)
		await snap("h3_listening.png")
		pl.listening_left = 0.0
		pl.overload_left = 3.0
		await frames(20)
		await snap("h4_overload.png")
		pl.overload_left = 0.0
		get_window().size = Vector2i(960, 540)
		await frames(20)
		await snap("h2_hunter_960.png")
		get_tree().quit()
		return
	# 2. a round: hiding, hunt, hunter's view, caught, result
	NetSession.round_flag = true
	NetSession.terrain_seed = 1
	world = load("res://scenes/main.tscn").instantiate()
	add_child(world)
	await frames(30)
	rm = get_tree().get_first_node_in_group("round")
	rm.hide_s = 4.0
	rm.hunt_s = 60.0
	pl = get_tree().get_first_node_in_group("players")
	await frames(60)
	await snap("2_hiding_hider.png")
	while rm.state == rm.S.HIDING:
		await frames(10)
	await frames(30)
	await snap("3_hunt_hider.png")
	pl.set_role("hunter")
	await frames(30)
	await snap("4_hunt_hunter.png")
	pl.set_role("hider")
	pl.health.catch_now()
	await frames(40)
	await snap("5_caught.png")
	await frames(120)
	await snap("6_result.png")
	get_tree().quit()
