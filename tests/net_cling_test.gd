extends Node
## Two-instance test (M8.3): the guest climbs a wall and the ceiling of the start chamber; the host's
## copy of the guest (the puppet) must show the climb: clinging flag, tilted body, up vector, and the
## way back to upright. The guest also checks the host's player stays upright. Run via tests/run_net_cling_test.ps1.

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
	print("CLNETTEST %s %s: %s" % ["ok  " if cond else "FAIL", role, what])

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
	print("CLNETTEST DONE %s failed=%d" % [role, failed])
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
			# the guest walks to the wall and grabs it
			var pup: Node = get_tree().get_first_node_in_group("world").get_node("Player2")
			if pup.net_clinging and pup.global_position.y > 1.5:
				ok(pup.global_transform.basis.y.y < 0.9, "host: the guest's copy is tilted onto the wall (up.y %.2f, y %.2f m)" % [pup.global_transform.basis.y.y, pup.global_position.y])
				ok(absf(pup.global_transform.basis.determinant() - 1.0) < 0.01, "host: the copy's body stays a proper rotation")
				var own: Node = get_tree().get_first_node_in_group("world").get_node("Player")
				ok(own.global_transform.basis.y.y > 0.99 and not own.clinging, "host: its own player stays upright")
				next(5)
		5:
			var pup2: Node = get_tree().get_first_node_in_group("world").get_node("Player2")
			if pup2.net_clinging and pup2.global_transform.basis.y.y < -0.3:
				ok(true, "host: the guest's copy hangs on the ceiling (up.y %.2f)" % pup2.global_transform.basis.y.y)
				next(6)
		6:
			var pup3: Node = get_tree().get_first_node_in_group("world").get_node("Player2")
			if not pup3.net_clinging and pup3.global_transform.basis.y.y > 0.95:
				ok(true, "host: after the guest lets go its copy is upright again")
				next(7)
		7:
			var pup4: Node = get_tree().get_first_node_in_group("world").get_node("Player2")
			if pup4.global_position.y < 0.8 or t > 10.0:
				ok(pup4.global_position.y < 0.8, "host: the copy fell back to the floor (y %.2f)" % pup4.global_position.y)
				next(8)
		8:
			# now the host climbs and the guest watches (the snapshot path)
			if t > 1.0:
				var me: Node = get_tree().get_first_node_in_group("world").get_node("Player")
				me.test_drive = true
				me.rotation.y = TAU * 2.0 / 8.0
				me.test_dir = Vector2(0, -1)
				next(9)
		9:
			if t > 5.0:
				var me2: Node = get_tree().get_first_node_in_group("world").get_node("Player")
				me2.test_cling = true
				next(10)
		10:
			if not NetSession.has_remote_peer() or t > 40.0:
				ok(not NetSession.has_remote_peer(), "host: the guest watched the climb and left")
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
				next(4)
		4:
			if t > 3.0:
				var pl: Node = get_tree().get_first_node_in_group("world").get_node("Player2")
				pl.test_drive = true
				pl.rotation.y = TAU * 2.0 / 8.0
				pl.test_dir = Vector2(0, -1)
				next(5)
		5:
			if t > 5.0:
				var pl2: Node = get_tree().get_first_node_in_group("world").get_node("Player2")
				pl2.test_cling = true
				next(6)
		6:
			var pl3: Node = get_tree().get_first_node_in_group("world").get_node("Player2")
			if pl3.clinging and pl3.cling_up.y < -0.5 and t > 1.0:
				next(7)
			elif t > 25.0:
				ok(false, "guest: reached the ceiling in 25 s (up.y %.2f)" % pl3.cling_up.y)
				_finish()
		7:
			var hp: Node = get_tree().get_first_node_in_group("world").get_node("Player")
			if t > 3.0:
				ok(hp.global_transform.basis.y.y > 0.99 and not hp.net_clinging, "guest: the host's player stays upright")
				var pl4: Node = get_tree().get_first_node_in_group("world").get_node("Player2")
				pl4.test_dir = Vector2.ZERO
				pl4.test_cling = false
				next(8)
		8:
			if t > 8.0:
				var pl5: Node = get_tree().get_first_node_in_group("world").get_node("Player2")
				ok(pl5.global_position.y < 0.8 and not pl5.clinging, "guest: back on the floor, accepted by the host (y %.2f, corrections %d)" % [pl5.global_position.y, NetSync.corrections])
				next(9)
		9:
			var hp2: Node = get_tree().get_first_node_in_group("world").get_node("Player")
			if hp2.net_clinging and hp2.global_position.y > 1.5:
				ok(hp2.global_transform.basis.y.y < 0.9, "guest: the host's climb shows tilted on this screen (up.y %.2f, y %.2f m)" % [hp2.global_transform.basis.y.y, hp2.global_position.y])
				NetSession.leave_to_menu()
				_finish()
			elif t > 40.0:
				ok(false, "guest: saw the host climb within 40 s")
				_finish()
