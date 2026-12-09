extends Node
## Two-instance test (M4.3): both players dig at the same time, close together and across a chunk
## border. Host and guest each request 24 bites (one per 0.2 s) around the guest player's position; the
## host also cuts a capsule across a chunk boundary. Checks: every accepted edit reaches both peers, the
## guest's checksum reports never disagree, the two terrains end up identical (the runner compares the
## FINAL lines), all queued terrain work finishes, and the worst frame of dig work stays under budget on
## each peer. Run via tests/run_dig_race_test.ps1.

var role := "host"
var port := 24752
var step := 0
var t := 0.0
var wait_t := 0.0
var failed := 0
var _acc := 0.0
var _sent := 0
const BITES := 24

func _ready() -> void:
	if not has_meta("driver"):
		var d := Node.new()
		d.set_script(get_script())
		d.set_meta("driver", true)
		set_process(false)
		get_tree().root.add_child.call_deferred(d)
		return
	var a := OS.get_cmdline_user_args()
	role = "client" if "client" in a else "host"
	for x in a:
		if x.begins_with("--port="):
			port = int(x.trim_prefix("--port="))

func ok(cond: bool, what: String) -> void:
	if not cond:
		failed += 1
	print("RACETEST %s %s: %s" % ["ok  " if cond else "FAIL", role, what])

func scene_name() -> String:
	var cs := get_tree().current_scene
	return cs.name if cs != null else ""

func ts() -> TerrainSync:
	return get_tree().get_first_node_in_group("terrain_sync")

func _cave() -> Node:
	return get_tree().get_first_node_in_group("cave")

func world_ready() -> bool:
	var w := get_tree().get_first_node_in_group("world")
	return w != null and w.has_node("Player2") and ts() != null

func next(s: int) -> void:
	step = s
	wait_t = 0.0
	t = 0.0

func _finish() -> void:
	print("RACETEST DONE %s failed=%d" % [role, failed])
	get_tree().quit(1 if failed > 0 else 0)

func _process(delta: float) -> void:
	if not has_meta("driver"):
		return
	t += delta
	wait_t += delta
	if wait_t > 90.0:
		ok(false, "timeout in step %d (scene %s)" % [step, scene_name()])
		_finish()
		return
	match step:
		0:
			if role == "host":
				NetSession.from_menu = true
				NetSession.terrain_seed = 1
				NetSession.host_game(port)
				get_tree().change_scene_to_file(NetSession.LOBBY_SCENE)
				next(1)
			else:
				NetSession.from_menu = true
				NetSession.join_game("127.0.0.1", port)
				next(1)
		1:
			if role == "host":
				if NetSession.has_remote_peer() and scene_name() == "Lobby":
					NetSession.set_ready(true)
					next(2)
			elif NetSession.connected:
				get_tree().change_scene_to_file(NetSession.LOBBY_SCENE)
				next(2)
		2:
			if role == "host":
				if NetSession.ready_flags.get(2, false):
					NetSession.host_start()
					next(3)
			elif scene_name() == "Lobby" and NetSession.terrain_seed == 1:
				NetSession.set_ready(true)
				next(3)
		3:
			if world_ready():
				ts().verify = true
				_cave().terrain.frame_work_max_ms = 0.0
				next(4)
		4:
			if t > 4.0:     # let both peers settle in the game
				next(5)
		5:
			_dig(delta)
			if _sent >= BITES:
				next(6)
		6:
			# let queued rebuilds and the last network messages finish
			var w: TerrainWorld = _cave().terrain
			if t > 5.0 and w.pending() == 0:
				_report()
				next(7)
		7:
			# the host stays longest: a guest that finishes later (network delay) must not see it leave first
			if t > (9.0 if role == "host" else 4.0):
				_finish()

func _guest_point() -> Vector3:
	var pl: Node = get_tree().get_first_node_in_group("world").get_node("Player2")
	return _cave()._local(pl.global_position) + Vector3(0, 0.8, 0)

