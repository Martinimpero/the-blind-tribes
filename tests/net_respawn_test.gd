extends Node
## Two-instance test (M9.1): prey respawn over the network. The host catches two of the three prey; the guest
## must see them go and the replacements appear (same count, same ids as the host's, standing on open
## ground), and the host must see the population back at three. Run via tests/run_net_respawn_test.ps1.

const Tuning = preload("res://resources/tuning.gd")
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
	print("RSNETTEST %s %s: %s" % ["ok  " if cond else "FAIL", role, what])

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
	print("RSNETTEST DONE %s failed=%d" % [role, failed])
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

func _prey_ids() -> Array:
	var out: Array = []
	for p in get_tree().get_nodes_in_group("prey"):
		if not p.is_queued_for_deletion():
			out.append(p.entity_id)
	out.sort()
	return out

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
				Tuning.get_default().prey_respawn_s = 3.0
				NetSession.host_start()
				next(3)
		3:
			if world_ready():
				next(4)
		4:
			if t > 8.0:
				ok(_prey_ids().size() == 3, "host: starts with 3 prey")
				var pl: Node = get_tree().get_first_node_in_group("world").get_node("Player")
				var prey := get_tree().get_nodes_in_group("prey")
				prey[0].on_pounced(pl)
				prey[1].on_pounced(pl)
				next(5)
		5:
			if t > 0.5:
				ok(_prey_ids().size() == 1, "host: two caught, one left")
				next(6)
		6:
			if _prey_ids().size() >= 3 or t > 20.0:
				ok(_prey_ids().size() == 3, "host: the population is back at three (%s)" % str(_prey_ids()))
				set_meta("ids", _prey_ids())
				next(7)
		7:
			if t > 6.0:
				ok(_prey_ids().size() == 3, "host: and stays at three")
				next(8)
		8:
			if not NetSession.has_remote_peer() or t > 30.0:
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
			if t > 0.5:
				ok(_prey_ids().size() == 3, "guest: starts with 3 prey")
				set_meta("first", _prey_ids())
				next(5)
		5:
			# the host catches two: the guest sees the count drop and then recover
			if _prey_ids().size() <= 1:
				ok(true, "guest: sees two prey disappear")
				next(6)
			elif t > 30.0:
				ok(false, "guest: saw the prey disappear")
				_finish()
		6:
			if _prey_ids().size() >= 3 or t > 25.0:
				var ids := _prey_ids()
				ok(ids.size() == 3, "guest: the replacements appeared (%s)" % str(ids))
				var fresh := 0
				for id in ids:
					if not (id in get_meta("first")):
						fresh += 1
				ok(fresh == 2, "guest: two of them are new ids the host chose (%d)" % fresh)
				var cave := get_tree().get_first_node_in_group("cave")
				var bad := 0
				for p in get_tree().get_nodes_in_group("prey"):
					# not inside rock: prey also hide in crawl-only crevices and wade in pools, which the standing-height grid reads as closed
					var inside_rock: bool = cave.has_method("is_terrain") and cave.volume.sample(cave._local(p.global_position + Vector3.UP * 0.3)) > 0.0
					if inside_rock or (not cave.has_method("is_terrain") and not cave.is_open(cave.world_to_cell(p.global_position).x, cave.world_to_cell(p.global_position).y)):
						bad += 1
						print("RSNETTEST note: prey at ", p.global_position, " is inside rock")
				ok(bad == 0, "guest: no prey stands inside rock (%d do)" % bad)
				next(7)
		7:
			if t > 8.0:
				ok(_prey_ids().size() == 3, "guest: the count stays at three")
				NetSession.leave_to_menu()
				_finish()
