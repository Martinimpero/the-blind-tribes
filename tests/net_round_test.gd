extends Node
## Two-instance test (stage 2): a human hunter against a human hider. The host is the hunter, the guest the hider.
## Checks roles on both peers, no AI predator, the hunter held back and deaf during the hiding period, the hider placed
## far from the hunter, release, a touch catches the hider, and both peers see the result.
## Run via tests/run_net_round_test.ps1.
var role := "host"
var port := 24697
var step := 0
var t := 0.0
var wait_t := 0.0
var failed := 0

func _ready() -> void:
	NetSession.my_loadout = NetSession.DEFAULT_LOADOUT.duplicate(true)      # in memory only: the test must not depend on the picks saved in the player's own profile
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
	print("RNDNET %s %s: %s" % ["ok  " if cond else "FAIL", role, what])

func scene_name() -> String:
	var cs := get_tree().current_scene
	return cs.name if cs != null else ""

func world_ready() -> bool:
	var w := get_tree().get_first_node_in_group("world")
	return w != null and w.has_node("Player2") and get_tree().get_first_node_in_group("round") != null

func next(s: int) -> void:
	step = s
	wait_t = 0.0
	t = 0.0

func _finish() -> void:
	print("RNDNET DONE %s failed=%d" % [role, failed])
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

func _players() -> Dictionary:
	var w := get_tree().get_first_node_in_group("world")
	return {"hunter": w.get_node("Player"), "hider": w.get_node("Player2")}

func _host() -> void:
	match step:
		0:
			NetSession.from_menu = true
			NetSession.round_flag = true
			NetSession.random_hunter = false        # these tests expect a fixed order: the host hunts first, then each guest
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
				var rm := get_tree().get_first_node_in_group("round")
				rm.hide_s = 4.0
				rm.hunt_s = 60.0
				next(4)
		4:
			if t > 1.5:
				var p := _players()
				var rm := get_tree().get_first_node_in_group("round")
				ok(p["hunter"].role == "hunter" and p["hider"].role == "hider", "host: the host is the hunter, the guest the hider")
				ok(get_tree().get_nodes_in_group("predator").is_empty(), "host: no AI predator when a human hunts")
				ok(rm.state == rm.S.HIDING and p["hunter"].held and p["hunter"].incapacitated, "host: the hunter is held back during the hiding period")
				ok(p["hunter"].faction == 2 and p["hider"].faction == 0, "host: the hunter has the predator faction, the hider the tribe's")
				var d: float = p["hunter"].global_position.distance_to(p["hider"].global_position)
				ok(d > 8.0, "host: the hider starts far from the hunter (%.1f m)" % d)
				next(5)
		5:
			var rm := get_tree().get_first_node_in_group("round")
			if rm.state == rm.S.HUNT:
				var p := _players()
				ok(not p["hunter"].held, "host: the hunter is released when the hunt starts")
				# countermeasures first: the hunter stomps right next to the hider (the guest must be staggered on ITS machine)
				var h0: Node3D = p["hunter"]
				h0.test_drive = true
				h0.global_position = p["hider"].global_position + Vector3(3, 0, 0)
				h0.test_ability = true
				next(50)
		50:
			if t > 1.8:
				var p := _players()
				ok(p["hunter"].overload_left > 0.0, "host: the guest's screech overwhelmed the host hunter (%.1f s left)" % p["hunter"].overload_left)
				# put the hunter right behind the hider, facing it, and strike
				var h: Node3D = p["hunter"]
				var v: Node3D = p["hider"]
				h.global_position = v.global_position + Vector3(0.8, 0, 0)
				h.look_at(Vector3(v.global_position.x, h.global_position.y, v.global_position.z), Vector3.UP)
				h.test_melee = true
				next(60)
		60:
			if t > 2.4:
				ok(_players()["hider"].hits == 1 and not _players()["hider"].dead, "host: the first hit only wounds the hider")
				var h2: Node3D = _players()["hunter"]
				var v2: Node3D = _players()["hider"]
				h2.global_position = v2.global_position + Vector3(0.8, 0, 0)
				h2.look_at(Vector3(v2.global_position.x, h2.global_position.y, v2.global_position.z), Vector3.UP)
				h2.test_melee = true
				next(6)
		6:
			var rm := get_tree().get_first_node_in_group("round")
			if _players()["hider"].dead or t > 3.0:
				ok(_players()["hider"].dead, "host: a second hit from the hunter catches the hider")
				ok(rm.state == rm.S.ENDED and rm.hunter_won, "host: the hunter wins when the only hider is caught")
				ok(rm.report.size() == 2 and rm.report[0]["hunter"] and int(rm.report[0]["pts"]) == 1 and int(rm.report[1]["pts"]) <= 2 and str(rm.report[1]["fate"]).begins_with("caught"), "host: summary has the hunter (+1) and the caught hider (no survival points, at most bonus points) (%s)" % str(rm.report))
				next(7)
		7:
			if t > 3.0:
				var rm7 := get_tree().get_first_node_in_group("round")
				ok(rm7.next_votes.has(2), "host: sees the guest is ready for the next round")
				NetSession.leave_to_menu()
				_finish()

var _screeched := false
var _saw_stagger := false

func _client() -> void:
	match step:
		0:
			NetSession.from_menu = true
			NetSession.round_flag = true
			NetSession.random_hunter = false        # these tests expect a fixed order: the host hunts first, then each guest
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
			if t > 2.5:
				var p := _players()
				ok(p["hunter"].role == "hunter" and p["hider"].role == "hider", "guest: sees the same roles")
				ok(get_tree().get_nodes_in_group("predator").is_empty(), "guest: no AI predator either")
				var d: float = p["hunter"].global_position.distance_to(p["hider"].global_position)
				ok(d > 8.0, "guest: placed far from the hunter (%.1f m)" % d)
				ok(p["hider"].is_local, "guest: controls the hider")
				next(5)
		5:
			var rm := get_tree().get_first_node_in_group("round")
			if _players()["hider"]._stagger_left > 0.0:
				_saw_stagger = true
			if _saw_stagger and not _screeched:        # the hunter is right here now: screech
				_screeched = true
				SensoryBus.request_action(2, "screech")
			if rm.state == rm.S.ENDED:
				ok(_saw_stagger, "guest: the host hunter's stomp staggered this hider on this machine")
				ok(rm.hunter_won and rm.won and rm.result_title == "THE HUNTER WINS", "guest: sees the hunter win (%s)" % rm.result_title)
				next(6)
		6:
			if _players()["hider"].dead or t > 3.0:       # the snapshot arrives a moment after the result
				ok(_players()["hider"].dead, "guest: its hider is caught")
				ok(get_tree().get_first_node_in_group("round").report.size() == 2, "guest: received the summary")
				get_tree().get_first_node_in_group("round").vote_next()
				next(7)
			if _players()["hider"].dead:
				await get_tree().process_frame
				ok(not _players()["hider"].spectating, "guest: a caught hider no longer follows the hunter's ears (nothing to relay)")
		7:
			if t > 1.0:
				NetSession.leave_to_menu()
				_finish()
