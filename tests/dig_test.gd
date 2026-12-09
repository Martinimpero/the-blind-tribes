extends Node
## Solo headless test (M4): hold-to-dig. The player walks up to the start chamber wall, claws at it,
## and we check that terrain was removed through TerrainSync, a dig sound event was emitted, the
## navigation changed, and the player stayed put while clawing. Run:
##   godot --headless --path . res://tests/dig_test.tscn
const SE = preload("res://scripts/sensory_event.gd")
var step := 0
var t := 0.0
var failed := 0
var pl: Node
var cave: Node
var yaw_i := 0
var dig_events := 0
var samples_before := 0
var pos_start := Vector3.ZERO
var y_before := 0.0

func ok(cond: bool, what: String) -> void:
	if not cond:
		failed += 1
	print("DIGTEST %s: %s" % ["ok  " if cond else "FAIL", what])

func _ready() -> void:
	NetSession.terrain_seed = 1
	add_child(load("res://scenes/main.tscn").instantiate())
	SensoryBus.event_received.connect(func(ev) -> void:
		if ev.type == SE.Type.DIG:
			dig_events += 1)

func _empty_count() -> int:
	var n := 0
	for z in range(0, cave.volume.nz):
		for y in range(0, cave.volume.ny):
			for x in range(0, cave.volume.nx):
				if cave.volume.get_d(x, y, z) < 0.0:
					n += 1
	return n

var _last_edits := 0
var _cost: Array = []      # ms per bite: chunk rebuild + navigation update, measured right after each edit
var _frame_worst := 0.0

func _physics_process(delta: float) -> void:
	t += delta
	_frame_worst = maxf(_frame_worst, delta * 1000.0)
	var tsn := get_tree().get_first_node_in_group("terrain_sync") as TerrainSync
	if tsn != null and tsn.edit_log.size() != _last_edits:
		_last_edits = tsn.edit_log.size()
		_cost.append(cave.terrain.last_rebuild_ms + cave.nav.last_update_ms)
		pass # print("DIGTEST   bite: rebuild %.1f ms (%d chunks), nav %.1f ms" % [cave.terrain.last_rebuild_ms, cave.terrain.last_rebuilt_chunks, cave.nav.last_update_ms])
	if pl == null:
		pl = get_tree().get_first_node_in_group("players")
		cave = get_tree().get_first_node_in_group("cave")
		return
	match step:
		0:
			if t > 1.5:
				pl.test_drive = true
				var c: Vector3 = cave.get_node("deposit").global_position
				pl.global_position = c + Vector3(0, 0.05, 0)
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
					samples_before = _empty_count()
					pos_start = pl.global_position
					pl.test_dig = true
					pl.test_dir = Vector2(0, -1)
					step = 3
					t = 0.0
				else:
					print("DIGTEST (yaw %d: hint '%s', try the next wall)" % [yaw_i, pl.dig_hint])
					yaw_i += 1
					step = 0
					t = 0.0
					if yaw_i >= 8:
						ok(false, "found a diggable wall in the start chamber")
						_done()
		3:
			if t > 6.0:
				pl.test_dig = false
				var ts: TerrainSync = get_tree().get_first_node_in_group("terrain_sync")
				var gained := _empty_count() - samples_before
				ok(ts.edit_log.size() >= 3, "digging made bites through TerrainSync (%d edits in 6 s)" % ts.edit_log.size())
				ok(gained > 15, "terrain was removed (%d samples became empty)" % gained)
				ok(dig_events >= 3, "digging made sound events the predator can hear (%d)" % dig_events)
				ok(pl.global_position.distance_to(pos_start) < 6.0, "player advanced only into the tunnel it dug")
				ok(rad_to_deg(pl.floor_max_angle) > 60.0, "inside the dug tunnel the player may climb steep floors (%.0f deg)" % rad_to_deg(pl.floor_max_angle))
				ok(cave.nav.last_update_ms > 0.0, "navigation re-evaluated (%.1f ms)" % cave.nav.last_update_ms)
				# phase 2: dig UP at 35 degrees and walk up the tunnel
				y_before = pl.global_position.y
				pl._pitch = deg_to_rad(35.0)
				pl.test_dig = true
				step = 4
				t = 0.0
		4:
			if int(t * 60.0) % 120 == 0:
				print("DIGTEST   t=%.0f y=%.2f edits=%d rej=%d empty=%d" % [t, pl.global_position.y, (get_tree().get_first_node_in_group('terrain_sync') as TerrainSync).edit_log.size(), (get_tree().get_first_node_in_group('terrain_sync') as TerrainSync).rejected, _empty_count()])
			if t > 25.0:
				var rise: float = pl.global_position.y - y_before
				ok(rise > 1.0, "dug upward at 35 degrees and climbed the tunnel (rose %.1f m)" % rise)
				_done()

func _done() -> void:
	if not _cost.is_empty():
		var tot := 0.0
		var mx := 0.0
		for c in _cost:
			tot += c
			mx = maxf(mx, c)
		ok(mx < 80.0 and tot / _cost.size() < 45.0, "performance target: a bite costs under 45 ms on average and 80 ms at worst (rebuild + navigation)")
		print("DIGTEST bite cost (rebuild + nav): avg %.1f ms, worst %.1f ms over %d bites; worst physics frame %.1f ms" % [tot / _cost.size(), mx, _cost.size(), _frame_worst])
	print("DIGTEST DONE failed=%d" % failed)
	get_tree().quit(1 if failed > 0 else 0)
