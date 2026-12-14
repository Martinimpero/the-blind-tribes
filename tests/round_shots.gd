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
		if OS.get_environment("PEERS") != "":
			NetSession.peer_slot = {1: 1, 555: 2, 556: 3}
			NetSession.ready_flags = {1: true, 2: false, 3: true}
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
