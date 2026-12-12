extends Node
## Camera smoothness probe (windowed). Pans at a constant angular speed through the real input
## handler, then walks forward, and reports how even the camera motion is per frame.
## Run: Godot --path . res://tests/jitter_test.tscn -- terrain|flat [fps=N] [vsync=0|1]
## fps=0 means uncapped. Prints one JITTER line. Needs a window (not --headless).
var pl: Node3D
var phase := "warm"
var t := 0.0
var yaw_rates: Array = []
var speeds: Array = []
var dts: Array = []
var last_yaw := 0.0
var last_pos := Vector3.ZERO
var last_cam_yaw := 0.0
var cam_rates: Array = []
var terrain := false

func _ready() -> void:
	var fps := 0
	var vs := 1
	for a in OS.get_cmdline_user_args():
		if a == "terrain": terrain = true
		elif a.begins_with("fps="): fps = int(a.trim_prefix("fps="))
		elif a.begins_with("vsync="): vs = int(a.trim_prefix("vsync="))
	NetSession.terrain_seed = 1 if terrain else -1
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if vs == 1 else DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = fps
	add_child(load("res://scenes/main.tscn").instantiate())
	set_meta("cfg", "%s fps=%d vsync=%d" % ["terrain" if terrain else "flat", fps, vs])

func _stats(a: Array) -> Array:
	if a.is_empty():
		return [0.0, 0.0]
	var m := 0.0
	for v in a: m += v
	m /= a.size()
	var s := 0.0
	for v in a: s += (v - m) * (v - m)
	return [m, sqrt(s / a.size())]

func _process(delta: float) -> void:
	t += delta
	if phase != "warm":
		all_dts.append(delta * 1000.0)
		if delta > 0.025:
			print("JITTER   slow frame #%d (%s, %.1f s in): %.1f ms" % [all_dts.size(), phase, t, delta * 1000.0])
	if pl == null:
		pl = get_tree().get_first_node_in_group("players")
		if pl == null:
			return
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		t = 0.0
	if phase == "warm":
		if t > 1.5:
			phase = "pan"; t = 0.0
			last_cam_yaw = pl.camera.global_rotation.y
		return
	var T = pl.T
	if phase == "pan":
		var ev := InputEventMouseMotion.new()
		ev.relative = Vector2(1.5 * delta / T.mouse_sensitivity, 0.0)
		pl._unhandled_input(ev)
		pl.rotation.y = pl.rotation.y  # applied by the handler
		dts.append(delta * 1000.0)
		var cy: float = pl.camera.global_rotation.y
		cam_rates.append(wrapf(last_cam_yaw - cy, -PI, PI) / delta)  # camera lags body by one frame at most
		last_cam_yaw = cy
		if t > 4.0:
			phase = "walk"; t = 0.0
			pl.test_drive = true
			pl.test_dir = Vector2(0, -1)
			last_pos = pl.camera.global_position
			dts.clear()
	elif phase == "walk":
		var p: Vector3 = pl.camera.global_position
		speeds.append(p.distance_to(last_pos) / delta)
		last_pos = p
		dts.append(delta * 1000.0)
		if t > 4.0:
			_finish()

var all_dts: Array = []
func _finish() -> void:
	var cs := _stats(cam_rates)
	var ss := _stats(speeds)
	var ds := _stats(dts)
	print("JITTER %s | pan angular speed rad/s mean %.3f sd %.3f (target 1.5) | walk speed m/s mean %.3f sd %.3f | frame ms mean %.2f sd %.2f" % [
		get_meta("cfg"), cs[0], cs[1], ss[0], ss[1], ds[0], ds[1]])
	var sorted := all_dts.duplicate()
	sorted.sort()
	var med: float = sorted[sorted.size() / 2]
	var spikes := 0
	var worst := 0.0
	for d in all_dts:
		if d > med * 1.6:
			spikes += 1
		worst = maxf(worst, d)
	var cave = get_tree().get_first_node_in_group("cave")
	print("JITTER   spikes(>1.6x median %.1f ms): %d of %d frames, worst %.1f ms %s" % [med, spikes, all_dts.size(), worst, str(cave.get("stats")) if cave else ""])
	get_tree().quit()
