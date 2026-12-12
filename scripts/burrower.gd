extends Node3D
## The burrower (M9, PROVISIONAL): a big creature that lives inside the rock and digs its own tunnels. Host only; the guest
## hears its events and receives its tunnels as ordinary terrain edits (TerrainSync), so there is nothing else to replicate.
##
## It is blind and deaf to the air: it only feels GROUND noise from the tribe (steps, dragging, digging, a thrown stone),
## never a click or a call (they have no tremor). It tunnels in a straight line towards the strongest recent tremor at the
## floor's height, so what it digs is a walkable tunnel that every creature small enough can use afterwards. Hard rock stops
## it (its dig power is the same 2 as the tribe's), the pools and the start chamber are off limits, and with no new tremor
## for a while it goes dormant again. It is loud on purpose: every dig step is a heavy grind with a strong tremor, the warning.
## When a standing player is within reach it surges up (telegraph, then a hit), like the predator's lunge but slower.
##
## It keeps itself entity-neutral: the same `TerrainSync.request_dig` any tool uses (no player-specific code).

const Tuning = preload("res://resources/tuning.gd")
const SE = preload("res://scripts/sensory_event.gd")

enum S { DORMANT, TUNNEL, SURGE }
const BODY_Y := 1.0          # metres above the floor: a capsule of radius 1 there leaves a tunnel with a floor at 0

var T := Tuning.get_default() as Tuning
var cave: Node3D
var sync: Node
var state: int = S.DORMANT
var target: Vector3 = Vector3.ZERO
var has_target := false
var tunnel_m: float = 0.0             # metres dug so far (tests, stats)
var hits_made: int = 0

var _t: float = 0.0
var _heard_t: float = -1000.0
var _stuck_t: float = 0.0
var _since_carve: float = 0.0
var _last_carve: Vector3 = Vector3.ZERO
var _acc: float = 0.0
var _state_t: float = 0.0
var _pause_until: float = 0.0
var _dir: Vector3 = Vector3.FORWARD

func _ready() -> void:
	add_to_group("burrower")
	_last_carve = global_position
	SensoryBus.event_received.connect(_on_event)

func dev_label() -> String:
	return "BURROWER %s" % String(S.keys()[state]).capitalize()

# ---- hearing -------------------------------------------------------------------

func _on_event(ev) -> void:
	if not multiplayer.is_server():
		return
	if ev.faction != SE.Faction.TRIBE and ev.type != SE.Type.STONE:
		return
	if ev.ground_radius <= 0.0:
		return                                  # a click or a call has no tremor
	if cave.in_start_chamber(ev.origin):
		return                                  # the refuge: what happens inside does not draw it
	var d := Vector2(ev.origin.x - global_position.x, ev.origin.z - global_position.z).length()
	var s: float = 1.0 - d / (float(ev.ground_radius) * T.burrower_k_ground)
	if s < T.burrower_s_hear:
		return
	target = Vector3(ev.origin.x, 0.0, ev.origin.z)
	has_target = true
	_heard_t = _t
	if state == S.DORMANT and _t >= _pause_until:
		_enter(S.TUNNEL)

func _enter(next: int) -> void:
	state = next
	_state_t = 0.0
	_stuck_t = 0.0
	if next == S.SURGE:
		SensoryBus.emit_preset("burrower_surge", global_position, 0)    # the telegraph: a heavy crack and grind

# ---- behaviour -------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	if not multiplayer.is_server():
		return
	_t += delta
	_state_t += delta
	match state:
		S.DORMANT:
			pass
		S.TUNNEL:
			_tunnel(delta)
		S.SURGE:
			_surge()

func _tunnel(delta: float) -> void:
	if _t - _heard_t > T.burrower_lose_s:
		_enter(S.DORMANT)
		return
	var victim := _victim_in_reach()
	if victim != null and _t >= _pause_until:
		_enter(S.SURGE)
		return
	var to := target - global_position
	to.y = 0.0
	if to.length() < 1.0:
		_enter(S.DORMANT)          # got there: waits for the next tremor
		return
	var dir := _pick_dir(to.normalized())
	if dir == Vector3.ZERO:
		_stuck_t += delta
		if _stuck_t > T.burrower_stuck_s:
			_enter(S.DORMANT)       # hard rock all round: gives up
		return
	_stuck_t = 0.0
	_dir = dir
	var step := _speed_at(global_position + dir * 0.8) * delta
	global_position += dir * step
	rotation.y = atan2(-dir.x, -dir.z)
	tunnel_m += step
	_since_carve += step
	if _since_carve >= T.burrower_carve_step:
		_carve_to(global_position)
	_acc += delta
	if _acc >= T.burrower_sound_interval:
		_acc = 0.0
		SensoryBus.emit_preset("burrower_dig", global_position, 0)

