extends Node
## Four-instance test (stage 3): one human hunter (host) against three human hiders (three guests).
## Checks the slots, roles and placement on every peer, that a catch does not end the round while hiders remain,
## that the last catch ends it, and that every peer sees the result. Run via tests/run_net_round4_test.ps1.
var role := "host"
var port := 24698
var step := 0
var t := 0.0
var wait_t := 0.0
var failed := 0
var _strike := 0
var _hit_no := 0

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
	print("RND4 %s %s%s: %s" % ["ok  " if cond else "FAIL", role, "" if role == "host" else str(NetSession.my_slot()), what])

func scene_name() -> String:
	var cs := get_tree().current_scene
	return cs.name if cs != null else ""

func world_ready() -> bool:
	var w := get_tree().get_first_node_in_group("world")
	return w != null and w.has_node("Player4") and get_tree().get_first_node_in_group("round") != null

func next(s: int) -> void:
	step = s
	wait_t = 0.0
	t = 0.0

func _finish() -> void:
	print("RND4 DONE %s%s failed=%d" % [role, "" if role == "host" else str(NetSession.my_slot()), failed])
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
	if role == "host":
		_host()
	else:
		_client()

func _pl(slot: int) -> Node3D:
	var w := get_tree().get_first_node_in_group("world")
	return w.get_node("Player" if slot == 1 else "Player%d" % slot)

func _host() -> void:
	var rm := get_tree().get_first_node_in_group("round")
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
			if NetSession.slots().size() == 4 and scene_name() == "Lobby":
				NetSession.set_ready(true)
				next(2)
		2:
			if NetSession.can_start():
				NetSession.host_start()
				next(3)
		3:
			if world_ready():
				rm.hide_s = 4.0
				rm.hunt_s = 90.0
				next(4)
		4:
			if t > 2.0:
				ok(_pl(1).role == "hunter" and _pl(2).role == "hider" and _pl(3).role == "hider" and _pl(4).role == "hider", "one hunter, three hiders")
				ok(get_tree().get_nodes_in_group("predator").is_empty(), "no AI predator")
				ok(rm.total == 3, "three hiders counted (%d)" % rm.total)
				var mind := 999.0
				for a in [2, 3, 4]:
					for b in [2, 3, 4]:
						if a < b:
							mind = minf(mind, _pl(a).global_position.distance_to(_pl(b).global_position))
					ok(_pl(1).global_position.distance_to(_pl(a).global_position) > 8.0, "hider %d starts far from the hunter" % a)
				ok(mind > 3.0, "the hiders start apart from each other (closest %.1f m)" % mind)
				next(5)
		5:
			if rm.state == rm.S.HUNT:
				ok(not _pl(1).held, "the hunter is released")
				_strike = 2
				next(6)
		6:
			# strike hider _strike: put the hunter beside it, facing it (after the strike cooldown of 1.4 s)
			if t < 1.6:
				return
			var h := _pl(1)
			var v := _pl(_strike)
			h.test_drive = true
			h.global_position = v.global_position + Vector3(0.8, 0, 0)
			h.look_at(Vector3(v.global_position.x, h.global_position.y, v.global_position.z), Vector3.UP)
			h.test_melee = true
			_hit_no += 1
			next(7)
		7:
			if _hit_no < 2:
				if t > 0.8:
					next(6)            # the second hit comes after the grace between hits
				return
			if _pl(_strike).dead or t > 3.0:
				ok(_pl(_strike).dead, "hider %d is caught" % _strike)
				if _strike < 4:
					ok(rm.state == rm.S.HUNT and rm.caught == _strike - 1, "the round goes on with hiders left (caught %d)" % rm.caught)
					_strike += 1
					_hit_no = 0
					next(6)
				else:
					ok(rm.state == rm.S.ENDED and rm.hunter_won and rm.caught == 3, "the last catch ends the round for the hunter")
					next(8)
		8:
			if t > 4.0:
				NetSession.leave_to_menu()
				_finish()

func _client() -> void:
	var rm := get_tree().get_first_node_in_group("round")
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
			if scene_name() == "Lobby" and NetSession.terrain_seed == 1 and NetSession.my_slot() > 1:
				NetSession.set_ready(true)
				next(3)
		3:
			# a later joiner resets everybody's ready flag, so ready up again until the game starts
			if scene_name() == "Lobby" and not NetSession.ready_flags.get(NetSession.my_slot(), false):
				NetSession.set_ready(true)
			if world_ready():
				next(4)
		4:
			if t > 2.5:
				var me := NetSession.my_slot()
				ok(me >= 2 and me <= 4, "has a hider slot (%d)" % me)
				ok(_pl(me).is_local and _pl(me).role == "hider" and _pl(1).role == "hunter", "controls its own hider and sees the hunter")
				ok(get_tree().get_nodes_in_group("predator").is_empty(), "no AI predator")
				ok(_pl(1).global_position.distance_to(_pl(me).global_position) > 8.0, "placed far from the hunter")
				next(5)
		5:
			if rm.state == rm.S.ENDED:
				ok(rm.hunter_won and rm.result_title == "THE HUNTER WINS", "sees the hunter win")
				ok(rm.caught == 3, "sees all three caught (%d)" % rm.caught)
				next(6)
		6:
			if t > 1.5:
				NetSession.leave_to_menu()
				_finish()
