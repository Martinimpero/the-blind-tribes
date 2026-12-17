extends Node3D
## Contact sheet of the rigged creatures: every animation at its characteristic moment, lit, side view. Windowed, not part of the suite.
## Run: SHOT_DIR=<folder> MODEL=<tribe_mole|hunter_mole> [DIR=res://build/rig_out] Godot --path . --screen 1 res://tests/rig_shots.tscn
const ANIMS := [["idle", 0.3], ["walk", 0.25], ["run", 0.25], ["crawl", 0.25], ["dig", 0.25], ["climb", 0.25], ["cling", 0.0], ["glide", 0.0], ["fall", 0.1], ["strike", 0.55], ["hit", 0.35]]
func _ready() -> void:
	var dir := OS.get_environment("DIR") if OS.get_environment("DIR") != "" else "res://assets/models"
	var model := OS.get_environment("MODEL")
	var ps := load("%s/%s.glb" % [dir, model]) as PackedScene
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.12, 0.12, 0.14)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.6, 0.6, 0.65)
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 30, 0)
	add_child(sun)
	var cols := 4
	for i in ANIMS.size():
		var m := ps.instantiate() as Node3D
		m.position = Vector3((i % cols) * 2.4, 0, -(i / cols) * 2.0)
		m.rotation_degrees.y = 90 + 0     # side view: forward is -Z, so turn it to face the camera's left
		add_child(m)
		var ap: AnimationPlayer = m.find_child("AnimationPlayer", true, false)
		var a: String = ANIMS[i][0]
		ap.play(a)
		ap.seek(float(ANIMS[i][1]) * ap.get_animation(a).length, true)
		ap.pause()
	var cam := Camera3D.new()
	cam.position = Vector3(3.6, 5.5, 5.5)
	add_child(cam)
	cam.look_at_from_position(cam.position, Vector3(3.6, 0.2, -1.8))
	cam.fov = 55
	for i in 5:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(OS.get_environment("SHOT_DIR"))
	get_viewport().get_texture().get_image().save_png(OS.get_environment("SHOT_DIR") + "/rig_" + model + ".png")
	get_tree().quit()