## First solid point along a horizontal direction from g (volume space), up to 3.6 m, or g if none.
func _wall(g: Vector3, dir: Vector3) -> Vector3:
	var vol: TerrainVolume = _cave().volume
	var d := 0.3
	while d <= 3.6:
		if vol.sample(g + dir * d) >= 0.0:
			return g + dir * (d + 0.2)
		d += 0.2
	return g

func _empty_count() -> int:
	var vol: TerrainVolume = _cave().volume
	var n := 0
	for i in vol.density.size():
		if vol.density[i] < 0.0:
			n += 1
	return n

## A solid point on a chunk border plane (x or z multiple of 8 m) within 9 m of g, with solid around it.
func _border_point(g: Vector3) -> Dictionary:
	var vol: TerrainVolume = _cave().volume
	var best := {}
	var best_d := INF
	for axis in 2:
		var base := roundf((g.x if axis == 0 else g.z) / 8.0) * 8.0
		for k in range(-1, 2):
			var c := base + 8.0 * k
			for off in range(-18, 19):
				var q := Vector3(c, g.y, g.z + off * 0.5) if axis == 0 else Vector3(g.x + off * 0.5, g.y, c)
				if vol.sample(q) >= 0.0 and vol.sample(q + Vector3(0, 0.5, 0)) >= 0.0 and vol.sample(q - Vector3(0, 0.5, 0)) >= 0.0:
					var d := q.distance_to(g)
					if d < best_d and d < 9.0:
						best_d = d
						best = {"p": q, "axis": axis}
	return best

func _dig(delta: float) -> void:
	_acc += delta
	if _acc < 0.2:
		return
	_acc = 0.0
	if _sent == 0:
		set_meta("empty0", _empty_count())
		set_meta("sum0", _cave().volume.checksum())
	var g := _guest_point()
	var phase := 0.0 if role == "host" else 0.4
	var ang := _sent * TAU / 8.0 + phase
	var dir := Vector3(cos(ang), 0.0, sin(ang))
	if role == "host" and _sent == 5:
		var bp := _border_point(g)
		if bp.is_empty():
			ok(false, "found rock on a chunk border near the guest")
		else:
			var q: Vector3 = bp["p"]
			var along := Vector3(1, 0, 0) if bp["axis"] == 0 else Vector3(0, 0, 1)
			var a := q - along * 1.2
			var b := q + along * 1.2
			var w: TerrainWorld = _cave().terrain
			var ca := Vector3i(a / (w.CHUNK * w.volume.voxel))
			var cb := Vector3i(b / (w.CHUNK * w.volume.voxel))
			ok(ca != cb, "the host's capsule crosses a chunk border (chunks %s and %s)" % [str(ca), str(cb)])
			ts().request_dig("capsule", a, b, 0.65, 2)
	else:
		var p := _wall(g, dir)
		ts().request_dig("sphere", p, p, 0.65, 2)
	_sent += 1

func _report() -> void:
	var w: TerrainWorld = _cave().terrain
	var s := ts()
	ok(s.edit_log.size() == 2 * BITES, "every accepted edit reached this peer (%d of %d)" % [s.edit_log.size(), 2 * BITES])
	ok(w.pending() == 0, "all queued terrain work finished")
	var removed := _empty_count() - int(get_meta("empty0"))
	ok(removed > 50 and w.volume.checksum() != int(get_meta("sum0")), "the bites really removed rock (%d samples became empty, terrain differs from the start; the chamber is wide, so only some directions reach a wall within the 4 m reach)" % removed)
	ok(w.frame_work_max_ms > 0.5, "terrain was rebuilt in budgeted frames (worst %.1f ms)" % w.frame_work_max_ms)
	ok(w.frame_work_max_ms < 20.0, "worst frame of dig work %.1f ms (budget 4 ms, limit 20 ms)" % w.frame_work_max_ms)
	if role == "host":
		ok(s.rejected == 0, "no bite was refused (%d rejected)" % s.rejected)
		ok(s.desyncs == 0 and s.checksum_reports >= 10, "no desync; guest checksum reports received: %d" % s.checksum_reports)
	print("RACETEST FINAL %s edits=%d checksum=%d" % [role, s.edit_log.size(), w.volume.checksum()])
