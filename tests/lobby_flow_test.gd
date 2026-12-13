extends Node
## Two-instance lobby/session-flow test (M2). Args after --: host|client [lostcase] [--port=N].
## Covers: join into the lobby, ready, start, a second session via "back to the lobby",
## the guest leaving (host keeps playing), and the host disappearing (guest gets the message).
## Prints LOBBYTEST ok/FAIL lines and LOBBYTEST DONE; run via tests/run_lobby_test.ps1.

var role := "host"
var lostcase := false
var port := 24690
var step := 0
var t := 0.0
var wait_t := 0.0
var failed := 0

func _ready() -> void:
	if not has_meta("driver"):
		# the test scene is replaced by the first scene change: run from a node under the root
		var d := Node.new()
		d.set_script(get_script())
		d.set_meta("driver", true)
		d.process_mode = Node.PROCESS_MODE_ALWAYS
		set_process(false)
		get_tree().root.add_child.call_deferred(d)
		return
	var a := OS.get_cmdline_user_args()
	role = "client" if "client" in a else "host"
	lostcase = "lostcase" in a
	for x in a:
		if x.begins_with("--port="):
			port = int(x.trim_prefix("--port="))

func ok(cond: bool, what: String) -> void:
	if not cond:
		failed += 1
	print("LOBBYTEST %s %s: %s" % ["ok  " if cond else "FAIL", role, what])

func scene_name() -> String:
	var cs := get_tree().current_scene
	return cs.name if cs != null else ""

func world_ready() -> bool:
	var w := get_tree().get_first_node_in_group("world")
	return w != null and get_tree().get_nodes_in_group("players").size() >= (2 if NetSession.has_remote_peer() or role == "client" else 1) and w.has_node("Player2")

func next(s: int) -> void:
	step = s
	wait_t = 0.0

func _process(delta: float) -> void:
	if not has_meta("driver"):
		return
	t += delta
	wait_t += delta
	if wait_t > 45.0:
		ok(false, "timeout in step %d (scene %s)" % [step, scene_name()])
		_finish()
		return
	if role == "host":
		_host()
	else:
		_client()

func _finish() -> void:
	print("LOBBYTEST DONE %s failed=%d" % [role, failed])
	get_tree().quit(1 if failed > 0 else 0)

func _host() -> void:
	match step:
		0:
			NetSession.from_menu = true
			NetSession.terrain_seed = 1
			var err := NetSession.host_game(port)
			ok(err == OK, "host_game")
			get_tree().change_scene_to_file(NetSession.LOBBY_SCENE)
			next(1)
		1:
			if NetSession.has_remote_peer() and scene_name() == "Lobby":
				ok(true, "guest joined the lobby")
				ok(not NetSession.can_start(), "cannot start before anyone is ready")
				ok(NetSession.chaser_slot == 1, "the host is the chaser by default")
				NetSession.set_chaser(false)
				ok(NetSession.chaser_slot == 0 and not NetSession.can_start(), "with two players somebody has to be the chaser to start")
				next(30)
		30:
				# the guest takes the chaser role; the host cannot take it too; the guest gives it back
				if NetSession.chaser_slot == 2:
					ok(NetSession.hunter_slot_for_round() == 2, "round 1: the chosen chaser hunts")
					NetSession.round_no = 2
					ok(NetSession.hunter_slot_for_round() == 1, "round 2: the role passes on")
					NetSession.rotate_chaser = false
					ok(NetSession.hunter_slot_for_round() == 2, "rotation off: the chosen chaser keeps hunting")
					NetSession.rotate_chaser = true
					NetSession.round_no = 1
					ok(NetSession.set_chaser(true) != "" and NetSession.chaser_slot == 2, "the host cannot take the chaser role while the guest has it")
					next(31)
		31:
				if NetSession.chaser_slot == 0:
					ok(true, "the guest gave the role up")
					ok(NetSession.set_chaser(true) == "" and NetSession.chaser_slot == 1, "the host takes it back")
					NetSession.set_ready(true)
					next(2)
		2:
			if NetSession.ready_flags[2]:
				ok(NetSession.can_start(), "can start when both ready")
				NetSession.host_start()
				next(3)
		3:
			if world_ready():
				wait_t = 0.0
				next(4)
				t = 0.0
		4:
			if t > 6.0:
				ok(SensoryBus.entities.has(1) and SensoryBus.entities.has(2), "both players registered (session 1) ids=%s scene=%s players=%s" % [str(SensoryBus.entities.keys()), scene_name(), str(get_tree().get_nodes_in_group("players").map(func(p): return [p.name, p.entity_id, p.is_inside_tree()]))])
				var cave := get_tree().get_first_node_in_group("cave")
				ok(cave != null and cave.has_method("is_terrain"), "generated cave built from the lobby seed")
				ok(get_tree().get_nodes_in_group("prey").size() > 0, "prey spawned")
				NetSession.host_return_to_lobby()
				ok(not NetSession.ready_flags[1] and not NetSession.ready_flags[2], "ready flags reset after returning")
				next(5)
		5:
			if scene_name() == "Lobby":
				NetSession.set_ready(true)
				next(6)
		6:
			if NetSession.ready_flags[2] and NetSession.can_start():
				NetSession.host_start()
				next(7)
		7:
			if world_ready():
				next(8)
				t = 0.0
		8:
			if t > 2.5:
				var ids: Array = SensoryBus.entities.keys()
				var stale := false
				for id in ids:
					if not is_instance_valid(SensoryBus.entities[id]):
						stale = true
				ok(not stale, "no stale entities from session 1")
				ok(SensoryBus.entities.has(1) and SensoryBus.entities.has(2), "both players registered (session 2) ids=%s" % str(SensoryBus.entities.keys()))
				if lostcase:
					print("LOBBYTEST host disappears")
					NetSession.leave_to_menu()
					next(20)
				else:
					next(9)
		9:
			# the guest leaves by itself a moment later
			if not NetSession.has_remote_peer():
				ok(true, "host noticed the guest leaving")
				next(10)
				t = 0.0
		10:
			if t > 1.0:
				ok(get_tree().get_nodes_in_group("players").size() == 1, "second player removed, host keeps playing")
				ok(get_tree().get_first_node_in_group("world") != null, "session still running")
				_finish()
		20:
			if t > 3.0:
				_finish()

