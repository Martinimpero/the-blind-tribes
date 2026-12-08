extends Node
## Two-instance terrain sync test. Run with tests/run_terrain_net_test.ps1 (host and client processes).

const SEED := 7
var sync: TerrainSync
var failed := 0
var passed := 0
var role := "host"

func check(name: String, cond: bool, detail: String = "") -> void:
	if cond:
		passed += 1
		print("NETTEST ok   [%s] %s" % [role, name])
	else:
		failed += 1
		print("NETTEST FAIL [%s] %s %s" % [role, name, detail])

func wait_until(cond: Callable, timeout: float = 15.0) -> bool:
	var t := 0.0
	while t < timeout:
		if cond.call():
			return true
		await get_tree().create_timer(0.05).timeout
		t += 0.05
	return false

func _ready() -> void:
	role = "host" if NetSession.mode == "host" else "client"
	sync = TerrainSync.new()
	sync.name = "TerrainSync"
	sync.verify = true
	add_child(sync)
	if role == "host":
		sync.start_host(SEED)
		await _host()
	else:
		sync.start_client()
		await _client()
	print("NETTEST DONE [%s] passed=%d failed=%d" % [role, passed, failed])
	await get_tree().create_timer(1.0).timeout
	get_tree().quit(1 if failed > 0 else 0)

func room(i: int) -> Vector3:
	return sync.generator.rooms[i]["pos"]

func _host() -> void:
	var nav := TerrainNav.new()
	add_child(nav)
	nav.setup(sync.world)
	nav.nav_updated.connect(func(_b: AABB) -> void: nav_updates += 1)
	# edits BEFORE the client exists: the client must receive them in its init message
	sync.request_dig("sphere", room(0) + Vector3(2.5, 0, 0), Vector3.ZERO, 1.2, 2)
	sync.request_dig("capsule", room(1), room(1) + Vector3(3, 0, 1), 0.8, 2)
	sync.request_dig("sphere", room(2) + Vector3(0, -1, 2), Vector3.ZERO, 1.0, 99)
	check("host applied 3 edits before any client joined", sync.edit_log.size() == 3, str(sync.edit_log.size()))
	if not await wait_until(func() -> bool: return NetSession.has_remote_peer(), 30.0):
		check("client joined", false)
		return
	await get_tree().create_timer(2.0).timeout
	# host edits after the join
	sync.request_dig("sphere", room(3) + Vector3(2, 0, 0), Vector3.ZERO, 1.5, 2)
	var nav_before_client := nav_updates
	# a client edit arrives (client does it by itself)
	await wait_until(func() -> bool: return sync.edit_log.size() >= 5, 10.0)
	check("host accepted the client's valid dig (log 5)", sync.edit_log.size() == 5, str(sync.edit_log.size()))
	# let the client fire its abusive requests
	await wait_until(func() -> bool: return sync.rejected >= 4, 15.0)
	check("host navigation updated after the client's dig (%d -> %d)" % [nav_before_client, nav_updates], nav_updates > nav_before_client)
	check("host rejected hard-rock tool, huge radius, out-of-world and NaN requests", sync.rejected >= 4, "rejected %d" % sync.rejected)
	check("... and applied none of them", sync.edit_log.size() == 5, str(sync.edit_log.size()))
	# flood: client sends 40 digs at once, rate limit must cap the accepted ones
	var before := sync.edit_log.size()
	await wait_until(func() -> bool: return sync.rejected >= 4 + 20, 20.0)
	var accepted := sync.edit_log.size() - before
	check("flood of 40 digs: rate limit accepted at most 12", accepted <= 12 and accepted >= 1, "accepted %d" % accepted)
	await get_tree().create_timer(2.0).timeout
	check("client checksum reports never mismatched", sync.desyncs == 0 and sync.checksum_reports > 0, "desyncs %d reports %d" % [sync.desyncs, sync.checksum_reports])
	# final comparison
	var n := sync.edit_log.size()
	var sum := sync.world.volume.checksum()
	NetSession.later(func() -> void: _h_final.rpc(n, sum))
	await wait_until(func() -> bool: return _client_done, 15.0)
	check("client confirmed identical terrain after everything", _client_ok)

var nav_updates := 0
var _client_done := false
var _client_ok := false
var _final_seen := false

@rpc("authority", "call_remote", "reliable")
func _h_final(n: int, sum: int) -> void:
	await wait_until(func() -> bool: return sync.edit_log.size() == n, 10.0)
	check("client log length equals host (%d)" % n, sync.edit_log.size() == n)
	check("client terrain checksum equals host", sync.world.volume.checksum() == sum)
	var ok := sync.edit_log.size() == n and sync.world.volume.checksum() == sum
	_final_seen = true
	NetSession.later(func() -> void: _c_final.rpc_id(1, ok))

@rpc("any_peer", "call_remote", "reliable")
func _c_final(ok: bool) -> void:
	_client_ok = ok
	_client_done = true

func _client() -> void:
	if not await wait_until(func() -> bool: return sync.is_ready(), 20.0):
		check("received the world from the host", false)
		return
	check("late join: world built from seed + 3 earlier edits", sync.edit_log.size() >= 3, str(sync.edit_log.size()))
	# the early edits are in the data, not just counted
	check("late-joiner terrain has the host's earlier dig (hard-rock host tool)", sync.world.volume.is_empty_at(room(2) + Vector3(0, -1, 2)))
	await wait_until(func() -> bool: return sync.edit_log.size() >= 4, 10.0)
	check("received the host's post-join edit", sync.edit_log.size() >= 4)
	# a valid client dig
	sync.request_dig("sphere", room(4) + Vector3(sync.generator.rooms[4]["r"], 0, 0), Vector3.ZERO, 1.2, 2)   # on the wall: really removes rock
	await wait_until(func() -> bool: return sync.edit_log.size() >= 5, 10.0)
	check("own valid dig comes back from the host as edit 5", sync.edit_log.size() == 5)
	# abusive requests
	sync.request_dig("sphere", room(5), Vector3.ZERO, 1.0, 99)                      # hard-rock tool
	sync.request_dig("sphere", room(5), Vector3.ZERO, 6.0, 2)                       # huge radius
	sync.request_dig("sphere", Vector3(500, 5, 5), Vector3.ZERO, 1.0, 2)            # outside the world
	sync.request_dig("sphere", Vector3(NAN, 5, 5), Vector3.ZERO, 1.0, 2)            # NaN
	await get_tree().create_timer(1.5).timeout
	check("abusive requests changed nothing locally", sync.edit_log.size() == 5)
	await get_tree().create_timer(1.5).timeout
	for i in 40:
		sync.request_dig("sphere", room(6) + Vector3(randf_range(-1.5, 1.5), 0, randf_range(-1.5, 1.5)), Vector3.ZERO, 0.6, 1)
	await wait_until(func() -> bool: return _final_seen, 60.0)
