extends Node
## Windowed only: renders the main menu and the lobby at several window sizes, to check that nothing is cut off.
## Run: SHOT_DIR=<dir> Godot --path . --screen 1 res://tests/ui_shots.tscn
const SIZES := [Vector2i(1280, 720), Vector2i(960, 540), Vector2i(1920, 1080), Vector2i(1280, 600)]

func _ready() -> void:
	var dir := OS.get_environment("SHOT_DIR")
	for sz in SIZES:
		get_window().size = sz
		for page in ["menu", "lobby"]:
			var scene: Control
			if page == "menu":
				scene = load("res://scenes/menu.tscn").instantiate()
			else:
				if multiplayer.multiplayer_peer == null or not NetSession.is_host():
					NetSession.host_game(24681)
				NetSession.terrain_seed = 1000
				scene = load("res://scenes/lobby.tscn").instantiate()
			add_child(scene)
			for i in 8:
				await get_tree().process_frame
			get_viewport().get_texture().get_image().save_png("%s/%s_%dx%d.png" % [dir, page, sz.x, sz.y])
			scene.queue_free()
			await get_tree().process_frame
	get_tree().quit()
