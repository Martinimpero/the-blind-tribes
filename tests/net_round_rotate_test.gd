extends Node
## Two-instance test (stage 4): two rounds. Round 1: the host hunts and catches the guest. The host then starts the next round:
## the roles swap, and the GUEST hunts: its strike travels to the host, which validates it and catches the host's hider.
## Scores add up over the match. Run via tests/run_net_round_rotate_test.ps1.
var role := "host"
var port := 24699
var step := 0
var t := 0.0
var wait_t := 0.0
var failed := 0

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
	print("RNDROT %s %s: %s" % ["ok  " if cond else "FAIL", role, what])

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
	print("RNDROT DONE %s failed=%d" % [role, failed])
	get_tree().quit(1 if failed > 0 else 0)

func _process(delta: float) -> void:
	if not has_meta("driver"):
		return
	t += delta
	wait_t += delta
	if wait_t > 70.0:
		ok(false, "timeout in step %d (scene %s)" % [step, scene_name()])
		_finish()
		return
	if role == "host":
		_host()
	else:
		_client()

func _pl(slot: int) -> Node3D:
	var w := get_tree().get_first_node_in_group("world")
	return w.get_node("Player" if slot == 1 else "Player%d" % slot)

func _rm() -> Node:
	return get_tree().get_first_node_in_group("round")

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
			if NetSession.can_start():
				NetSession.host_start()
				next(3)
		3:
			if world_ready():
				_rm().hide_s = 3.0
				_rm().hunt_s = 60.0
				next(4)
		4:
			if _rm().state == _rm().S.HUNT:
				ok(_pl(1).role == "hunter", "round 1: the host hunts")
				var h := _pl(1)
				var v := _pl(2)
				h.test_drive = true
				h.global_position = v.global_position + Vector3(0.8, 0, 0)
				h.look_at(Vector3(v.global_position.x, h.global_position.y, v.global_position.z), Vector3.UP)
				h.test_melee = true
				next(40)
		40:
			if t > 2.4:
				var h2 := _pl(1)
				var v2 := _pl(2)
				h2.global_position = v2.global_position + Vector3(0.8, 0, 0)
				h2.look_at(Vector3(v2.global_position.x, h2.global_position.y, v2.global_position.z), Vector3.UP)
				h2.test_melee = true
				next(5)
		5:
			if _rm().state == _rm().S.ENDED:
				ok(_rm().hunter_won, "round 1: the hunter caught the guest")
				ok(int(NetSession.scores.get(1, 0)) == 1, "round 1: the hunter scored 1 (%s)" % str(NetSession.scores))
				next(6)
		6:
			if t > 2.0:
				NetSession.host_next_round()
				next(7)
		7:
			if scene_name() == "Main" and world_ready() and NetSession.round_no == 2:
				_rm().hide_s = 3.0
				_rm().hunt_s = 60.0
				next(8)
		8:
			if t > 1.5:
				ok(_pl(2).role == "hunter" and _pl(1).role == "hider", "round 2: the roles swapped, the guest hunts")
				ok(not _pl(1).dead, "round 2: the host's player is alive again in the fresh world")
				next(9)
		9:
			# once the hunt has started, bring the host's hider next to the guest hunter, in front of it
			if _rm().state == _rm().S.HUNT:
				var g := _pl(2)
				_pl(1).global_position = g.global_position + (-g.global_transform.basis.z) * 1.0
				next(10)
		10:
			if _rm().state == _rm().S.ENDED or t > 10.0:
				ok(_rm().state == _rm().S.ENDED and _rm().hunter_won, "round 2: the guest hunter's strike caught the host (validated by the host)")
				ok(int(NetSession.scores.get(2, 0)) == 1 and int(NetSession.scores.get(1, 0)) == 1, "scores add up over the match %s" % str(NetSession.scores))
				next(11)
		11:
			if t > 3.0:
				NetSession.host_rematch()
				next(12)
		12:
			if scene_name() == "Main" and world_ready() and NetSession.round_no == 1 and _rm().state != _rm().S.ENDED:
				ok(NetSession.scores.is_empty(), "rematch: scores are back to zero %s" % str(NetSession.scores))
				ok(_pl(1).role == "hunter" and _pl(2).role == "hider", "rematch: the draw starts over (the host hunts first here)")
				next(13)
		13:
			if t > 3.0:
				NetSession.leave_to_menu()
				_finish()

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
			if _rm().state == _rm().S.ENDED:
				ok(_rm().hunter_won, "round 1: the guest sees it was caught")
				next(5)
		5:
			# the host starts round 2: the world is rebuilt
			if NetSession.round_no == 2 and scene_name() == "Main" and world_ready() and _rm().state != _rm().S.ENDED:
				next(6)
		6:
			if t > 2.0 and _pl(2).role == "hunter":
				ok(_pl(2).is_local and _pl(2).role == "hunter", "round 2: the guest is the hunter")
				next(7)
		7:
			if _rm().state == _rm().S.HUNT and not _pl(2).held:
				next(8)
		8:
			# wait until the host's hider stands right in front, then strike
			var g := _pl(2)
			var d := g.global_position.distance_to(_pl(1).global_position)
			if d < 1.6:
				g.test_drive = true
				g.look_at(Vector3(_pl(1).global_position.x, g.global_position.y, _pl(1).global_position.z), Vector3.UP)
				g.test_melee = true
				next(90)
			elif t > 20.0:
				ok(false, "the host's hider never came close (%.1f m)" % d)
				_finish()
		90:
			if t > 2.4:
				var g2 := _pl(2)
				g2.look_at(Vector3(_pl(1).global_position.x, g2.global_position.y, _pl(1).global_position.z), Vector3.UP)
				g2.test_melee = true
				next(9)
		9:
			if _rm().state == _rm().S.ENDED:
				ok(_rm().hunter_won and int(NetSession.scores.get(2, 0)) == 1, "round 2: sees the result and the scores %s" % str(NetSession.scores))
				next(10)
		10:
			if t > 1.5:
				next(11)
		11:
			if scene_name() == "Main" and world_ready() and NetSession.round_no == 1 and _rm().state != _rm().S.ENDED:
				ok(NetSession.scores.is_empty(), "rematch: the guest's scores are back to zero %s" % str(NetSession.scores))
				next(12)
		12:
			if t > 0.8:
				NetSession.leave_to_menu()
				_finish()
