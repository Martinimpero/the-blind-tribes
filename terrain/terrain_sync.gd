class_name TerrainSync
extends Node
## Layer 2: two-peer replication of terrain. HOST AUTHORITATIVE.
##
## The world is reproducible: seed + the ordered list of accepted edits (the "edit_log") rebuild
## exactly the same TerrainVolume on any peer. So the network carries only edits, never terrain.
##   client -> host   _c_dig      reliable: "I want to dig here" (a request, not a fact)
##   host -> client   _h_dig      reliable, numbered: "edit #n was applied" (the fact)
##   host -> client   _h_init     reliable: seed + whole edit_log, sent when a client joins (late join / resync)
## The host validates every request (size, power, bounds, rate, optional reach check), so a
## modified client cannot dig hard rock, carve the whole map, or flood the host.
## Place this node at the SAME path on both peers (RPCs are routed by node path).
## All sends go through NetSession.later() so the latency simulation covers them.

signal ready_to_use            # the world exists (host: immediately; client: after _h_init)
signal edit_applied(seq: int)

const MAX_CLIENT_RADIUS := 2.0
const MAX_CLIENT_POWER := 2     # clients cannot use the hard-rock tool; only the host may
const MAX_EDITS_PER_SEC := 8.0
const WORLD_CELLS := Vector3i(80, 32, 80)

var world: TerrainWorld
var generator: TerrainGenerator
var world_seed: int = 0
var edit_log: Array = []                       # accepted edits, in order: [kind, a, b, radius, power]
var rejected: int = 0                     # host: requests refused
var desyncs: int = 0                      # host: client checksum reports that did not match
var checksum_reports: int = 0
var verify: bool = false                  # tests: client reports its checksum after every edit
## Host-only hook: (peer_id, center) -> bool. The game plugs in "is that player close enough?".
var reach_check: Callable = Callable()
var protected_zones: Array = []     # [{c: Vector3 (volume space), r}]: no edit may come within `r` (plus its own radius) of these in the floor plan (the pools)

var adopted := false                      # game mode: the world belongs to TerrainCave, built from the seed on every peer

var _tokens: float = MAX_EDITS_PER_SEC
var _last_t: float = 0.0
var _ready_flag := false

func is_ready() -> bool:
	return _ready_flag

func start_host(seed: int) -> void:
	_build(seed)
	NetSession.peer_joined.connect(func(id: int) -> void: _send_init(id))

func start_client() -> void:
	pass     # waits for _h_init

## Game mode (M3): the playable TerrainCave already built the terrain from the seed on this peer.
## The edit log then starts empty on both; the guest asks the host for any edit it missed
## (the host may have dug before the guest's world finished loading).
func adopt(w: TerrainWorld, seed: int) -> void:
	adopted = true
	world = w
	world_seed = seed
	edit_log.clear()
	_ready_flag = true
	if not multiplayer.is_server():
		_request_catchup()
	ready_to_use.emit()

func _request_catchup() -> void:
	var n := edit_log.size()
	NetSession.later(func() -> void:
		if NetSession.has_remote_peer():
			_c_catchup.rpc_id(1, n))

@rpc("any_peer", "call_remote", "reliable")
func _c_catchup(have: int) -> void:
	if not multiplayer.is_server():
		return
	var peer := multiplayer.get_remote_sender_id()
	var rest := edit_log.slice(have)
	var h := have
	NetSession.later(func() -> void:
		if NetSession.has_remote_peer():
			_h_catchup.rpc_id(peer, h, rest))

@rpc("authority", "call_remote", "reliable")
func _h_catchup(from: int, edits: Array) -> void:
	if from != edit_log.size():
		return          # we moved on in the meantime; a later request will fix any gap
	for e in edits:
		_apply(e[0], e[1], e[2], e[3], e[4])

func _build(seed: int) -> void:
	world_seed = seed
	var vol := TerrainVolume.new(WORLD_CELLS, 0.5)
	generator = TerrainGenerator.new()
	generator.generate(vol, seed)
	if world != null:
		world.queue_free()
	world = TerrainWorld.new()
	add_child(world)
	world.setup(vol)
	edit_log.clear()
	_ready_flag = true
	ready_to_use.emit()

# ---- requesting an edit (either peer calls this) -------------------------------------------

## Host: a tunnel collapse fills the sphere with rubble (soft, diggable). Same log and broadcast as a dig, so every peer agrees.
func request_fill(center: Vector3, radius: float) -> void:
	if multiplayer.is_server():
		_host_accept(1, "fill", center, center, radius, 1)

## kind "sphere" uses a and radius; "capsule" uses a, b and radius. Returns nothing: the edit
## shows up through edit_applied once the host has accepted it (instantly on the host).
func request_dig(kind: String, a: Vector3, b: Vector3, radius: float, power: int) -> void:
	if multiplayer.is_server():
		_host_accept(1, kind, a, b, radius, power)
	else:
		NetSession.later(func() -> void:
			if NetSession.has_remote_peer():
				_c_dig.rpc_id(1, kind, a, b, radius, power))

