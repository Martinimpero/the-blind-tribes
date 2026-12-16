extends Node
## Collision jitter probe (headless ok). Drives the player into walls at several angles and
## records per-physics-tick position: sideways reversals, vertical wobble, speed variance.
## Run: Godot --headless --path . res://tests/wall_jitter_probe.tscn -- [terrain]
var pl: Node3D
var terrain := false
var yaw_i := 0
var tick := 0
var warm := 90
const YAWS := 16
const TICKS_PER := 240
var pos: Array = []
var ys: Array = []
var floor_flips := 0
var move_flips := 0
var was_moving := false
var speed_flip_total := 0
var was_floor := true
var report: Array = []

func _ready() -> void:
	terrain = "terrain" in OS.get_cmdline_user_args()
	NetSession.terrain_seed = 1 if terrain else -1
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--seed="):
			terrain = true
			NetSession.terrain_seed = int(arg.substr(7))      # an authored map: 1000 Cathedral, 2000 Deep, 3000 Warren, 4000 Flooded
	add_child(load("res://scenes/main.tscn").instantiate())

func _physics_process(_d: float) -> void:
	if pl == null:
		pl = get_tree().get_first_node_in_group("players")
		return
	if warm > 0:
		warm -= 1
		return
	if tick == 0:
		pl.test_drive = true
		if OS.get_environment("FMA") != "":
			pl.T.max_slope_deg = float(OS.get_environment("FMA"))
		pl.rotation.y = TAU * yaw_i / YAWS
		pl.test_dir = Vector2(0, -1)
		pos.clear()
	pos.append(pl.global_position)
	if yaw_i == int(OS.get_environment("YAW") if OS.get_environment("YAW") != "" else "4") and tick % 6 == 0:
		var nn := Vector3.ZERO
		for k in pl.get_slide_collision_count():
			nn = pl.get_slide_collision(k).get_normal()
		print("T%3d p(%.2f %.2f %.2f) floor %s n(%.2f %.2f %.2f) v(%.2f %.2f %.2f)" % [tick, pl.global_position.x, pl.global_position.y, pl.global_position.z, pl.is_on_floor(), nn.x, nn.y, nn.z, pl.velocity.x, pl.velocity.y, pl.velocity.z])
	if pl.is_on_floor() != was_floor:
		floor_flips += 1
	if pl.is_moving != was_moving:
		move_flips += 1
	was_moving = pl.is_moving
	was_floor = pl.is_on_floor()
	tick += 1
	if tick >= TICKS_PER:
		_analyse()
		tick = 0
		yaw_i += 1
		if yaw_i >= YAWS:
			for r in report:
				print(r)
			get_tree().quit()

func _analyse() -> void:
	# only the second half: the player has met a wall by then (or walked on)
	var n := pos.size()
	var flips := 0
	var ymin := 1e9
	var ymax := -1e9
	var jit := 0.0
	var prev_d := Vector3.ZERO
	var moved := 0.0
	for i in range(n / 2, n):
		var d: Vector3 = pos[i] - pos[i - 1]
		d.y = 0.0
		moved += d.length()
		ymin = minf(ymin, pos[i].y)
		ymax = maxf(ymax, pos[i].y)
		if i > n / 2 and prev_d.length() > 0.0005 and d.length() > 0.0005 and prev_d.dot(d) < 0.0:
			flips += 1
		if i > n / 2:
			jit += (d - prev_d).length()
		prev_d = d
	# what the camera shows: same damping as player_controller._process, at the physics rate
	var cf := Vector2(pos[n / 2].x, pos[n / 2].z)
	var fprev := Vector2.ZERO
	var fjit := 0.0
	for i in range(n / 2 + 1, n):
		var nf: Vector2 = cf.lerp(Vector2(pos[i].x, pos[i].z), 1.0 - exp(-(1.0 / 60.0) / 0.04))
		var fd := nf - cf
		fjit += (fd - fprev).length()
		fprev = fd
		cf = nf
	report.append("yaw %2d  cam-accel-sum %.3f" % [yaw_i, fjit])
	report.append("yaw %2d  moved %.3f m  y-range %.4f  reversals %d  accel-sum %.3f floor-flips %d moving-flips %d" % [yaw_i, moved, ymax - ymin, flips, jit, floor_flips, move_flips])
	move_flips = 0
	floor_flips = 0