func _client() -> void:
	match step:
		0:
			NetSession.from_menu = true
			var err := NetSession.join_game("127.0.0.1", port)
			ok(err == OK, "join_game")
			next(1)
		1:
			if NetSession.connected:
				get_tree().change_scene_to_file(NetSession.LOBBY_SCENE)
				next(2)
		2:
			if scene_name() == "Lobby" and NetSession.terrain_seed == 1 and NetSession.chaser_slot == 0:
				ok(true, "in the lobby, the host's cave seed arrived, the chaser role is free")
				NetSession.set_chaser(true)
				next(21)
		21:
			if NetSession.chaser_slot == 2:
				ok(true, "the guest is the chaser")
				t = 0.0
				next(22)
		22:
			if t > 1.0:
				NetSession.set_chaser(false)
				next(23)
		23:
			if NetSession.chaser_slot == 1:
				ok(true, "the host is the chaser again")
				NetSession.set_ready(true)
				next(3)
		3:
			if world_ready():
				next(4)
				t = 0.0
		4:
			if t > 1.5:
				ok(SensoryBus.entities.has(1) and SensoryBus.entities.has(2), "both players registered (session 1) ids=%s scene=%s players=%s" % [str(SensoryBus.entities.keys()), scene_name(), str(get_tree().get_nodes_in_group("players").map(func(p): return [p.name, p.entity_id, p.is_inside_tree()]))])
				next(5)
		5:
			if scene_name() == "Lobby":
				ok(true, "returned to the lobby with the host")
				NetSession.set_ready(true)
				next(6)
		6:
			if world_ready():
				next(7)
				t = 0.0
		7:
			if t > 6.0:
				ok(SensoryBus.entities.has(1) and SensoryBus.entities.has(2), "both players registered (session 2) ids=%s" % str(SensoryBus.entities.keys()))
				if lostcase:
					next(30)
				else:
					NetSession.leave_to_menu()
					next(8)
		8:
			if scene_name() == "Menu":
				ok(NetSession.mode == "solo", "back in the menu, offline")
				_finish()
		30:
			var ui = null
			for n in get_tree().current_scene.get_children():
				if n.get_script() != null and str(n.get_script().resource_path).ends_with("session_ui.gd"):
					ui = n
			if ui != null and ui._lost_root.visible:
				ok(get_tree().paused, "lost-connection message shown and the game frozen")
				_finish()
