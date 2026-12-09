extends Node
## Two-instance test (M3 groundwork): terrain edits inside the PLAYABLE game. Menu-flow session on the
## generated cave; the host digs a wide tunnel into the start chamber, a guest dig is requested near and
## far from its player. Checks: edit replicated, checksums equal, navigation on both peers sees the
## new passage (the big predator-sized class can now reach the start chamber), reach check refuses a
## faraway guest dig, nav update time. Run via tests/run_terrain_game_test.ps1.

var role := "host"
var port := 24692
var step := 0
var t := 0.0
var wait_t := 0.0
var failed := 0
var _len_before := 0.0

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
	print("TGTEST %s %s: %s" % ["ok  " if cond else "FAIL", role, what])

func scene_name() -> String:
	var cs := get_tree().current_scene
	return cs.name if cs != null else ""

func ts() -> TerrainSync:
	return get_tree().get_first_node_in_group("terrain_sync")

func world_ready() -> bool:
	var w := get_tree().get_first_node_in_group("world")
	return w != null and w.has_node("Player2") and ts() != null

func next(s: int) -> void:
	step = s
	wait_t = 0.0
	t = 0.0

func _finish() -> void:
	print("TGTEST DONE %s failed=%d" % [role, failed])
	get_tree().quit(1 if failed > 0 else 0)

func _process(delta: float) -> void:
	if not has_meta("driver"):
		return
	t += delta
	wait_t += delta
	if wait_t > 60.0:
		ok(false, "timeout in step %d (scene %s)" % [step, scene_name()])
		_finish()
		return
	if role == "host":
		_host()
	else:
		_client()

func _cave() -> Node:
	return get_tree().get_first_node_in_group("cave")

func _room_world(i: int) -> Vector3:
	var p: Vector3 = _cave().generator.rooms[i]["pos"]
	return Vector3(p.x, 0.0, p.z)

func _nearest_room() -> int:
	var best := 1
	for j in range(1, _cave().generator.rooms.size()):
		if _room_world(0).distance_to(_room_world(j)) < _room_world(0).distance_to(_room_world(best)):
			best = j
	return best

func _host() -> void:
	match step:
		0:
			NetSession.from_menu = true
			NetSession.terrain_seed = 1
			NetSession.host_game(port)
			get_tree().change_scene_to_file(NetSession.LOBBY_SCENE)
			next(1)
		1:
			if NetSession.has_remote_peer() and scene_name() == "Lobby":
				NetSession.set_ready(true)
				next(2)
		2:
			if NetSession.ready_flags[2]:
				NetSession.host_start()
				next(3)
		3:
			if world_ready():
				next(4)
		4:
			if t > 3.0:
				var c := _cave()
				var k := _nearest_room()
				var a: Vector3 = c.generator.rooms[0]["pos"]
				var b: Vector3 = c.generator.rooms[k]["pos"]
				ok(not c.nav.reachable(_room_world(0) + Vector3(0, 2.5, 0) + Vector3(0, 0, 0), _room_world(k) + Vector3(0, 2.5, 0), true), "before: the big creature cannot reach the start chamber (crawl tunnel only)")
				_len_before = NetSession.has_remote_peer() as float
				var fa := Vector3(a.x, 2.0 + 1.0, a.z)
				var fb := Vector3(b.x, 2.0 + 1.0, b.z)
				ts().request_dig("capsule", fa, fb, 1.0, 99)
				next(41)
		41:
			# the game rebuilds a dig over several frames (budgeted): wait for the work to finish
			if _cave().terrain.pending() == 0 and _cave().nav.last_update_ms > 0.0:
				var c := _cave()
				var k := _nearest_room()
				ok(ts().edit_log.size() == 1, "host applied and logged the edit")
				ok(c.nav.last_update_ms < 150.0, "navigation updated after the dig in %.1f ms" % c.nav.last_update_ms)
				ok(c.nav.reachable(_room_world(0) + Vector3(0, 2.5, 0), _room_world(k) + Vector3(0, 2.5, 0), true), "after: the big creature can reach the start chamber")
				var route: Array = c.path_points(_room_world(k), _room_world(0), true)
				ok(route.size() > 1, "brains' path_points returns a big-creature route through the new tunnel (%d points)" % route.size())
				next(5)
		5:
			if ts().edit_log.size() >= 2 and ts().rejected >= 1 and ts().checksum_reports >= 2:
				ok(true, "guest's near dig accepted (%d edits), far dig refused (%d rejected)" % [ts().edit_log.size(), ts().rejected])
				ok(ts().desyncs == 0 and ts().checksum_reports >= 2, "no desync; checksum reports received: %d" % ts().checksum_reports)
				next(6)
		6:
			if not NetSession.has_remote_peer() or t > 8.0:
				_finish()

func _client() -> void:
	match step:
		0:
			NetSession.from_menu = true
			NetSession.join_game("127.0.0.1", port)
			next(1)
		1:
			if NetSession.connected:
				get_tree().change_scene_to_file(NetSession.LOBBY_SCENE)
				next(2)
		2:
			if scene_name() == "Lobby" and NetSession.terrain_seed == 1:
				NetSession.set_ready(true)
				next(3)
		3:
			if world_ready():
				ts().verify = true
				next(4)
		4:
			if ts().edit_log.size() >= 1 and _cave().terrain.pending() == 0:
				var c := _cave()
				var k := _nearest_room()
				ok(c.nav.reachable(_room_world(0) + Vector3(0, 2.5, 0), _room_world(k) + Vector3(0, 2.5, 0), true), "guest: navigation sees the host's tunnel")
				var pl: Node = get_tree().get_first_node_in_group("world").get_node("Player2")
				var far: Vector3 = c.generator.rooms[k]["pos"]
				ts().request_dig("sphere", far, far, 0.8, 1)
				var near: Vector3 = c._local(pl.global_position) + Vector3(0, 0.8, 0)
				ts().request_dig("sphere", near, near, 0.8, 1)
				set_meta("req_ms", Time.get_ticks_msec())
				next(5)
		5:
			if ts().edit_log.size() >= 2:
				ok(ts().edit_log.size() == 2, "guest received exactly the accepted edits (%d)" % ts().edit_log.size())
				print("TGTEST info guest: own dig visible after %d ms (request to applied, localhost); apply cost on the guest %.1f ms %s" % [Time.get_ticks_msec() - int(get_meta("req_ms")), ts().last_apply_ms, str(_cave().terrain.prof)])
				next(6)
		6:
			if t > 2.0:
				NetSession.leave_to_menu()
				_finish()