func _surge() -> void:
	if _state_t < T.burrower_telegraph:
		return
	for p in get_tree().get_nodes_in_group("players"):
		if p.get("dead") == true or cave.in_start_chamber(p.global_position):
			continue
		if _flat_dist(p.global_position) <= T.burrower_hit_range and p.has_method("take_hit"):
			p.take_hit(self)
			hits_made += 1
			print("BURROWER: hit player %d (%d so far)" % [p.get("entity_id") if p.get("entity_id") != null else 0, hits_made])
	_pause_until = _t + T.burrower_hit_pause
	_enter(S.DORMANT)

func _victim_in_reach() -> Node3D:
	for p in get_tree().get_nodes_in_group("players"):
		if p.get("dead") == true or cave.in_start_chamber(p.global_position):
			continue
		if _flat_dist(p.global_position) <= T.burrower_hit_range * 0.9 and absf(p.global_position.y - global_position.y) < 2.5:
			return p
	return null

func _flat_dist(p: Vector3) -> float:
	return Vector2(p.x - global_position.x, p.z - global_position.z).length()

# ---- steering and digging ------------------------------------------------------------

## The way to go: straight at the target if it can, otherwise the nearest turn that it can enter.
func _pick_dir(want: Vector3) -> Vector3:
	for deg in [0.0, 25.0, -25.0, 50.0, -50.0, 80.0, -80.0]:
		var d := want.rotated(Vector3.UP, deg_to_rad(deg))
		if can_enter(global_position + d * 1.2):
			return d
	return Vector3.ZERO

## True when the body (a ball of the tunnel's radius, centred BODY_Y above the floor) fits at p: not into hard rock, a pool,
## the start chamber or the edge of the world.
func can_enter(p: Vector3) -> bool:
	var vol: TerrainVolume = cave.volume
	var lp: Vector3 = cave._local(p + Vector3.UP * BODY_Y)
	var m := 2.0
	var size := vol.size_m()
	if lp.x < m or lp.z < m or lp.x > size.x - m or lp.z > size.z - m:
		return false
	var r0: Dictionary = cave.generator.rooms[0]
	if Vector2(p.x - r0["pos"].x, p.z - r0["pos"].z).length() < float(r0["r"]) + 2.0:
		return false
	if sync != null and sync.blocked_by_water(lp, lp, T.burrower_radius + 0.6):
		return false
	var rr := T.burrower_radius * 0.8
	for o in [Vector3.ZERO, Vector3(rr, 0, 0), Vector3(-rr, 0, 0), Vector3(0, 0, rr), Vector3(0, 0, -rr)]:
		var q: Vector3 = lp + o
		var cx := roundi(q.x / vol.voxel)
		var cy := roundi(q.y / vol.voxel)
		var cz := roundi(q.z / vol.voxel)
		if vol.get_d(cx, cy, cz) >= 0.0 and vol.hardness_at(cx, cy, cz) > 2:
			return false
	return true

func _speed_at(p: Vector3) -> float:
	var vol: TerrainVolume = cave.volume
	var lp: Vector3 = cave._local(p + Vector3.UP * BODY_Y)
	var cx := roundi(lp.x / vol.voxel)
	var cy := roundi(lp.y / vol.voxel)
	var cz := roundi(lp.z / vol.voxel)
	if vol.get_d(cx, cy, cz) < 0.0:
		return T.burrower_speed_air
	return T.burrower_speed_rock if vol.hardness_at(cx, cy, cz) >= 2 else T.burrower_speed_earth

func _carve_to(p: Vector3) -> void:
	_since_carve = 0.0
	if sync != null:
		sync.request_dig("capsule", cave._local(_last_carve + Vector3.UP * BODY_Y), cave._local(p + Vector3.UP * BODY_Y), T.burrower_radius, 2)
	_last_carve = p
