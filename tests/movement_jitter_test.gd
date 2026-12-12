extends Node
## Movement smoothness, measured separately for walking on the floor, climbing a wall and moving along the ceiling
## (windowed: it needs real frames). For each phase it reports frame times (mean, spread, slow frames, worst), how evenly the
## CAMERA moves from frame to frame (identical frames, spread of the step, biggest turn), and how evenly the BODY moves
## from physics tick to physics tick (collision jitter, independent of rendering).
## Run: Godot --path . --screen 1 res://tests/movement_jitter_test.tscn      (not --headless)
const PHASES := ["floor", "wall", "ceiling"]
var pl: Node3D
var cave: Node
var t := 0.0
var step := 0
var phase := ""
var warm := 0.0
var data := {}          # phase -> {dts, cam_steps, cam_rots, still, body_steps}
var last_cam_pos := Vector3.ZERO
var last_cam_q := Quaternion.IDENTITY
var last_body := Vector3.ZERO
var have_last := false
var ceiling_t := 0.0
var failed := 0

func ok(cond: bool, what: String) -> void:
	if not cond:
		failed += 1
	print("MOVEJITTER %s: %s" % ["ok  " if cond else "FAIL", what])

func _ready() -> void:
	NetSession.terrain_seed = 1
	for p in PHASES:
		data[p] = {"dts": [], "cam": [], "rot": [], "still": 0, "body": []}
	add_child(load("res://scenes/main.tscn").instantiate())

func _process(delta: float) -> void:
	if pl == null or phase == "":
		return
	var d: Dictionary = data[phase]
	d["dts"].append(delta * 1000.0)
	var c: Camera3D = pl.camera
	var q := c.global_transform.basis.get_rotation_quaternion()
	if have_last:
		var dp := c.global_position.distance_to(last_cam_pos)
		var rot := q.angle_to(last_cam_q)
		d["cam"].append(dp)
		d["rot"].append(rot)
		if dp < 1e-5 and rot < 1e-5:
			d["still"] += 1
	have_last = true
	last_cam_pos = c.global_position
	last_cam_q = q

func _physics_process(delta: float) -> void:
	t += delta
	if pl == null:
		pl = get_tree().get_first_node_in_group("players")
		cave = get_tree().get_first_node_in_group("cave")
		return
	if phase != "":
		data[phase]["body"].append(pl.global_position.distance_to(last_body))
	last_body = pl.global_position
	match step:
		0:
			if t > 2.0:
				pl.test_drive = true
				pl.global_position = cave.get_node("deposit").global_position + Vector3(0, 0.05, 0)
				pl.rotation.y = TAU * 2.0 / 8.0
				pl.test_dir = Vector2(0, -1)
				step = 1
				t = 0.0
		1:
			# walking on the floor: skip the first seconds (the start of the walk), then measure 6 s
			if t > 1.0 and phase == "":
				phase = "floor"
				have_last = false
			if t > 7.0:
				pl.test_dir = Vector2.ZERO
				phase = ""
				pl.test_cling = true
				step = 2
				t = 0.0
		2:
			if t > 0.4:
				pl.test_dir = Vector2(0, -1)
				step = 3
				t = 0.0
				phase = "wall"
				have_last = false
		3:
			# climbing: the wall phase lasts until the ceiling is reached (or 9 s)
			if pl.cling_up.y < -0.5:
				ceiling_t += delta
				if phase != "ceiling":
					phase = "ceiling"
					have_last = false
			if ceiling_t > 6.0 or t > 22.0:
				phase = ""
				_report()

func _stats(a: Array) -> Array:
	if a.is_empty():
		return [0.0, 0.0]
	var m := 0.0
	for v in a:
		m += v
	m /= a.size()
	var s := 0.0
	for v in a:
		s += (v - m) * (v - m)
	return [m, sqrt(s / a.size())]

func _report() -> void:
	for p in PHASES:
		var d: Dictionary = data[p]
		var n: int = d["dts"].size()
		if n < 30:
			print("MOVEJITTER %-7s not reached (%d frames)" % [p, n])
			if p == "ceiling":
				print("MOVEJITTER note: the ceiling was not reached in this run")
			else:
				ok(false, "%s phase measured" % p)
			continue
		var ds := _stats(d["dts"])
		var sorted: Array = d["dts"].duplicate()
		sorted.sort()
		var med: float = sorted[n / 2]
		var slow := 0
		var worst := 0.0
		for v in d["dts"]:
			if v > 25.0 or v > med * 1.6:
				slow += 1
			worst = maxf(worst, v)
		var cs := _stats(d["cam"])
		var bs := _stats(d["body"])
		var biggest := 0.0
		for r in d["rot"]:
			biggest = maxf(biggest, r)
		var still_pct := 100.0 * float(d["still"]) / float(n)
		print("MOVEJITTER %-7s frames %d | frame ms mean %.2f sd %.2f median %.2f worst %.1f, slow %d (%.1f %%) | camera step mean %.4f sd %.4f (cv %.2f), identical %.1f %%, biggest turn %.2f deg | body per tick mean %.4f sd %.4f (cv %.2f)" % [
			p, n, ds[0], ds[1], med, worst, slow, 100.0 * slow / n, cs[0], cs[1], cs[1] / maxf(cs[0], 1e-6), still_pct,
			rad_to_deg(biggest), bs[0], bs[1], bs[1] / maxf(bs[0], 1e-6)])
		ok(still_pct < 5.0, "%s: the camera moves on (almost) every frame (%.1f %% identical)" % [p, still_pct])
		ok(rad_to_deg(biggest) < 4.0, "%s: no sudden camera turn (%.2f deg)" % [p, rad_to_deg(biggest)])
		ok(100.0 * slow / n < 2.0, "%s: fewer than 2 %% slow frames (%.1f %%)" % [p, 100.0 * slow / n])
	print("MOVEJITTER DONE failed=%d" % failed)
	get_tree().quit(1 if failed > 0 else 0)
