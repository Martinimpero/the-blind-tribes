extends Node
## Headless test (M8 jitter): camera smoothness while clinging. Render frames run faster than physics ticks
## (Engine.max_fps 240 against 60 physics ticks); a camera that follows the raw body position or basis shows
## the same picture for several frames in a row and then jumps. While climbing the wall and crossing onto the
## ceiling we count frames in which the camera did not move at all, and the evenness of its steps.
## Run: godot --headless --path . res://tests/cling_camera_test.tscn
var t := 0.0
var step := 0
var failed := 0
var pl: Node
var yaw_i := int(OS.get_environment("CLIMB_YAW"))
var last_pos := Vector3.ZERO
var last_basis := Basis.IDENTITY
var frames := 0
var still_frames := 0
var steps: Array = []
var rot_steps: Array = []
var biggest_rot := 0.0

func ok(cond: bool, what: String) -> void:
	if not cond:
		failed += 1
	print("CAMTEST %s: %s" % ["ok  " if cond else "FAIL", what])

func _ready() -> void:
	Engine.max_fps = 240
	NetSession.terrain_seed = 1
	add_child(load("res://scenes/main.tscn").instantiate())

func _process(delta: float) -> void:
	if pl == null or step < 3:
		return
	var c: Camera3D = pl.camera
	var dp := c.global_position.distance_to(last_pos)
	var rot := c.global_transform.basis.get_rotation_quaternion().angle_to(last_basis.get_rotation_quaternion())
	if frames > 0:
		if dp < 1e-5 and rot < 1e-5:
			still_frames += 1
		steps.append(dp)
		rot_steps.append(rot)
		biggest_rot = maxf(biggest_rot, rot)
	frames += 1
	last_pos = c.global_position
	last_basis = c.global_transform.basis

func _physics_process(delta: float) -> void:
	t += delta
	if pl == null:
		pl = get_tree().get_first_node_in_group("players")
		return
	var cave := get_tree().get_first_node_in_group("cave")
	match step:
		0:
			if t > 1.5:
				pl.test_drive = true
				pl.global_position = cave.get_node("deposit").global_position + Vector3(0, 0.05, 0)
				pl.rotation.y = TAU * yaw_i / 8.0
				pl.test_dir = Vector2(0, -1)
				step = 1
				t = 0.0
		1:
			if t > 6.0:
				pl.test_dir = Vector2.ZERO
				pl.test_cling = true
				step = 2
				t = 0.0
		2:
			if t > 0.3:
				pl.test_dir = Vector2(0, -1)
				step = 3
				t = 0.0
		3:
			if t > 8.0:
				var n := steps.size()
				var frac := still_frames / maxf(n, 1.0)
				var mean := 0.0
				for s in steps:
					mean += s
				mean /= maxf(n, 1.0)
				print("CAMTEST info %d frames in 8 s of climbing, %d identical to the one before (%.0f %%), mean step %.4f m, biggest turn in one frame %.2f deg" % [n, still_frames, frac * 100.0, mean, rad_to_deg(biggest_rot)])
				ok(n > 600, "render frames outran physics ticks (%d frames in 8 s)" % n)
				ok(pl.clinging, "clinging the whole time")
				ok(frac < 0.05, "the camera moves on (almost) every frame: %.0f %% identical frames" % (frac * 100.0))
				ok(rad_to_deg(biggest_rot) < 4.0, "no sudden turn from one frame to the next (%.2f deg)" % rad_to_deg(biggest_rot))
				print("CAMTEST DONE failed=%d" % failed)
				get_tree().quit(1 if failed > 0 else 0)
