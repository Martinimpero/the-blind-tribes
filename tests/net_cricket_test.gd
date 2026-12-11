extends Node
## Two-instance test (M9.2): crickets over the network. The host runs the crickets; the guest has no cricket nodes
## and must still hear their chirps as ordinary events, from places that are open ground in its own copy of the
## cave. Run via tests/run_net_cricket_test.ps1.

const SE = preload("res://scripts/sensory_event.gd")
var chirps: Array = []

const Tuning = preload("res://resources/tuning.gd")
var role := "host"
var port := 24692
var step := 0
var t := 0.0
var wait_t := 0.0
var failed := 0
var _len_before := 0.0

func _on_ev(ev) -> void:
	if ev.type == SE.Type.AMBIENT and ev.signature == SE.Signature.CRICKET:
		chirps.append(ev.origin)

func _ready() -> void:
	SensoryBus.event_received.connect(_on_ev)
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
	print("CKNETTEST %s %s: %s" % ["ok  " if cond else "FAIL", role, what])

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
	print("CKNETTEST DONE %s failed=%d" % [role, failed])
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
				ok(get_tree().get_nodes_in_group("cricket").size() == Tuning.get_default().cricket_count, "host: %d crickets" % get_tree().get_nodes_in_group("cricket").size())
				next(5)
		5:
			if t > 20.0:
				ok(chirps.size() >= 3, "host: its own chirps are heard too (%d)" % chirps.size())
				next(6)
		6:
			if not NetSession.has_remote_peer() or t > 20.0:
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
				chirps.clear()
				next(4)
		4:
			if t > 18.0:
				ok(get_tree().get_nodes_in_group("cricket").is_empty(), "guest: has no cricket nodes of its own")
				ok(chirps.size() >= 3, "guest: hears the host's crickets (%d chirps in 18 s)" % chirps.size())
				var cave := get_tree().get_first_node_in_group("cave")
				var bad := 0
				for o in chirps:
					var c: Vector2i = cave.world_to_cell(o)
					if not cave.is_open(c.x, c.y):
						bad += 1
				ok(bad == 0, "guest: every chirp comes from open ground in its own cave (%d not)" % bad)
				NetSession.leave_to_menu()
				_finish()
