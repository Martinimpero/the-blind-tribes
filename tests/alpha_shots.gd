extends Node
## Alpha report screenshots that the older round_shots modes do not cover (windowed, not part of the suite).
## Run: SHOT_DIR=<folder> MODE=<ui|lineup|cling|water|tongue|clash|labs> [SEED=n] Godot --path . --screen 1 res://tests/alpha_shots.tscn
var world: Node
var pl: Node3D
var rend: Node
var cave: Node

func frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame

func snap(name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(OS.get_environment("SHOT_DIR") + "/" + name)
	print("saved ", name)

func _renderer() -> Node:
	for c in world.get_children():
		if c.get_script() == load("res://scripts/perception_renderer.gd"):
			return c
	return null

func _start(seed_: int) -> void:
	NetSession.round_flag = true
	NetSession.terrain_seed = seed_
	world = load("res://scenes/main.tscn").instantiate()
	add_child(world)
	await frames(60)
	pl = get_tree().get_first_node_in_group("players")
	cave = get_tree().get_first_node_in_group("cave")
	rend = _renderer()
	var DevL = load("res://scripts/dev_labels.gd")
	if DevL.on:
		DevL.toggle(get_tree())
	if OS.get_environment("HUNT") != "":
		var rm0 := get_tree().get_first_node_in_group("round")
		rm0.set_physics_process(false)
		rm0.state = rm0.S.HUNT
		rm0.t_left = 150.0

func _find_by_script(n: Node, path: String) -> Node:
	if n.get_script() != null and (n.get_script() as Script).resource_path == path:
		return n
	for c in n.get_children():
		var r := _find_by_script(c, path)
		if r != null:
			return r
	return null

func _ready() -> void:
	var dir := OS.get_environment("SHOT_DIR")
	DirAccess.make_dir_recursive_absolute(dir)
	var mode := OS.get_environment("MODE")
	var seed_ := int(OS.get_environment("SEED")) if OS.get_environment("SEED") != "" else 1000
	if mode == "ui":
		var menu: Control = load("res://scenes/menu.tscn").instantiate()
		add_child(menu)
		await frames(30)
		await snap("ui_01_main.png")
		menu._nav_to("play")
		await frames(10)
		await snap("ui_02_play.png")
		var lp := _find_by_script(menu, "res://scripts/loadout_panel.gd")
		if lp != null:
			lp.visible = true
			await frames(10)
			await snap("ui_03_loadout.png")
			lp.visible = false
		menu._show_join(true)
		menu._ip.text = "192.168.1.20"
		await frames(10)
		await snap("ui_04_join.png")
		menu._show_join(false)
		menu._nav_to("settings")
		await frames(10)
		await snap("ui_05_settings.png")
		menu._nav_to("credits")
		await frames(10)
		await snap("ui_06_credits.png")
		menu._nav_to("quit")
		await frames(10)
		await snap("ui_07_quit.png")
		get_tree().quit()
		return
	if mode == "lineup":
		NetSession.round_flag = true
		NetSession.terrain_seed = seed_
		world = load("res://scenes/main.tscn").instantiate()
		add_child(world)
		await frames(20)
		var rm := get_tree().get_first_node_in_group("round")
		rm.hide_s = 30.0
		await frames(70)
		await snap("lineup_hiding_hider.png")
		get_tree().quit()
		return
	await _start(seed_)
	if mode == "views":
		var views := [["v1_nave_east", Vector3(31.0, 0.3, 27.0), -PI * 0.5], ["v2_crossing", Vector3(44.0, 0.3, 27.0), -PI * 0.5],
			["v3_apse", Vector3(58.0, 0.3, 27.0), -PI * 0.5], ["v4_transept", Vector3(46.0, 0.3, 18.0), 0.0]]
		if seed_ >= 2000 and seed_ < 3000:
			views = [["v1_hub", Vector3(34.0, 0.3, 36.0), 0.0], ["v2_hub_side", Vector3(29.0, 0.3, 30.0), -PI * 0.5], ["v3_ring_shaft", Vector3(20.0, 0.3, 17.5), 0.0], ["v4_tunnel", Vector3(27.0, 0.3, 21.0), PI * 0.8]]
		elif seed_ >= 3000 and seed_ < 4000:
			views = [["v1_mother", Vector3(26.0, 0.3, 30.0), -PI * 0.5], ["v2_burrow", Vector3(18.0, 0.3, 19.0), PI], ["v3_tunnel", Vector3(24.0, 0.3, 20.0), PI * 0.1], ["v4_den", Vector3(49.0, 0.3, 30.0), -PI * 0.5]]
		elif seed_ >= 4000:
			views = [["v1_hall", Vector3(30.0, 0.3, 32.0), -PI * 0.5], ["v2_alcove", Vector3(18.0, 0.3, 13.0), PI * 0.8], ["v3_hall2", Vector3(20.0, 0.3, 20.0), PI], ["v4_east", Vector3(46.0, 0.3, 32.0), -PI * 0.5]]
		for v in views:
			pl.global_position = v[1]
			pl.rotation.y = v[2]
			await frames(20)
			SensoryBus._ready_at.clear()
			SensoryBus.request_action(pl.entity_id, "click")
			await frames(14)
			SensoryBus._ready_at.clear()
			SensoryBus.request_action(pl.entity_id, "click")
			await frames(26)
			await snap(String(v[0]) + ".png")
		get_tree().quit()
		return
	if mode == "hunterview":
		pl.set_role("hunter")
		pl.held = false
		pl.global_position = Vector3(44.0, 0.3, 27.0)
		pl.rotation.y = -PI * 0.5
		await frames(30)
		SensoryBus._ready_at.clear()
		SensoryBus.request_action(pl.entity_id, "click")
		await frames(20)
		SensoryBus.request_action(pl.entity_id, "stomp")
		await frames(30)
		await snap("hunter_nave.png")
		pl.listening_left = 3.0
		await frames(20)
		await snap("hunter_listening.png")
		get_tree().quit()
		return
	if mode == "dig":
		pl.test_drive = true
		var c2: Vector3 = cave.get_node("deposit").global_position
		pl.global_position = c2 + Vector3(0, 0.05, 0)
		pl.rotation.y = PI * 0.5
		pl.test_dir = Vector2(0, -1)
		await get_tree().create_timer(2.0).timeout
		pl.test_dir = Vector2.ZERO
		pl.test_dig = true
		await get_tree().create_timer(4.0).timeout
		pl.test_dig = false
		SensoryBus._ready_at.clear()
		SensoryBus.request_action(pl.entity_id, "click")
		await frames(26)
		await snap("dig_tunnel_mouth.png")
		pl.test_dig = true
		await get_tree().create_timer(3.0).timeout
		pl.test_dig = false
		SensoryBus._ready_at.clear()
		SensoryBus.request_action(pl.entity_id, "click")
		await frames(26)
		await snap("dig_tunnel_inside.png")
		get_tree().quit()
		return
	if mode == "cling":
		var c0: Vector3 = cave.get_node("deposit").global_position
		pl.test_drive = true
		pl.global_position = c0 + Vector3(0, 0.05, 0)
		pl.rotation.y = 0.0
		pl.test_dir = Vector2(0, -1)
		await get_tree().create_timer(5.0).timeout
		pl.test_dir = Vector2.ZERO
		pl.test_cling = true
		pl.test_dir = Vector2(0, -1)
		await get_tree().create_timer(2.5).timeout
		SensoryBus.request_action(pl.entity_id, "click")
		await frames(30)
		await snap("cling_wall.png")
		await get_tree().create_timer(3.0).timeout
		SensoryBus._ready_at.clear()
		SensoryBus.request_action(pl.entity_id, "click")
		await frames(30)
		await snap("cling_ceiling.png")
		print("CLINGING ", pl.clinging)
		get_tree().quit()
		return
	if mode == "water":
		if cave.pools.is_empty():
			print("no pools")
			get_tree().quit()
			return
		var p: Dictionary = cave.pools[0]
		pl.global_position = Vector3(float(p["pos"].x) + float(p["r"]) + 1.5, 0.5, p["pos"].z)
		pl.rotation.y = atan2(-1.0, 0.0)
		await frames(30)
		SensoryBus.request_action(pl.entity_id, "call")
		await frames(40)
		await snap("water_bank.png")
		pl.global_position = Vector3(p["pos"].x, float(p["surface"]) - 0.75, p["pos"].z)
		pl.velocity = Vector3.ZERO
		await frames(40)
		await snap("water_under.png")
		get_tree().quit()
		return
	if mode == "tongue" or mode == "clash":
		world.spawn_player_for_slot(2)
		await frames(20)
		var other: Node3D = world.get_node("Player2")
		var rm := get_tree().get_first_node_in_group("round")
		rm.set_physics_process(false)
		rm.state = rm.S.HUNT
		rm.t_left = 120.0
		pl.test_drive = true
		other.test_drive = true
		pl.set_role("hunter")
		pl.held = false
		other.set_role("hider")
		other.held = false
		NetSession.loadouts[1] = {"hunter": ["tongue", "stomp"], "hider": ["screech", "decoy"]}
		var c1: Vector3 = cave.get_node("deposit").global_position + Vector3(0, 0.05, 0)
		pl.global_position = c1
		pl.rotation.y = 0.0
		other.global_position = c1 + Vector3(0, 0, -(7.0 if mode == "tongue" else 3.5))
		await frames(20)
		if mode == "tongue":
			SensoryBus._busy_at[2] = SensoryBus.now()
			SensoryBus._ready_at.clear()
			SensoryBus.request_action(1, "click")
			await frames(6)
			SensoryBus._ready_at.clear()
			SensoryBus._busy_at[2] = SensoryBus.now()
			SensoryBus.request_action(1, "tongue")
			await get_tree().create_timer(0.3).timeout
			await snap("tongue_pull.png")
		else:
			SensoryBus._ready_at.clear()
			SensoryBus.request_action(1, "click")
			SensoryBus.request_action(2, "click")
			await frames(25)
			await snap("clash_two_players.png")
		get_tree().quit()
		return
	if mode == "labs":
		world.queue_free()
		await frames(5)
		for sc in [["material_lab", "res://scenes/material_lab.tscn"], ["voice_lab", "res://scenes/voice_lab.tscn"], ["art_prototype", "res://scenes/art_prototype.tscn"]]:
			var n: Node = load(sc[1]).instantiate()
			add_child(n)
			await frames(45)
			await snap("lab_%s.png" % sc[0])
			n.queue_free()
			await frames(5)
		get_tree().quit()
		return
	get_tree().quit()
