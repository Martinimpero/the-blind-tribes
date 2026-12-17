extends Node
## Phase 1 screenshots (windowed): settings page with controls and video, the play page with Tutorial, the tutorial card and the round-start card.
## Run: SHOT_DIR=<folder> MODE=<menu|tutorial|reveal> Godot --path . --screen 1 res://tests/phase1_shots.tscn
func frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame

func snap(name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(OS.get_environment("SHOT_DIR") + "/" + name)
	print("saved ", name)

func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(OS.get_environment("SHOT_DIR"))
	var mode := OS.get_environment("MODE")
	if mode == "menu":
		var menu: Control = load("res://scenes/menu.tscn").instantiate()
		add_child(menu)
		await frames(30)
		menu._nav_to("play")
		await frames(10)
		await snap("p1_play.png")
		menu._nav_to("settings")
		await frames(10)
		await snap("p1_settings_top.png")
		var sc := menu.get_child(menu.get_child_count() - 1)
		for c in menu.get_children():
			if c is ScrollContainer:
				c.scroll_vertical = 900
		await frames(10)
		await snap("p1_settings_controls.png")
		for c in menu.get_children():
			if c is ScrollContainer:
				c.scroll_vertical = 4000
		await frames(10)
		await snap("p1_settings_video.png")
	else:
		NetSession.round_flag = true
		NetSession.terrain_seed = 1000
		if mode == "tutorial":
			NetSession.tutorial = true
			NetSession.audio_room = true
		var world: Node = load("res://scenes/main.tscn").instantiate()
		add_child(world)
		await frames(90)
		var DevL = load("res://scripts/dev_labels.gd")
		if DevL.on:
			DevL.toggle(get_tree())
		var me := NetSync._local_player()
		if mode == "tutorial":
			await frames(20)
			await snap("p1_tutorial_1.png")
			me.global_position += Vector3(5, 0, 0)
			await frames(5)
			Input.action_press("click")
			await frames(2)
			Input.action_release("click")
			await frames(30)
			await snap("p1_tutorial_2.png")
		else:
			var rm := get_tree().get_first_node_in_group("round")
			await frames(20)
			await snap("p1_reveal.png")
	get_tree().quit()
