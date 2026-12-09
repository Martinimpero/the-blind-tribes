extends Node
## Tunnel size probe (M3 groundwork, headless). Carves an inclined tunnel of a given radius into solid
## rock and drives the REAL player controller (standing and crawling) up it. Prints a table: does the
## body get through, and how far. Result guides the dig radius and the slope limit for excavation.
##   godot --headless --path . res://tests/tunnel_probe.tscn
const PlayerScript = preload("res://scripts/player_controller.gd")
const ANGLES := [0.0, 10.0, 20.0, 30.0, 40.0, 50.0]
const RADII := [0.35, 0.45, 0.55, 0.7]
const RUN := 3.0
const LEN := 6.0

var cases: Array = []
var ci := 0
var world: TerrainWorld
var pl: CharacterBody3D
var t := 0.0
var rows: Dictionary = {}
var goal_x := 0.0
var phase := 0   # 0 setup, 1 run

var debug_case := false
var slope_override := 0.0

func _ready() -> void:
	for x in OS.get_cmdline_user_args():
		if x.begins_with("slope="):
			slope_override = float(x.trim_prefix("slope="))
		if x.begins_with("case="):
			var f := x.trim_prefix("case=").split(",")
			cases = [[float(f[0]), float(f[1]), f[2] == "crawl"]]
			debug_case = true
			return
	for a in ANGLES:
		for r in RADII:
			for crawl in [false, true]:
				cases.append([a, r, crawl])

func _setup_case() -> void:
	if world != null:
		world.queue_free()
	if pl != null:
		pl.queue_free()
	var c: Array = cases[ci]
	var ang := deg_to_rad(c[0])
	var r: float = c[1]
	var vol := TerrainVolume.new(Vector3i(40, 40, 24), 0.5)
	vol.density.fill(TerrainVolume.SOLID)
	world = TerrainWorld.new()
	add_child(world)
	world.setup(vol)
	var p0 := Vector3(2.0, 3.0, 6.0)
	var p1 := p0 + Vector3(RUN, 0, 0)
	var p2 := p1 + Vector3(cos(ang), sin(ang), 0) * LEN
	world.dig_capsule(p0 - Vector3(1.0, 0, 0), p1, r, 99)
	world.dig_capsule(p1, p2, r, 99)
	world.dig_capsule(p2, p2 + Vector3(1.5, 0, 0), r, 99)
	goal_x = p2.x - 0.5
	pl = PlayerScript.new()
	pl.is_local = true
	pl.fixed_id = 1
	add_child(pl)
	pl.global_position = Vector3(p0.x, p0.y - r + 0.15, p0.z)
	pl.rotation.y = -PI / 2.0     # forward = +x
	pl.test_drive = true
	pl.test_dir = Vector2(0, -1)
	pl.test_mode = "walk"
	if slope_override > 0.0:
		pl.floor_max_angle = deg_to_rad(slope_override)
	pl.test_crawl = c[2]
	t = 0.0
	phase = 1

func _physics_process(delta: float) -> void:
	if ci >= cases.size():
		return
	if phase == 0:
		_setup_case()
		return
	t += delta
	if debug_case and int(t * 60.0) % 30 == 0:
		print("t=%.1f pos=(%.2f %.2f) floor=%s crawl=%s v=(%.2f %.2f)" % [t, pl.global_position.x, pl.global_position.y, pl.is_on_floor(), pl.crawling, pl.velocity.x, pl.velocity.y])
	var done: bool = pl.global_position.x >= goal_x
	if done or t > 14.0:
		var c: Array = cases[ci]
		rows["%d|%.2f|%s" % [int(c[0]), c[1], "crawl" if c[2] else "stand"]] = [done, pl.global_position.x - 2.0, t]
		ci += 1
		phase = 0
		if ci >= cases.size():
			_report()

func _report() -> void:
	print("TUNNELPROBE radius (m) x angle: time to the top, or X if it did not get through (stand / crawl)")
	var head := "angle   "
	for r in RADII:
		head += "r=%.2f        " % r
	print(head)
	for a in ANGLES:
		var line := "%3d deg " % int(a)
		for r in RADII:
			for mode in ["stand", "crawl"]:
				var row: Array = rows["%d|%.2f|%s" % [int(a), r, mode]]
				line += ("%4.1fs" % row[2]) if row[0] else "  X  "
				line += "/" if mode == "stand" else "  "
		print(line)
	get_tree().quit(0)