@rpc("any_peer", "call_remote", "reliable")
func _c_dig(kind: String, a: Vector3, b: Vector3, radius: float, power: int) -> void:
	if multiplayer.is_server():
		_host_accept(multiplayer.get_remote_sender_id(), kind, a, b, radius, power)

func _host_accept(sender: int, kind: String, a: Vector3, b: Vector3, radius: float, power: int) -> void:
	var from_client := sender != 1
	var now := Time.get_ticks_msec() / 1000.0
	_tokens = minf(MAX_EDITS_PER_SEC, _tokens + (now - _last_t) * MAX_EDITS_PER_SEC)
	_last_t = now
	var size := world.volume.size_m()
	var ok := (kind == "sphere" or kind == "capsule" or kind == "fill") and is_finite(radius) and radius > 0.0
	if kind == "fill" and from_client:
		ok = false                       # only the host makes rubble (a tunnel collapse)
	for v in [a, b]:
		ok = ok and is_finite(v.x) and is_finite(v.y) and is_finite(v.z)
	ok = ok and AABB(Vector3.ZERO, size).has_point(a) and AABB(Vector3.ZERO, size).has_point(b)
	if kind == "capsule":
		ok = ok and a.distance_to(b) <= 12.0
	ok = ok and not blocked_by_water(a, b, radius)
	if from_client:
		ok = ok and radius <= MAX_CLIENT_RADIUS and power <= MAX_CLIENT_POWER and power >= 1
		ok = ok and (_tokens >= 1.0)
		if ok and reach_check.is_valid():
			ok = reach_check.call(sender, a)
		if ok:
			_tokens -= 1.0
	if not ok:
		rejected += 1
		return
	_apply(kind, a, b, radius, power)
	var seq := edit_log.size()
	if NetSession.has_remote_peer():
		NetSession.later(func() -> void:
			if NetSession.has_remote_peer():
				_h_dig.rpc(seq, kind, a, b, radius, power))

## True when the edit (a capsule from a to b, or a sphere at a) would touch a protected zone.
func blocked_by_water(a: Vector3, b: Vector3, radius: float) -> bool:
	for z in protected_zones:
		var c: Vector3 = z["c"]
		var ab := Vector2(b.x - a.x, b.z - a.z)
		var ap := Vector2(c.x - a.x, c.z - a.z)
		var t := clampf(ap.dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
		if (ap - ab * t).length() < float(z["r"]) + radius:
			return true
	return false

var last_apply_ms: float = 0.0   # profiling: the whole cost of the latest edit on this peer

func _apply(kind: String, a: Vector3, b: Vector3, radius: float, power: int) -> void:
	var t0 := Time.get_ticks_usec()
	if kind == "fill":
		world.fill_sphere(a, radius)
	elif kind == "sphere":
		world.dig_sphere(a, radius, power)
	else:
		world.dig_capsule(a, b, radius, power)
	edit_log.append([kind, a, b, radius, power])
	last_apply_ms = (Time.get_ticks_usec() - t0) / 1000.0
	edit_applied.emit(edit_log.size())

# ---- host -> client -----------------------------------------------------------------------------

@rpc("authority", "call_remote", "reliable")
func _h_dig(seq: int, kind: String, a: Vector3, b: Vector3, radius: float, power: int) -> void:
	if not _ready_flag:
		return                                  # the init message will include this edit
	if seq != edit_log.size() + 1:
		if seq > edit_log.size() + 1:                # a gap: ask for everything again
			if adopted:
				_request_catchup()
			else:
				_c_resync_request()
		return                                  # seq <= edit_log size: already contained in the init edit_log
	_apply(kind, a, b, radius, power)
	if verify:
		var sum := world.volume.checksum()
		var n := edit_log.size()
		NetSession.later(func() -> void:
			if NetSession.has_remote_peer():
				_c_report.rpc_id(1, n, sum))

func _c_resync_request() -> void:
	NetSession.later(func() -> void:
		if NetSession.has_remote_peer():
			_c_resync.rpc_id(1))

@rpc("any_peer", "call_remote", "reliable")
func _c_resync() -> void:
	if multiplayer.is_server():
		_send_init(multiplayer.get_remote_sender_id())

func _send_init(peer: int) -> void:
	var snapshot := edit_log.duplicate(true)
	var s := world_seed
	NetSession.later(func() -> void:
		if NetSession.has_remote_peer():
			_h_init.rpc_id(peer, s, snapshot))

@rpc("authority", "call_remote", "reliable")
func _h_init(s: int, edits: Array) -> void:
	_build(s)
	for e in edits:
		_apply(e[0], e[1], e[2], e[3], e[4])

@rpc("any_peer", "call_remote", "reliable")
func _c_report(n: int, sum: int) -> void:
	if not multiplayer.is_server():
		return
	checksum_reports += 1
	if n == edit_log.size() and sum != world.volume.checksum():
		desyncs += 1
	elif n < edit_log.size():
		pass     # host already applied later edits; only compare when levels match
