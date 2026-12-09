extends Node
## Profile of continuous digging (M4.3), solo headless: breaks each bite into carve, surface-nets mesher,
## mesh build, collision smoothing, trimesh collision shape, and the terrain_changed listeners (navigation
## and acoustics), and records real frame times with and without digging.
## Run: godot --headless --path . res://tests/dig_profile.tscn      (add -- walls=N to dig N seconds per wall)
var pl: Node
var cave: Node
var ts: TerrainSync
var t := 0.0
var step := 0
var yaw_i := 0
var last_edits := 0
var rows: Array = []           # per bite: dict of ms
var frames_idle: Array = []
var frames_dig: Array = []
var last_us := 0
var dig_secs := 20.0

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("secs="):
			dig_secs = float(a.trim_prefix("secs="))
	NetSession.terrain_seed = 1
	add_child(load("res://scenes/main.tscn").instantiate())

func _process(_d: float) -> void:
	var now := Time.get_ticks_usec()
	if last_us > 0 and pl != null:
		var ms := (now - last_us) / 1000.0
		if step >= 3:
			frames_dig.append(ms)
		elif step == 0 and t > 1.5:
			frames_idle.append(ms)
	last_us = now

func _physics_process(delta: float) -> void:
	t += delta
	if pl == null:
		pl = get_tree().get_first_node_in_group("players")
		cave = get_tree().get_first_node_in_group("cave")
		ts = get_tree().get_first_node_in_group("terrain_sync")
		return
	if ts.edit_log.size() != last_edits:
		last_edits = ts.edit_log.size()
		var w: TerrainWorld = cave.terrain
		var r := w.prof.duplicate()
		r["chunks"] = w.last_rebuilt_chunks
		r["nav"] = cave.nav.last_update_ms
		rows.append(r)
	match step:
		0:
			if t > 6.0:   # idle baseline
				pl.test_drive = true
				pl.global_position = cave.get_node("deposit").global_position + Vector3(0, 0.05, 0)
				pl.rotation.y = TAU * yaw_i / 8.0
				pl.test_dir = Vector2(0, -1)
				step = 1
				t = 0.0
		1:
			if t > 4.0:
				pl.test_dir = Vector2.ZERO
				step = 2
				t = 0.0
		2:
			if t > 0.4:
				if pl.dig_hint == "Hold R: dig":
					pl.test_dig = true
					pl.test_dir = Vector2(0, -1)
					step = 3
					t = 0.0
				else:
					yaw_i += 1
					step = 0
					t = 4.9
					if yaw_i >= 8:
						print("PROF no diggable wall"); get_tree().quit(1)
		3:
			if t > dig_secs:
				pl.test_dig = false
				_report()

func _stat(vals: Array) -> String:
	if vals.is_empty():
		return "n/a"
	var s := vals.duplicate()
	s.sort()
	var tot := 0.0
	for v in s:
		tot += v
	return "avg %.1f  p95 %.1f  max %.1f" % [tot / s.size(), s[int(s.size() * 0.95)], s[-1]]

func _frames(label: String, f: Array) -> void:
	var over20 := 0
	var over33 := 0
	for v in f:
		if v > 20.0: over20 += 1
		if v > 33.4: over33 += 1
	print("PROF frames %-6s n=%d  %s  | >20ms: %d  >33ms: %d" % [label, f.size(), _stat(f), over20, over33])

func _report() -> void:
	print("PROF ---- %d bites in %.0f s of continuous digging ----" % [rows.size(), dig_secs])
	for k in ["carve", "mesher", "mesh", "relax", "col", "listeners", "nav", "chunks"]:
		var v: Array = []
		for r in rows:
			v.append(float(r[k]))
		print("PROF %-9s ms  %s" % [k, _stat(v)])
	var tot: Array = []
	for r in rows:
		tot.append(float(r["carve"]) + float(r["mesher"]) + float(r["mesh"]) + float(r["relax"]) + float(r["col"]) + float(r["listeners"]))
	print("PROF TOTAL     ms  %s" % _stat(tot))
	_frames("idle", frames_idle)
	_frames("digging", frames_dig)
	get_tree().quit(0)
